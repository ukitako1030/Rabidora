// Exercises the real Godot bridge and the ATLAS planner with a local model stub.
import assert from 'node:assert/strict';
import net from 'node:net';
import {once} from 'node:events';
import {spawn} from 'node:child_process';
import {randomBytes} from 'node:crypto';
import {resolve} from 'node:path';
import {setTimeout as wait} from 'node:timers/promises';
import {Game} from '../tools/atlas/session/game.mjs';
import {createSession} from '../tools/atlas/session/conductor.mjs';

const exe=process.env.RABIDORA_TEST_EXE || process.argv[2] || 'C:/Godot_v4.7-stable_win64.exe/Godot_v4.7-stable_win64_console.exe';
const args=['--headless','--audio-driver','Dummy'];
if (!process.env.RABIDORA_TEST_EXE) args.push('--path',resolve(import.meta.dirname,'..'));
const casts={luna:{model:'test-first'},athena:{model:'test-second'}};
const testSlots=[{owned:true},{owned:true}];

async function until(check) {
  for (let i=0;i<200;i++) {
    if (await check()) return;
    await wait(60);
  }
  assert.fail('timed out waiting for puzzle state');
}

async function realGame() {
  const server=net.createServer();
  server.listen(0,'127.0.0.1');
  await once(server,'listening');
  const {port}=server.address();
  await new Promise(done=>server.close(done));
  const token=randomBytes(24).toString('hex');
  const child=spawn(exe,[...args,'--','--emergency','--broadcast','--unassisted','--verify'],{
    windowsHide:true,stdio:['ignore','ignore','inherit'],
    env:{...process.env,RABIDORA_PORT:String(port),RABIDORA_HANDSHAKE:token},
  });
  let game, session;
  const requests=[], publicLines=[], packets=[];
  const first=Promise.withResolvers();
  try {
    await until(async()=>{
      assert.equal(child.exitCode,null);
      try { game=await Game.open(port,token); return true; }
      catch(e) { if (e.code!=='ECONNREFUSED') throw e; }
    });
    assert.equal((await game.read()).state.puzzle.phase,'play');
    game.listen(packet=>packets.push(packet));
    session=createSession({game,cast:casts,personas:{luna:{name:'PRIVATE_PERSONA'}},budgetUSD:1,
      opts:{maxTurns:3,recall:()=>{throw Error('unexpected recall');}},
      log:line=>publicLines.push(line),worldLog:line=>publicLines.push(line),
      llm:{async chat(req) {
        requests.push(req);
        assert.equal(req.schemaName,'rabidora_puzzle');
        assert.deepEqual(req.schema.properties.choice.enum,['A','B','C','D','E','F']);
        const {rules,lines,cells,rejected,...privateFields}=JSON.parse(req.messages[1].content);
        assert.ok(rules && lines.length===5 && cells.length===6 && rejected.length===0);
        assert.deepEqual(privateFields,{});
        assert.doesNotMatch(JSON.stringify(req),/PRIVATE_|opportunities|solution|guide/);
        const [vmin,vmax,amin,amax,forbidden]=lines.map(line=>Number(line.match(/\d+/)[0]));
        const matching=cells.filter(c=>c.connected && c.v>=vmin && c.v<=vmax && c.v!==forbidden && c.amps>=amin && c.amps<=amax);
        assert.equal(matching.length,1);
        if (requests.length===1) await first.promise;
        return {json:{choice:matching[0].id,say:'PRIVATE_ANSWER'},usage:{costUSD:0.01}};
      }}});
    session.comment({text:'PRIVATE_COMMENT'});
    session.direct({text:'PRIVATE_DIRECTION'});
    const planning=assert.rejects(session.llm.chat(),{code:'demo_end'});
    await until(()=>requests.length===1);
    const {run}=await game.read();
    await assert.rejects(game.send('speak',{run,player:0,text:'PRIVATE_INJECTION'}),{code:'not_playable'});
    await assert.rejects(game.send('act',{run,player:0,action:{cmd:'input',steps:[]}}),{code:'invalid_action'});
    await assert.rejects(game.send('act',{run:run-1,player:0,action:{cmd:'reserve',choice:'A'}}),{code:'stale_run'});
    assert.deepEqual((await game.read()).state.puzzle.ready,[false,false]);
    await session.pause();
    first.resolve();
    await wait(250);
    assert.equal(requests.length,1);
    assert.deepEqual((await game.read()).state.puzzle.ready,[false,false]);
    await session.resume();
    await until(async()=>(await game.read()).state.puzzle?.ready.every(Boolean));
    assert.equal(requests.length,2);
    assert.deepEqual(requests.map(r=>r.model),['test-first','test-second']);
    assert.equal(requests[0].messages[1].content,requests[1].messages[1].content);
    await until(async()=>(await game.read()).state.puzzle?.phase==='won');
    await planning;
    assert.equal(requests.length,2);
    assert.equal(session.state().costUSD,0.02);
    assert.deepEqual(session.tail(),[]);
    assert.doesNotMatch(JSON.stringify([publicLines,packets]),/PRIVATE_|"event":"speech"|"cmd":"reserve"/);
  } finally {
    first.resolve();
    await session?.stop().catch(()=>{});
    game?.close();
    if (child.exitCode===null) child.kill();
  }
}

async function simulations() {
  const cards=['A','B','C','D','E','F'].map(id=>({id,v:12,amps:8,connected:true}));
  const board={phase:'play',lines:['clue'],rules:'select a power supply',cells:cards,ready:[false,false]};
  let run=1, puzzle=board, calls=0;
  const actions=[];
  const game={listen:()=>()=>{},take:async()=>1,release:async()=>{},
    read:async()=>({run,state:{broadcast:true,room:29,puzzle},slots:testSlots}),
    send:async(op,data)=>{actions.push({op,...data}); puzzle.ready[data.player]=true; return {ok:true};},
  };
  const sessionFor=(maxTurns,chat)=>createSession({game,cast:casts,budgetUSD:1,
    opts:{maxTurns,recall:()=>''},llm:{chat}});
  const capped=sessionFor(1,async()=>{calls++; return {json:{choice:'D'},usage:{costUSD:0.01}};});
  await assert.rejects(capped.llm.chat(),{code:'ktane_setup'});
  assert.equal(calls,1);
  assert.equal(actions.length,1);
  await capped.stop();

  puzzle={...board,ready:[false,false]};
  const stale=sessionFor(3,async()=>{
    calls++;
    if (run===1) { run=2; puzzle={...board,ready:[false,false]}; return {json:{choice:'D'}}; }
    throw Error('PRIVATE_PROVIDER_ERROR');
  });
  await assert.rejects(stale.llm.chat(),err=>err.code==='ktane_setup' && !err.message.includes('PRIVATE_'));
  assert.equal(calls,3);
  assert.equal(actions.length,1);
  await stale.stop();
}

await simulations();
await realGame();
console.log('PASS emergency puzzle ATLAS: private reservation, two models, pause, stale reply and budget');
