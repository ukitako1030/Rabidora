// Local, authenticated newline-JSON client for the Godot game. No HTTP or cloud calls.
import net from 'node:net';
import { once } from 'node:events';
import { setTimeout as delay } from 'node:timers/promises';
import { randomBytes } from 'node:crypto';
import { spawn } from 'node:child_process';
import { dirname } from 'node:path';

const loopback = '127.0.0.1';
const error = code => Object.assign(new Error(code), {code});

export class Game {
  timeoutMs = 3000;
  #socket;
  #queue = new Map();
  #id = 0;
  #buffer = '';
  #subscribers = new Set();
  closed = false;
  constructor(socket) {
    this.#socket = socket;
    socket.setEncoding('utf8').setNoDelay(true);
    socket.on('data', chunk => {
      this.#buffer += chunk;
      if (this.#buffer.length > 524288) return this.close();
      for (let pos; (pos = this.#buffer.indexOf('\n')) >= 0;) {
        const text = this.#buffer.slice(0,pos);
        this.#buffer = this.#buffer.slice(pos+1);
        let packet;
        try { packet = JSON.parse(text); } catch { return this.close(); }
        if (packet?.event) {
          for (const fn of this.#subscribers) fn(packet);
          continue;
        }
        const task = this.#queue.get(packet?.id);
        if (!task) continue;
        clearTimeout(task.timer);
        this.#queue.delete(packet.id);
        if (packet.ok) task.resolve(packet);
        else task.reject(error(packet.error || 'game_error'));
      }
    });
    socket.on('close', () => this.close());
    socket.on('error', () => this.close());
  }
  static async open(port,token) {
    const socket = net.createConnection({host:loopback,port});
    const game = new Game(socket);
    try {
      await once(socket,'connect',{signal:AbortSignal.timeout(3000)});
      const reply = await game.send('hello',{token});
      if (reply.protocol!==1) throw error('unexpected_protocol');
      await game.send('subscribe');
      return game;
    } catch (err) { game.close(); throw err; }
  }
  listen(fn) {
    this.#subscribers.add(fn);
    return () => this.#subscribers.delete(fn);
  }
  send(op,fields = {}) {
    if (this.closed) return Promise.reject(error('game_closed'));
    const id = String(++this.#id);
    return new Promise((resolve,reject) => {
      const timer = setTimeout(() => {
        this.#queue.delete(id);
        reject(error('game_timeout'));
        this.close();
      },this.timeoutMs);
      this.#queue.set(id,{resolve,reject,timer});
      this.#socket.write(JSON.stringify({...fields,op,id})+'\n');
    });
  }
  async read(player) { return this.send('state', player===undefined ? {} : {player}); }
  async take() {
    const info = await this.read();
    if (!info.state?.broadcast || info.state.paused || info.state.cleared || info.modal ||
        info.slots?.length!==2 || !info.slots.every(s=>s.eligible && s.provider==='atlas' && (!s.claimed || s.owned)))
      throw error('game_not_ready');
    try {
      for (const player of [0,1]) await this.send('claim',{player});
      await this.session('start',info.run);
      return info.run;
    } catch (err) { await this.release(); throw err; }
  }
  session(action,run) { return this.send('session',{action,run}); }
  async release() {
    if (this.closed) return;
    try {
      const info = await this.read();
      if (info.slots.every(s=>s.owned)) await this.session('stop',info.run).catch(()=>{});
      for (const slot of info.slots) if (slot.owned) await this.send('release',{player:slot.player});
    } catch { this.close(); }
  }
  close() {
    if (this.closed) return;
    this.closed = true;
    this.#socket.destroy();
    for (const task of this.#queue.values()) {
      clearTimeout(task.timer);
      task.reject(error('game_closed'));
    }
    this.#queue.clear();
    for (const fn of this.#subscribers) fn({event:'closed'});
    this.#subscribers.clear();
  }
}

export async function startGame(exe, stage = 1, args = [], journey = false, filmDir = null, unassisted = false) {
  if (!Number.isInteger(stage) || stage<1 || stage>(journey?17:26))
    throw error(journey?'invalid_journey':'invalid_stage');
  const server = net.createServer();
  server.listen(0,loopback);
  await once(server,'listening');
  const port = server.address().port;
  await new Promise(resolve=>server.close(resolve));
  const token = randomBytes(24).toString('hex');
  // The secret is single-use per process and is never placed in arguments, logs or files.
  const child = spawn(exe,[...args,'--','--watch','--broadcast',(journey?'--journey=':'--stage=')+stage,
    ...(unassisted ? ['--unassisted'] : []),
    ...(args.includes('--headless') || filmDir ? ['--verify'] : [])],
    {cwd:dirname(exe), windowsHide:!!filmDir || args.includes('--headless'),stdio:'ignore',
      env:{...process.env,...(filmDir?{FILM_DIR:filmDir}:{}),RABIDORA_PORT:String(port),RABIDORA_HANDSHAKE:token}});
  let failed = false;
  child.on('error',()=>{failed=true;});
  let game;
  try {
    for (let i=0;i<125;++i) {
      if (failed || child.exitCode!==null) throw error('game_launch_failed');
      try { game=await Game.open(port,token); break; }
      catch (e) { if (e.code!=='ECONNREFUSED') throw e; }
      await delay(100);
    }
    if (!game) throw error('game_launch_timeout');
    if (filmDir) game.timeoutMs=20000;
    const ready = await game.read();
    if (unassisted && ready.state?.unassisted!==true) throw error('unassisted_unavailable');
    if (!ready.state?.broadcast || !ready.state.on_hold ||
        (journey?ready.state.journey?.level:ready.state.room)!==stage)
      throw error('not_on_hold');
    return {child,game};
  } catch (e) {
    game?.close();
    if (!failed && child.exitCode===null) child.kill();
    throw e;
  }
}
