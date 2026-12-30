// Loopback-only rehearsal. Replace the model and speech synthesis, keep the
// actual ATLAS turn scheduler, private views, playback callbacks and game socket.
import assert from 'node:assert/strict';
import {resolve} from 'node:path';
import {setTimeout as delay} from 'node:timers/promises';
import {startGame} from '../tools/atlas/session/game.mjs';
import {createSession} from '../tools/atlas/session/conductor.mjs';

const exe = process.env.RABIDORA_TEST_EXE || 'C:/Godot_v4.7-stable_win64.exe/Godot_v4.7-stable_win64_console.exe';
// Use real 60 Hz physics. Scaling the simulation clock also changes jump distance.
const args = ['--headless','--audio-driver','Dummy'];
if (process.env.RABIDORA_TEST_LOG) args.push('--log-file',process.env.RABIDORA_TEST_LOG);
if (!process.env.RABIDORA_TEST_EXE) args.push('--path',resolve(import.meta.dirname,'..'));
const first = Number(process.argv[2] || 1);
const last = Number(process.argv[3] || (first>12 ? 17 : 12));
const {game,child} = await startGame(exe,first,args,true);
let current,turns=0,previous,completed=0,commands=0;
const rejected=[];
function powerChoice(board, player, available) {
  const {target,limit,volts,heat,selected,locked}=board;
  let best;
  for (const [luna,lunaVolts] of volts[0].entries()) {
    for (const [athena,athenaVolts] of volts[1].entries()) {
      const indexes=[luna,athena];
      if (locked.some((value,side)=>value && indexes[side]!==selected[side])) continue;
      if (lunaVolts+athenaVolts!==target || (limit>0 && heat[0][luna]+heat[1][athena]>limit)) continue;
      const id=`power_${indexes[player]}`;
      if (available.includes(id) && (!best || lunaVolts>best.lunaVolts)) best={id,lunaVolts};
    }
  }
  assert.ok(best,'public power board has a compatible candidate');
  return best.id;
}
const llm = {async chat(request) {
  const view = JSON.parse(request.messages[1].content);
  current = view.現在;
  const i = view.自分の番号;
  const controls = view.利用できる操作;
  const available = controls.選べる目標.map(choice=>choice.target);
  let targets = [];
  if (current.room!==previous) {
    previous = current.room;
    turns = 0;
    console.log('Entering',current.room,current.label);
  }
  const longRoom = current.room>=27;
  if (++turns > (longRoom?310:110) || current.play_time > (longRoom?145:65))
    throw Error(JSON.stringify({room:current.room,objective:current.objective,players:current.players,controls,flags:current.flags,errors:rejected.slice(-3)}));
  if (current.relay?.phase==='input' && current.relay.operator===i) {
    assert.equal(current.relay.code,undefined);
    if (available.length) targets = controls.聞いた残りの記号;
  } else if (current.relay?.phase==='memory') {
    assert.equal(current.relay.code,undefined);
    const {history,actor,back}=current.relay.memory;
    if (available.length) {
      assert.equal(actor,i);
      const choice=`memory_${i===0?'luna':'athena'}_${history.at(-1-back)}`;
      assert.ok(available.includes(choice));
      targets=[choice];
    }
  } else if (available.some(id=>id.startsWith('power_')) && current.crossing?.power) {
    targets=[powerChoice(current.crossing.power,i,available)];
  } else if (available.length) {
    const choice = available.includes('route_far')?'route_far':
      available.includes('recommend_far')?'recommend_far':
      available.includes('a') && available.includes('b')?available[i]:available[0];
    targets = [choice];
  }
  const moves = targets.map(target=>({cmd:'task',target}));
  const say = view.通信?.読取機の表示 || (moves.length?'こっちは任せて！':'ここで見てるよ。');
  return {json:{say,kana:say,expr:'通常',moves},usage:{costUSD:0}};
}};
const session = createSession({game,llm,cast:{luna:{},athena:{}},personas:{},budgetUSD:1,
  worldLog:event=>{
    if(event.kind==='command') commands++;
    if(event.kind==='rejected') {
      rejected.push(event.reason);
      console.log('Rejected',current?.room,event.who,event.reason);
    }
  },opts:{recall:()=>'',maxTurns:2400,minutes:8,allowGuide:false}});
try {
  while (true) {
    const who=session.llm.nextWho();
    const reply=await session.llm.chat();
    if (current.cleared) {
      completed++;
      console.log('Clear',current.room,'turns',turns,'falls',current.falls,'seconds',current.play_time.toFixed(2));
      if (current.journey.level===last && current.journey.section===current.journey.sections) break;
    }
    await delay(240);
    session.played({event:'started',who,text:reply.json.say.parts[0].text});
    await session.flush();
  }
  assert.deepEqual(rejected,[]);
  console.log('PASS journey broadcast',completed,'rooms,',commands,'accepted commands');
} finally {
  await session.stop().catch(()=>{});
  game.close();
  if(child.exitCode===null) child.kill();
}
