// Local integration exercise. Uses the ATLAS normal director and an isolated memory DB.
// No user credentials, APIs, saved game or production memory are opened.
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { Readable } from 'node:stream';
import { mkdtemp,rm,readFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join,resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { setTimeout as delay } from 'node:timers/promises';
import { bindGame,findAtlas,loadAtlas,addon } from '../tools/atlas/session/addon.mjs';
import { startGame } from '../tools/atlas/session/game.mjs';
import { actionFor,createSession } from '../tools/atlas/session/conductor.mjs';
const project=resolve(import.meta.dirname,'..');
const exe=process.env.RABIDORA_TEST_EXE || 'C:/Godot_v4.7-stable_win64.exe/Godot_v4.7-stable_win64_console.exe';
const args=process.env.RABIDORA_TEST_EXE ? ['--headless'] : ['--headless','--path',project];
const dir=findAtlas(process.env.RABIDORA_TEST_ATLAS);
const base=await readFile(join(dir,'server.mjs'));
const atlas=await loadAtlas(dir);
const {wav}=await import(pathToFileURL(join(dir,'tests/helpers/fixtures.mjs')));
const model='google/gemini-3.1-flash-lite';
const memoryConfig={enabled:true,model,budgetUSD:0.05,growth:60};
let checks=0;
function check(ok,what) { assert.ok(ok,what); ++checks; console.log('ok',what); }
async function until(check,what,ms=7000) {
  const end=Date.now()+ms;
  while(Date.now()<end) {const x=await check(); if(x) return x; await delay(90);}
  assert.fail('Timeout: '+what);
}
async function api(app,url,data,method=data?'POST':'GET') {
  const text=data?JSON.stringify(data):'';
  const req=Readable.from([Buffer.from(text)]);
  Object.assign(req,{url,method,socket:{localPort:12873},headers:{'content-type':'application/json',host:'127.0.0.1:12873','content-length':String(Buffer.byteLength(text))}});
  let status=0,body='';
  const res={setHeader(){},writeHead(s){status=s;},end(payload){body=String(payload??'');}};
  await app(req,res);
  return {status,body:url.endsWith('.js')?body:JSON.parse(body)};
}
async function testAtlas() {
  const dataDir=await mkdtemp(join(tmpdir(),'rabidora-isolated-'));
  const turns=[], events=[], plans=[];
  let app,instance;
  try {
    instance=await startGame(exe,5,args);
    const {game}=instance;
    bindGame(game);
    const llm={
      listModels:async()=>({models:[{id:model,promptUSD:0.25,completionUSD:1.5}]}),
      async chat(req) {
        if (req.schemaName==='atlas_memory') {
          const {events}=JSON.parse(req.messages[1].content);
          return {json:{medium:'月に変身した。',memories:[{owner:'shared',category:'promise',importance:9,tags:['配管','変身'],sources:[events[0].line],summary:'ルナは月に変身して配管に入ると約束した。'}]},usage:{costUSD:0.001}};
        }
        assert.equal(req.schemaName,'rabidora_turn');
        plans.push(req);
        return {json:{say:plans.length===1?'私が月（ムーン）になって入るよ。':'ここで待つね。',kana:'',expr:'にこ',
          moves:plans.length===1?[{cmd:'transform',target:''}]:[]},usage:{costUSD:0.001,promptTokens:0,completionTokens:0},ms:1};
      }
    };
    app=await atlas.createDuoTalk({dataDir,keys:{elevenlabs:'fixture',openrouter:'fixture',gemini:'fixture'},llm,
      elevenlabs:{speak:async()=>({bytes:wav()}),quota:async()=>null},
      hub:{emit(type,data){events.push({type,data}); if(type==='turn') turns.push(data);}}});
    const post=(u,d)=>api(app,'/api/'+u,d);
    const js=(await api(app,'/duo/app.js')).body;
    check(js.includes('ふたりで実況を始める') && js.includes('chibi:on'),'local control panel and viewer cues are mounted');
    check((await post('session/start',{game:'rabidora'})).status===409,'closed to sessions without long-term memory');
    check(!plans.length && (await game.read()).state.elapsed===0,'no model calls and no movement before approval');
    check((await post('memory',{action:'settings',settings:memoryConfig})).status===200,'enable memory in temporary store only');
    const voices=await api(app,'/api/settings',{tts:{engine:'elevenlabs',elevenlabs:{voices:{luna:'L',athena:'A'}}}},'PUT');
    assert.equal(voices.status,200);
    const start=await post('session/start',{game:'rabidora'});
    check(start.status===200,'normal ATLAS /api/session/start accepted');
    await until(()=>turns.length,'first scripted turn');
    check(!((await game.read()).state.players[0].form),'prepared line does not act before playback');
    check(!turns[0].text.includes('ムーン'),'ATLAS prepares the line by removing its parenthetical note');
    check(plans[0].messages[1].content.includes('valve') && plans[0].messages[1].content.includes('flight_left'),'prompt contains devices and actor state');
    await post('played',{turnId:turns[0].id,event:'started'});
    await until(async()=>(await game.read()).state.players[0].form,'Luna transformed when the prepared line starts');
    check(events.some(e=>e.type==='rabidora' && e.data.session?.forms?.[0]),'transform emitted through ATLAS hub');
    await post('played',{turnId:turns[0].id,event:'ended'});
    await post('session/pause',{});
    await delay(110);
    const hold=(await game.read()).state;
    await delay(120);
    check(hold.on_hold && hold.elapsed===(await game.read()).state.elapsed,'pause freezes physics');
    await post('session/resume',{});
    await delay(120);
    check((await game.read()).state.elapsed>hold.elapsed,'resume unfreezes physics');
    check((await post('session/stop',{})).status===200,'stop accepted');
    await delay(100);
    const off=await game.read();
    check(off.state.on_hold && off.slots.every(s=>!s.owned),'stop releases both controls');
    const memory=await until(async()=>{const m=(await post('memory')).body;return m.total?m:null;},'temporary memory write');
    check(memory.total>0,'heard speech persisted to temporary long-term memory');
    check(addon.snapshot().session.forms.every(f=>!f),'avatar state reset');
  } finally {
    if (app) { await api(app,'/api/session/stop',{}).catch(()=>{}); await app.drain(); }
    await shutdown(instance);
    await rm(dataDir,{recursive:true,force:true});
  }
}
async function shutdown(instance) {
  if(!instance) return;
  const {game,child}=instance;
  game.close();
  if(child.exitCode===null) {const done=once(child,'exit'); child.kill(); await done;}
}
async function testCooperation() {
  const instance=await startGame(exe,1,args);
  const {game}=instance;
  let session;
  try {
    let recall=0,calls=0;
    const moves=[['hold_at','a'],['hold_at','b'],['go_to','exit'],['go_to','exit'],['none','']];
    const testLLM={async chat(req) {
      const [cmd,target]=moves[calls++];
      assert(req.messages[1].content.startsWith('memory test'));
      return {json:{say:'ふたりで行こう'+calls,expr:'通常',moves:[{cmd,target}]},usage:{costUSD:0.01},ms:1};
    }};
    const opt={game,llm:testLLM,cast:{luna:{},athena:{}},personas:{},budgetUSD:1,
      opts:{maxTurns:5,minutes:1,recall:()=>{recall++;return 'memory test';}}};
    session=createSession(opt);
    session.comment({text:'二つの床を同時に踏んで'});
    session.direct({text:'協力してね'});
    const playLine=async()=>{
      const who=session.llm.nextWho(), reply=await session.llm.chat();
      const text=reply.json.say.parts[0].text;
      session.played({who,text,event:'started'});
      await session.flush();
    };
    await playLine();
    await playLine();
    await until(async()=>(await game.read()).state.door>0.95,'door opened using two pressure pads');
    check(true,'two independent actors opened gate without a guide');
    await playLine();
    await playLine();
    await until(async()=>(await game.read()).state.cleared,'both characters at exit');
    check(true,'target commands traversed bridge without a guide');
    const stale=(await game.read()).run;
    await playLine();
    await delay(110);
    check((await game.read()).state.room===2,'advance only after a spoken reaction to clear');
    await assert.rejects(game.send('act',{player:0,run:stale,action:{cmd:'jump'}}),{code:'stale_run'});
    await assert.rejects(session.llm.chat(),{code:'demo_end'});
    check(recall===5 && calls===5,'recall for every line, stale commands and extra calls refused');
    assert.throws(()=>actionFor([{cmd:'bad'}],{}));
    await session.stop();
    await game.take();
    await game.send('release',{player:0});
    await delay(100);
    const frozen=(await game.read()).state;
    await delay(100);
    check(frozen.on_hold && (await game.read()).state.elapsed===frozen.elapsed,'loss of either controller freezes the scene');
    game.close();
  } finally {await session?.stop();await shutdown(instance);}
}
// Exercise the actual relay room, the per-slot protocol and the timing of delayed speech.
async function testRelay() {
  const instance=await startGame(exe,17,args);
  const {game}=instance;
  let session;
  try {
    const calls=[], audit=[];
    const fake={async chat(req) {
      const view=JSON.parse(req.messages[1].content);
      calls.push(view);
      let say='待ってるよ', moves=[];
      const use=target=>({cmd:'use_device',target});
      switch(calls.length) {
        case 1: moves=[use('reader')]; break;
        case 3: say=view.現在.relay.code.join(' '); break;
        case 4: {
          const spoken=view.直前の発話.at(-1);
          assert.equal(spoken.who,'luna');
          moves=spoken.text.split(' ').map(use);
          break;
        }
        case 5: moves=[use('reader')]; break;
      }
      return {json:{say,expr:'通常',moves},usage:{costUSD:0}};
    }};
    session=createSession({game,llm:fake,cast:{luna:{},athena:{}},personas:{},budgetUSD:1,
      worldLog:e=>audit.push(e),opts:{maxTurns:7,minutes:1,recall:()=>''}});
    async function speak(delayUntilExit=false) {
      const who=session.llm.nextWho(), reply=await session.llm.chat();
      const text=reply.json.say.parts[0].text;
      if(delayUntilExit) await until(async()=>(await game.read()).state.relay.phase==='exit','waiting for input sequence');
      session.played({who,text,event:'started'});
      await session.flush();
    }
    await speak();
    await until(async()=>(await game.read()).state.relay.phase==='input','waiting for scan');
    await speak();
    await speak();
    await speak();
    check(!calls[0].現在.relay.code && calls[2].現在.relay.code?.length===3,'reader receives code only after the scan');
    check(!calls[1].現在.relay.code && !calls[3].現在.relay.code && !calls[3].通信.読取機の表示,
      'operator learns the signal only from the spoken turn');
    await speak(true);
    check(audit.some(e=>e.kind==='superseded') && (await game.read()).state.relay.mistakes===0,
      'a delayed voice cannot send a stale action after the bridge opens');
    await speak();
    check(calls.at(-1).出口のセンサー.自分==='未到着' && !calls.at(-1).直前の発話.length,
      'exit sensors take priority over the previous phase in the planning view');
  } finally {await session?.stop();await shutdown(instance);}
}
await testAtlas();
await testCooperation();
await testRelay();
check(base.equals(await readFile(join(dir,'server.mjs'))),'ATLAS source unchanged');
console.log('ATLAS integration: '+checks+' checks passed');
