import {test} from 'node:test';
import assert from 'node:assert/strict';
import {board,choices,selectSpeech,createDuet} from '../tools/atlas/session/duet.mjs';

const dummy={name:'test',callsPartner:'friend',persona:'',speech:''};
function setup(){
 const s={title:'test',players:[{},{}],opportunities:[[{target:'drive'}],[{target:'pilot'}]]};
 const sent=[],bids=[[],[]],history=[];
 const game={listen:()=>()=>{},read:async i=>({run:1,slots:[{owned:true},{owned:true}],
   state:{...s,relay:s.relay&&{...s.relay,...(i===s.relay.reader?{code:['square','circle']}: {})}}}),
   async send(op,data){sent.push({op,...data});return {action_id:sent.length}}};
 const duo=createDuet({game,run:1,personas:{luna:dummy,athena:dummy},history,
   ask:async(i,type,schema,prompt,ctx)=>{
    if(type==='control')return {targets:[ctx.候補[0]]};
    return bids[i].shift()??{say:'',urge:'黙る'};
   },voice:async()=>({duration:1}),recall:()=>[],log:()=>{}});
 return {duo,s,sent,bids,history};
}
test('both controllers submit in the same frame without either speaking',async()=>{
 const {duo}=setup(),{lines,actions}=await duo.tick(10);
 assert.equal(lines.length,0);
 assert.deepEqual(actions.map(a=>a.frame),[10,10]);
 assert.deepEqual(actions.map(a=>a.action.target).sort(),['drive','pilot']);
});
test('speech can continue, overlap, or stop independently of a running movement',async()=>{
 const {duo,s,bids}=setup();
 s.players[0].last_action={status:'running'};
 assert.deepEqual(choices(s,0),[]);
 bids[0].push({say:'あっ',urge:'話す'},{say:'こっち！',urge:'話す'});
 await duo.tick(30);await duo.tick(70);
 bids[1].push({say:'待って',urge:'割り込む'});
 const {lines}=await duo.tick(139);
 assert.deepEqual(lines.map(l=>l.i),[0,0,1]);
 assert.ok(lines[2].start<lines[1].end);
 assert.ok(lines[1].start>lines[0].end);
});
test('private code is withheld and is delivered only after playback',async()=>{
 const {duo,s,sent,bids}=setup();
 s.relay={phase:'input',reader:0,operator:1,length:2,progress:0};
 s.opportunities=[[],[{target:'circle'},{target:'square'}]];
 assert.throws(()=>board({...s,relay:{...s.relay,code:['square']}},1));
 assert.deepEqual(choices(s,1),[]);
 bids[0].push({say:'四角、丸',urge:'伝言'});
 await duo.tick(24);await duo.tick(83);
 assert.equal(sent.length,0);
 await duo.tick(84);
 assert.equal(sent.length,1);assert.equal(sent[0].text,'四角、丸');
});
test('silent cleared room can finish',async()=>{
 const {duo,s,bids}=setup();s.cleared=true;
 bids[1].push({say:'出口まで歩いて。',urge:'話す'});
 assert.equal((await duo.tick(0)).lines.length,0);
 assert.ok((await duo.tick(180)).done);
});
test('pass and out-of-context responses cannot take the floor',()=>{
 assert.equal(selectSpeech([{say:'',urge:'話す'},{say:'…',urge:'黙る'}]),undefined);
});
test('controllers can issue a new action during a spoken line',async()=>{
 const {duo,s,sent,bids}=setup();
 bids[0].push({say:'えっ、うそ！',urge:'話す'});
 await duo.tick(30);
 s.opportunities=[[],[{target:'exit'}]];
 const {lines}=await duo.tick(55);
 assert.equal(lines.length,1);
 assert.ok(lines[0].end>55);
 assert.equal(sent.at(-1).action.target,'exit');
});
test('no chatter or fresh button presses during a running sequence',async()=>{
 const {duo,s,bids,sent}=setup();
 s.relay={phase:'input',reader:0,operator:1,heard:['circle']};
 s.players[1].last_action={status:'running'};
 s.opportunities=[[],[{target:'circle'}]];
 bids[1].push({say:'待って！',urge:'割り込む'});
 assert.equal((await duo.tick(20)).lines.length,0);
 assert.equal(sent.length,0);
});
test('an incorrect signal cannot become a voiced instruction',async()=>{
 const {duo,s,bids}=setup();
 s.relay={phase:'input',reader:0,operator:1};
 s.opportunities=[[],[]];
 bids[0].push({say:'丸、四角',urge:'伝言'});
 assert.equal((await duo.tick(20)).lines.length,0);
});
