// Real loopback + Godot physics, deterministic substitute for model and playback.
import assert from 'node:assert/strict';
import {resolve} from 'node:path';
import {setTimeout as wait} from 'node:timers/promises';
import {startGame} from '../tools/atlas/session/game.mjs';
import {createSession} from '../tools/atlas/session/conductor.mjs';

const exe=process.env.RABIDORA_TEST_EXE || process.argv[2] || 'C:/Godot_v4.7-stable_win64.exe/Godot_v4.7-stable_win64_console.exe';
const args=['--headless','--audio-driver','Dummy'];
if (!process.env.RABIDORA_TEST_EXE) args.push('--path',resolve(import.meta.dirname,'..'));
const {game,child}=await startGame(exe,6,args,true,null,true);
const packets=[];
const off=game.listen(packet=>packets.push(packet));
const turns=[];
const session=createSession({game,cast:{luna:{},athena:{}},personas:{luna:{name:'SECRET'}},
  budgetUSD:1,opts:{recall:()=>{throw Error('unexpected recall');},maxTurns:5},
  llm:{chat:async req=>{
    assert.doesNotMatch(JSON.stringify(req),/SECRET|opportunities|objective|stage|task|guide|memory_|goal_condition|解法|選べる目標/);
    const {self,board}=JSON.parse(req.messages[1].content);
    assert.equal(self,turns.length%2);
    for (const token of ['jump=true','axis=-1','vertical','use=true','form=true','二人で協力'])
      assert.ok(req.messages[0].content.includes(token));
    assert.equal(typeof board.players[self].can_jump,'boolean');
    assert.equal(typeof board.players[self].can_transform,'boolean');
    assert.deepEqual(board.rules,{
      goal:'記号の順番を合わせる', finish:'二人で出口へ',
      luna:'読取機で記号の順番を確認し、アテナに伝える',
      athena:'ルナから聞いた順番で記号の端末を操作する'
    });
    turns.push(board);
    const steps=self===0 ? [{axis:1,frames:43},{use:true,frames:1}] : [];
    return {json:{say:'試そう',kana:'ためそう',expr:'通常',steps}};
  }}});
try {
  session.comment({text:'SECRET'});
  session.direct({text:'SECRET'});
  for (const who of ['luna','athena','luna']) {
    await session.llm.chat();
    session.played({who,text:'試そう',event:'started'});
    await session.flush();
    if (turns.length===1) await wait(1050);
  }
  assert.equal(turns[0].display,undefined);
  assert.equal(turns[1].display,undefined);
  assert.equal(turns[1].dialogue[0].text,'試そう');
  assert.equal(turns[1].players[0].last_action,undefined);
  assert.equal(turns[2].display.length,3);
  const {run,state}=await game.read();
  assert.equal(state.display,undefined);
  assert.equal(state.opportunities,undefined);
  assert.equal(packets.some(p=>['game','action'].includes(p.event)),false);
  for (const cmd of ['task','guide','go_to','sequence','use_device']) {
    await assert.rejects(game.send('act',{run,player:1,action:{cmd,target:'reader'}}),{code:'invalid_input'});
  }
  console.log('PASS unassisted ATLAS: raw motion, private display, chat, no recall, no guide');
} finally {
  off();
  await session.stop().catch(()=>{});
  game.close();
  if(child.exitCode===null) child.kill();
}
