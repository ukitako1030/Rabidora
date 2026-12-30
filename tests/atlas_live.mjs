// A first-look playthrough using the normal ATLAS director and an installed local Ollama model.
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { closeSync, openSync, writeSync } from 'node:fs';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { Readable } from 'node:stream';
import { setTimeout as delay } from 'node:timers/promises';
import { pathToFileURL } from 'node:url';
import { addon, bindGame, findAtlas, loadAtlas } from '../tools/atlas/session/addon.mjs';
import { startGame } from '../tools/atlas/session/game.mjs';

const flags = new Map(process.argv.slice(2).map(arg=>{
  const pair=/^--(stage|turns|minutes|model|athena-model|log)=(.+)$/.exec(arg);
  if (!pair) throw Error('Unknown option: '+arg);
  return [pair[1],pair[2]];
}));
const stage=Number(flags.get('stage')??1);
const maxTurns=Number(flags.get('turns')??18);
const minutes=Number(flags.get('minutes')??6);
const lunaModel=flags.get('model')??'qwen3.5:4b-q4_K_M';
const athenaModel=flags.get('athena-model')??lunaModel;
const models=[...new Set([lunaModel,athenaModel])];
// ATLAS requires provider/model in memory settings. This alias resolves only to Ollama.
const memoryModel='ollama/'+lunaModel;
const endpoint='http://127.0.0.1:11434';
const root=resolve(import.meta.dirname,'..');
const exe=process.env.RABIDORA_TEST_EXE || 'C:/Godot_v4.7-stable_win64.exe/Godot_v4.7-stable_win64_console.exe';
const args=process.env.RABIDORA_TEST_EXE ? ['--headless'] : ['--headless','--path',root];
assert(Number.isInteger(stage) && stage>=1 && stage<=26,'Use stage 1–26');
assert(Number.isInteger(maxTurns) && maxTurns>=6 && maxTurns<=40,'Use 6–40 turns');
assert(Number.isInteger(minutes) && minutes>=1 && minutes<=15,'Use 1–15 minutes');

const atlasDir=findAtlas(process.env.RABIDORA_TEST_ATLAS);
const atlas=await loadAtlas(atlasDir);
const {encodeWav}=await import(pathToFileURL(join(atlasDir,'src/wav.mjs')));
const silence=encodeWav(new Float32Array(24000),24000);
const installed=await fetch(endpoint+'/api/tags',{signal:AbortSignal.timeout(5000),redirect:'error'}).then(r=>{
  if (!r.ok) throw Error('Ollama model list HTTP '+r.status);
  return r.json();
});
for(const model of models) assert(installed.models.some(row=>row.name===model),'Model must already be installed: '+model);
const trace=resolve(flags.get('log')??join(tmpdir(),`rabidora-atlas-${stage}-${Date.now()}.jsonl`));
const fd=openSync(trace,'wx');
const record=(kind,data={})=>writeSync(fd,JSON.stringify({kind,at:new Date().toISOString(),...data})+'\n');
console.log('入力と結果の記録 '+trace);

