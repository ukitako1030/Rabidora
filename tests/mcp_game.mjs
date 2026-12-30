// Two independent MCP clients, a real Windows session credential and Godot physics. No inference.
import assert from 'node:assert/strict';
import { spawn, execFileSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { once } from 'node:events';
import { createInterface } from 'node:readline';
import { resolve } from 'node:path';
import { setTimeout as wait } from 'node:timers/promises';

const root = resolve(import.meta.dirname, '..');
const server = resolve(process.env.RABIDORA_TEST_MCP_ROOT || root, 'tools/mcp/server.mjs');
const id = randomBytes(8).toString('hex');
const env = { ...process.env, RABIDORA_MCP_TEST_ID: id };
const exe = process.argv[2] || 'C:/Godot_v4.7-stable_win64.exe/Godot_v4.7-stable_win64_console.exe';
const capture = process.argv.includes('--capture');
const children = [];
const start = (file, args) => {
  const child = spawn(file, args, { cwd: root, env, windowsHide: true, stdio: ['pipe', 'pipe', 'inherit'] });
  children.push(child);
  return child;
};
const timeout = setTimeout(() => { for (const child of children) child.kill(); }, 75000);

async function client() {
  const child = start(process.execPath, [server]);
  const lines = createInterface({ input: child.stdout })[Symbol.asyncIterator]();
  let serial = 0;
  async function request(method, params) {
    child.stdin.write(JSON.stringify({ jsonrpc: '2.0', id: ++serial, method, params }) + '\n');
    const { value } = await lines.next();
    assert.ok(value && !/[a-f0-9]{48}/.test(value), 'a reply with no session key');
    const reply = JSON.parse(value);
    assert.equal(reply.id, serial);
    assert.ok(!reply.error, JSON.stringify(reply.error));
    return reply.result;
  }
  await request('initialize', { protocolVersion: '2025-11-25', clientInfo: { name: 'test', version: '1' }, capabilities: {} });
  child.stdin.write('{"jsonrpc":"2.0","method":"notifications/initialized"}\n');
  assert.deepEqual((await request('tools/list')).tools.map(t => t.name), ['rabidora_join','rabidora_state','rabidora_turn','rabidora_leave']);
  return async (method, args = {}, error) => {
    const r = await request('tools/call', { name: 'rabidora_' + method, arguments: args });
    const text = r.content[0].text;
    if (error) { assert.equal(r.isError, true); assert.match(text, error); return; }
    assert.ok(!r.isError, text);
    const result = JSON.parse(text);
    if (r.content.length > 1) result.images = r.content.slice(1);
    return result;
  };
}

try {
  const luna = await client(), athena = await client();
  await luna('join', { player: 0 }, /接続できません/);
  const flags = capture ? ['--position', '4000,2000', '--disable-vsync'] : ['--headless'];
  const game = start(exe, [...flags, '--audio-driver', 'Dummy', '--path', '.', '--script', 'tests/mcp_game.gd',
    '--', '--verify', ...(capture ? ['--capture'] : [])]);
  const exited = once(game, 'exit');
  let ready = false;
  for await (const line of createInterface({ input: game.stdout })) {
    if (line === 'MCP_READY') { ready = true; break; }
  }
  assert.ok(ready, 'game ready');
  const { run, board } = await luna('join', { player: 0 });
  assert.ok(Array.isArray(board.choices) && !board.opportunities);
  await luna('join', { player: 1 }, /担当を変える/);
  await athena('join', { player: 0 }, /担当中/);
  const joined = await athena('join', { player: 1 });
  assert.equal(joined.run, run);
  const messages = joined.messages.length ? joined.messages : (await athena('state', { wait_ms: 1200 })).messages;
  assert.equal(messages[0].text, '右をお願い');
  assert.deepEqual((await luna('state')).messages, []);
  await luna('turn', { run, player: 1, say: '不正' }, /引数/);
  await luna('turn', { run: run - 1, say: '不正' }, /場面/);
  await athena('turn', { run, action: { cmd: 'guide' } }, /引数/);
  const turn = await luna('turn', { run, say: '合流しよう', action: { cmd: 'move_right', seconds: 0.45 } });
  assert.ok(turn.spoken && turn.accepted);
  assert.equal(turn.board.players[0].last_action.status, 'done');
  assert.ok(turn.board.players[0].x > board.players[0].x);
  assert.ok((await athena('state')).board.dialogue.some(item => item.text === '合流しよう'));
  let pending = true;
  const waiting = athena('state', { wait_ms: 4000 }).then(() => { pending = false; });
  await wait(250);
  assert.ok(pending, 'unchanged state is still waiting before the partner leaves');
  assert.equal((await luna('leave')).left, true);
  const leftAt = performance.now();
  await waiting;
  assert.ok(performance.now() - leftAt < 2000, 'a partner leaving should wake a pending state call');
  await luna('state', {}, /未接続/);
  await wait(120);
  assert.equal((await luna('join', { player: 0 })).player, 0);
  const rejoinedAt = performance.now();
  await athena('state', { wait_ms: 4000 });
  assert.ok(performance.now() - rejoinedAt < 2000, 'rejoin between calls must be returned promptly');
  await athena('turn', { run, say: 'おしまい' });
  let wind = await luna('state', { wait_ms: 3000 });
  if (wind.board.room !== 6) wind = await luna('state', { wait_ms: 3000 });
  assert.equal(wind.board.room, 6);
  const task = async (client, target) => {
    let result = await client('turn', { run: wind.run, action: { cmd: 'task', target }, wait_ms: 8000 });
    for (let i = 0; i < 3 && result.board.players[result.player].last_action.status === 'running'; ++i)
      result = await client('state', { wait_ms: 4000 });
    assert.equal(result.board.players[result.player].last_action.status, 'done', target);
    return result;
  };
  await task(athena, 'trim_low');
  await task(athena, 'trim_high');
  const powered = await task(luna, 'relay_power');
  assert.match(powered.next_step, /待/);
  const idleAt = performance.now();
  await luna('state', { wait_ms: 350 });
  assert.ok(performance.now() - idleAt >= 300, 'unchanged boards should not spin');
  const proposal = await task(athena, 'recommend_far');
  assert.deepEqual(proposal.board.choices, []);
  const before = performance.now();
  const pick = await luna('state', { wait_ms: 4000 });
  const elapsed = performance.now() - before;
  console.log('03 handoff after proposal (4000 ms wait):', Math.round(elapsed), 'ms');
  assert.deepEqual(pick.board.choices.map(c => c.target), ['route_near', 'route_far']);
  assert.equal(pick.board.wind.proposed, 'far');
  assert.match(pick.next_step, /board.choices/);
  assert.match(pick.board.objective, /ルナ/);
  assert.ok(elapsed < 2000, 'new choices between calls must be returned promptly');
  await wait(250);
  await task(luna, 'route_near');
  await luna('turn', { run: wind.run, say: 'ルート決定' });
  async function until(client, predicate) {
    for (let i = 0; i < 40; ++i) {
      const reply = await client('state', { wait_ms: 400 });
      if (predicate(reply.board.puzzle)) return reply;
      await wait(30);
    }
    assert.fail('game did not reach the expected puzzle state');
  }
  const reserve = (run, choice) => ({ run, action: { cmd: 'reserve', choice } });
  const consult = (run, turn, choice, settled, say) => ({ run, action: { cmd: 'consult', turn, choice, settled }, say });
  const decide = async (run, visual) => {
    const first = await luna('turn', reserve(run, 'A'));
    assert.equal(first.board.puzzle.consult.next, 'wait');
    const other = await athena('state');
    assert.match(other.next_step, /reserve/);
    const hidden = other.board.puzzle;
    assert.deepEqual(hidden.ready, [true, false]);
    assert.ok(!hidden.consult.open && !hidden.consult.picks && !hidden.consult.opening_picks && !hidden.consult.lines);
    assert.ok(!hidden.frames && !hidden.solution && !hidden.reason);
    await athena('turn', reserve(run, 'B'));
    const start = await until(luna, p => p?.consult.next === 'consult');
    assert.match(start.next_step, /consult/);
    assert.deepEqual(start.board.puzzle.consult.picks, ['A', 'B']);
    await athena('turn', consult(run, 0, 'B', true, '手番外'), /順番/);
    const line = visual ? '私はAかな。裏側の金色の部分も見てみよう。' : '私はAだと思う。条件を一つずつ確かめよう。';
    const sent = await luna('turn', consult(run, 0, 'A', false, line));
    assert.ok(sent.accepted && sent.spoken);
    const next = await until(athena, p => p?.consult.next === 'consult');
    const state = next.board.puzzle.consult;
    assert.deepEqual(state.lines, [{ player: 0, say: line, choice: 'A', attempt: 1 }]);
    await athena('turn', consult(run, 0, 'B', true, '古い手番'), /順番/);
    await athena('turn', consult(run, state.turn, 'B', true, visual ? '2枚目で金色の部品が見えるよ。Bはどう？' : '最後の条件も合わせると、Bが残るよ。'));
    const third = (await until(luna, p => p?.consult.next === 'consult')).board.puzzle.consult;
    assert.deepEqual(third.settled, [false, true]);
    await luna('turn', consult(run, third.turn, 'B', true, 'なるほど！ それなら私もBに賛成。'));
    const decided = (await until(athena, p => p?.consult.next === 'result')).board.puzzle;
    assert.ok(['wrong', 'won'].includes(decided.phase));
    assert.deepEqual(decided.consult.opening_picks, ['A', 'B']);
    assert.deepEqual(decided.consult.picks, ['B', 'B']);
    assert.deepEqual(decided.consult.settled, [true, true]);
    assert.equal(decided.consult.retrying, decided.phase === 'wrong');
    const late = await luna('turn', consult(run, 3, 'B', true, '判定中の発言'));
    assert.equal(late.accepted, false);
    assert.equal(late.board.puzzle.consult.next, 'result');
    assert.equal(late.board.puzzle.consult.lines.length, 3);
  };
  const quiz = await until(luna, p => p?.kind === 'quiz');
  assert.equal(quiz.board.puzzle.total, 2);
  assert.equal(quiz.board.puzzle.number, 1);
  await decide(quiz.run, false);
  if (capture) {
    const space = await until(luna, p => p?.frame_count === 4);
    assert.equal(space.board.puzzle.number, 2);
    const other = await athena('state');
    assert.equal(space.images.length, 4);
    for (const img of space.images) {
      assert.equal(img.type, 'image');
      assert.equal(img.mimeType, 'image/png');
      assert.equal(Buffer.from(img.data, 'base64').subarray(1, 4).toString(), 'PNG');
    }
    assert.equal(new Set(space.images.map(img => img.data)).size, 4);
    assert.deepEqual(space.images, other.images);
    assert.ok(!(await luna('state')).images);
    assert.deepEqual((await luna('state', { images: true })).images, space.images);
    await luna('turn', reserve(quiz.run, 'A'), /場面/);
    await decide(space.run, true);
  }
  assert.equal((await exited)[0], 0);
  await luna('join', { player: 0 }, /接続できません/);
  console.log('PASS MCP: settings, Windows session, two players, chat, movement, leave/rejoin, route handoff, sealed answers, turn order, consensus, cleanup' + (capture ? ', four visual frames' : ''));
} finally {
  clearTimeout(timeout);
  for (const child of children) if (child.exitCode === null) child.kill();
  execFileSync(resolve(root, 'build/tools/RabidoraKeys.exe'), ['delete', 'test-' + id + '/mcp'], { windowsHide: true });
}
