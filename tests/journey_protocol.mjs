// Pure protocol fixtures. No sockets, game, media or provider.
import assert from 'node:assert/strict';
import { actionFor, createSession } from '../tools/atlas/session/conductor.mjs';

function fakeBoard() {
  return { broadcast:true, room:20, title:'離れても届く', journey:{level:7,section:2,sections:2},
    objective:'合図を届けよう', devices:{}, players:[{x:100,y:660},{x:970,y:660}],
    relay:{phase:'input',round:1,reader:0,operator:1,length:3,progress:0,code:['circle','triangle','square']},
    opportunities:[[],['circle','triangle','square'].map(target=>({target,label:target}))] };
}
const state=fakeBoard();
const sent=[], requests=[], events=[];
let reply;
const game={
  listen:()=>()=>{}, take:async()=>1, release:async()=>{},
  read:async player=>{
    const view=structuredClone(state);
    if (player!==view.relay?.reader && view.relay) delete view.relay.code;
    return {run:1,state:view,slots:[{owned:true},{owned:true}]};
  },
  send:async (op,data)=>{sent.push({op,...data});return {action_id:7};},
};
const session=createSession({game,cast:{luna:{},athena:{}},personas:{},
  budgetUSD:0.01,opts:{recall:()=>'',maxTurns:20},worldLog:e=>events.push(e),
  llm:{chat:async req=>{requests.push(req);return {json:reply,usage:{costUSD:0}};}}});

async function turn(say,targets=[],change=()=>{}) {
  const who=session.llm.nextWho();
  reply={say,expr:'通常',kana:say,moves:targets.map(target=>({cmd:'task',target}))};
  await session.llm.chat();
  const req=requests.at(-1);
  assert.equal(req.schema.properties.moves.minItems,targets.length);
  change();
  session.played({event:'started',who,text:say});
  await session.flush();
  return JSON.parse(req.messages[1].content);
}
const reader=await turn('丸、三角、四角だよ',[],()=>{state.relay.round=2;});
assert.equal(reader.通信.読取機の表示,'丸 → 三角 → 四角');
assert.equal(sent.length,0);
assert.equal(events.at(-1).kind,'superseded');
const operator=await turn('ここで待ってるね');
assert.equal(operator.通信.読取機の表示,undefined);
assert.equal(operator.現在.relay.code,undefined);
assert.deepEqual(operator.利用できる操作.選べる目標,[]);
await turn('丸、三角、四角だよ');
state.relay.heard=state.relay.code;
await turn('順番に押すね',state.relay.heard);
assert.deepEqual(sent.at(-1).action.steps.map(step=>step.target),state.relay.heard);
state.room=6;
delete state.relay;
state.journey={level:3,section:2,sections:2};
state.opportunities=[[{target:'route_near',label:'手前へ'},{target:'route_far',label:'奥のかけらへ'}],[]];
const wind=await turn('奥に電気を送るよ',['route_far']);
assert.equal(wind.現在.journey.level,3);
assert.equal(sent.at(-1).action.target,'route_far');
assert.throws(()=>actionFor([{cmd:'task',target:'route_far'}],state,1),/target_unavailable/);
state.opportunities=[[],[]];
game.send=async()=>{state.cleared=true; throw Object.assign(Error('not_playable'),{code:'not_playable'});};
await turn('出口で待ってるね');
assert.equal(events.at(-1).kind,'superseded');
state.cleared=false;
game.send=async()=>{throw Object.assign(Error('not_playable'),{code:'not_playable'});};
await turn('こっちを確認するね');
assert.equal(events.at(-1).kind,'rejected');

game.send=async (op,data)=>{sent.push({op,...data});return {action_id:7};};
const choices=ids=>ids.map(target=>({target,label:target}));
const symbols=['circle','triangle','square'];
state.room=20;
state.journey={level:7,section:2,sections:2};
state.relay={phase:'memory',round:2,reader:1,operator:0,code:['circle','circle','circle'],
  memory:{history:['circle','square','triangle','triangle','circle','square'],actor:1,back:4,answers:[]}};
state.opportunities=[[],choices(symbols.map(id=>'memory_athena_'+id))];
const athena=await turn('四つ前は四角ね',['memory_athena_square']);
assert.equal(athena.現在.relay.code,undefined);
assert.equal(athena.通信.自分の役割,undefined);
assert.deepEqual(athena.現在.relay.memory,state.relay.memory);
assert.match(requests.at(-1).messages[0].content,/history\.length - 1 - back/);
assert.equal(sent.at(-1).action.target,'memory_athena_square');
state.relay.memory={...state.relay.memory,actor:0,back:1,answers:['square']};
state.opportunities=[choices(symbols.map(id=>'memory_luna_'+id)),[]];
const luna=await turn('そこから三つ先は丸だね',['memory_luna_circle']);
assert.deepEqual(luna.現在.relay.memory,state.relay.memory);
assert.equal(sent.at(-1).action.target,'memory_luna_circle');
const waiting=await turn('丸で合ってるわ');
assert.deepEqual(waiting.利用できる操作.選べる目標,[]);
assert.equal(sent.at(-1).op,'speak');

state.room=38;
state.journey={level:12,section:2,sections:2};
delete state.relay;
const power={target:20,limit:4,volts:[[9,6,14,7],[6,14,11,8]],
  heat:[[3,1,1,1],[1,1,3,1]],selected:[0,0],locked:[false,false],feedback:''};
state.crossing={power};
state.opportunities=power.volts.map(row=>choices(row.map((_,index)=>`power_${index}`)));
const lunaPower=await turn('こっちは十四ボルトで送るよ',['power_2']);
assert.deepEqual(lunaPower.現在.crossing.power,power);
assert.match(requests.at(-1).messages[0].content,/発熱の合計を limit 以下/);
assert.equal(sent.at(-1).action.target,'power_2');
power.locked[0]=true;
power.selected[0]=2;
state.opportunities[0]=[];
const athenaPower=await turn('六ボルトで合わせるわ',['power_0']);
assert.deepEqual(athenaPower.現在.crossing.power.locked,[true,false]);
assert.match(requests.at(-1).messages[0].content,/相方が locked/);
assert.equal(sent.at(-1).action.target,'power_0');

await session.stop();
console.log('PASS isolated journey protocol, deferred speech, private code, operator sequence, route choice, memory, power');