let calls=0, attempts=0, retries=0, cleared=false;
const speakers=new Set();
const turns=[];
const relayViews={reader:0,operator:0,readerWithCode:0};
const llm={
  listModels:async()=>({models:[...models,memoryModel].map(id=>({id,promptUSD:0,completionUSD:0}))}),
  async chat(req) {
    assert(['rabidora_turn','atlas_memory'].includes(req.schemaName),'Unexpected ATLAS schema');
    const model=req.model===memoryModel ? lunaModel : req.model;
    assert(models.includes(model),'Unexpected model: '+req.model);
    const call=++calls;
    const playing=req.schemaName==='rabidora_turn';
    if (playing) ++attempts;
    const input={model,think:false,stream:false,format:req.schema,messages:req.messages,
      options:{temperature:req.temperature??0.2,num_ctx:4096,num_predict:playing ? Math.min(req.maxTokens??450,450) : req.maxTokens??1400},keep_alive:'1m'};
    record('model_request',{call,topic:req.schemaName,input});
    const start=Date.now();
    try {
      if (playing) {
        const context=req.messages[1].content;
        const startOfBoard=context.search(/\{"自分":"(?:luna|athena)","自分の番号":/u);
        assert(startOfBoard>=0,'Missing player context');
        const board=JSON.parse(context.slice(startOfBoard));
        const relay=board.現在.relay;
        if (relay && [0,1].includes(relay.reader)) {
          const reader=board.自分の番号===relay.reader;
          ++relayViews[reader?'reader':'operator'];
          if (Object.hasOwn(relay,'code')) {
            assert(reader,'The operator board contains the private code');
            ++relayViews.readerWithCode;
          }
        }
      }
      const timeout=AbortSignal.timeout(req.timeoutMs??45000);
      const signal=req.signal ? AbortSignal.any([req.signal,timeout]) : timeout;
      const resp=await fetch(endpoint+'/api/chat',{method:'POST',redirect:'error',signal,
        headers:{'content-type':'application/json'},body:JSON.stringify(input)});
      if (!resp.ok) throw Error('Ollama chat HTTP '+resp.status+' '+(await resp.text()).slice(0,220));
      const response=await resp.json();
      const usage={costUSD:0,promptTokens:response.prompt_eval_count??0,completionTokens:response.eval_count??0};
      record('model_response',{call,model:response.model,raw:response.message?.content,
        reason:response.done_reason,usage,ms:Date.now()-start});
      if (response.model!==model) throw Error('Ollama returned an unexpected model');
      const json=JSON.parse(response.message?.content);
      if (playing && !json.say?.trim()) throw Error('Empty speech');
      return {json,text:response.message.content,usage,ms:Date.now()-start};
    } catch(err) {
      if (playing && !req.signal?.aborted) ++retries;
      record('model_error',{call,message:err.message,cancelled:req.signal?.aborted??false});
      throw err;
    }
  },
};

async function api(app,url,data,method=data?'POST':'GET') {
  const text=data?JSON.stringify(data):'';
  const req=Readable.from([Buffer.from(text)]);
  const headers={'content-type':'application/json',host:'127.0.0.1:12873','content-length':String(Buffer.byteLength(text))};
  Object.assign(req,{url:'/api/'+url,method,socket:{localPort:12873},headers});
  let status,body;
  await app(req,{setHeader(){},writeHead(n){status=n;},end(text){body=JSON.parse(text??'null');}});
  assert.equal(status,200,JSON.stringify(body));
  return body;
}

const dataDir=await mkdtemp(join(tmpdir(),'rabidora-atlas-live-'));
let instance,app,off,status,reason='not_started';
async function play() {
  record('test_start',{stage,maxTurns,minutes,models:{luna:lunaModel,athena:athenaModel},endpoint,
    digests:installed.models.filter(m=>models.includes(m.name)).map(({name,digest})=>({name,digest})),silent:true,guide:false});
  instance=await startGame(exe,stage,args);
  const {game}=instance;
  off=game.listen(packet=>{
    if (['game','action','stage_changed'].includes(packet.event)) record('game_event',{packet});
    if (packet.event==='game' && packet.data.event==='clear') cleared=true;
  });
  bindGame(game,{allowGuide:false});
  app=await atlas.createDuoTalk({dataDir,keshinDir:dataDir,llm,
    keys:{openrouter:'local-test-stub',elevenlabs:'local-test-stub'},
    elevenlabs:{speak:async()=>({bytes:silence}),quota:async()=>null},
    geminiSpeak:async()=>{throw Error('Unexpected speech service');},
    hub:{emit(type,data){
      if (type==='turn') turns.push(data);
      if (type==='state') status=data.status;
      if (type==='error') record('atlas_error',{data});
    }},
  });
  await api(app,'settings',{cast:{luna:{model:lunaModel,temperature:0.25},athena:{model:athenaModel,temperature:0.25}},
    news:{enabled:false},limits:{minutes,maxTurns,spendUSD:1},
    tts:{engine:'elevenlabs',elevenlabs:{voices:{luna:'LocalLuna',athena:'LocalAthena'}}}},'PUT');
  await api(app,'memory',{action:'settings',settings:{enabled:true,model:memoryModel,fallback:false,budgetUSD:0.05,growth:60}});
  await api(app,'session/start',{game:'rabidora'});
  reason='timeout';
  const deadline=Date.now()+(minutes*60+15)*1000;
  while (Date.now()<deadline) {
    const observed=await game.read();
    assert(!Object.hasOwn(observed.state?.relay??{},'code'),'Public state contains the private code');
    if (observed.state?.cleared && observed.state.room===stage) cleared=true;
    if (observed.state?.room!==stage || !observed.state.broadcast) {
      reason=cleared?'cleared':'stage_ended';
      break;
    }
    const turn=turns.shift();
    if (turn) {
      await api(app,'played',{turnId:turn.id,event:'started'});
      speakers.add(turn.who);
      record('spoken',{who:turn.who,text:turn.text,id:turn.id});
      console.log(turn.who+' '+turn.text);
      await delay(1100);
      await api(app,'played',{turnId:turn.id,event:'ended'});
    } else if (status==='stopped' || status==='paused' || game.closed) {
      reason=cleared?'cleared':game.closed?'connection_closed':'atlas_'+status;
      break;
    } else await delay(100);
  }
  const {state}=await game.read();
  record('final_board',{state,session:addon.snapshot().session});
}

try { await play(); }
catch(err) {
  reason='error';
  record('test_error',{message:err.message,code:err.code});
  console.error(err.message);
} finally {
  if(app) {
    await api(app,'session/stop',{}).catch(err=>record('cleanup_error',{message:err.message}));
    await app.drain().catch(err=>record('cleanup_error',{message:err.message}));
  }
  off?.();
  if(instance) {
    instance.game.close();
    if(instance.child.exitCode===null) {
      const done=once(instance.child,'exit');
      instance.child.kill();
      await done;
    }
  }
  await rm(dataDir,{recursive:true,force:true});
  const summary={stage,cleared,reason,attempts,modelErrors:retries,speakers:[...speakers],relayViews};
  record('result',summary);
  closeSync(fd);
  console.log(JSON.stringify(summary));
  if (!cleared || speakers.size!==2 || reason==='error') process.exitCode=1;
}
