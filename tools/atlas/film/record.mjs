// Opt-in cloud recording. Inputs: ATLAS credentials/voices and a local Godot 4.7 project.
import {createDuet,actors} from '../session/duet.mjs';
import {startGame} from '../session/game.mjs';
import {findAtlas} from '../session/addon.mjs';
import {DatabaseSync} from 'node:sqlite';
import {once} from 'node:events';
import {setTimeout as sleep} from 'node:timers/promises';
import fs from 'node:fs';
import {join,resolve} from 'node:path';
import {pathToFileURL} from 'node:url';

const [permission,name,...ids]=process.argv.slice(2);
if(permission!=='--cloud'||!/^\w[\w-]*$/.test(name??'')||!ids.length||ids.some(n=>!/^\d+$/.test(n)||+n<1||+n>26))
 throw Error('node tools/atlas/film/record.mjs --cloud NEW_TAKE_NAME STAGE [STAGE...]');
const root=resolve(import.meta.dirname,'../../..'),atlas=findAtlas();
const local=module=>import(pathToFileURL(join(atlas,'src',module+'.mjs')));
const {loadSettings,readKeys,DATA_DIR}=await local('config');
const {createLlm}=await local('llm');
const {createElevenLabs,emoteVoice}=await local('elevenlabs');
const {rankMemories}=await local('memory-search');
const personas=JSON.parse(fs.readFileSync(join(atlas,'content/personas.json')));
const keys=await readKeys(),v=(await loadSettings()).tts.elevenlabs;
if(!keys.openrouter||!keys.elevenlabs||!actors.every(w=>v.voices[w]))throw Error('ATLAS credentials or voices unavailable');
const db=new DatabaseSync(join(DATA_DIR,'memory.sqlite'),{readOnly:true});
const memories=db.prepare("SELECT * FROM memories WHERE archived=0 AND category='relationship' AND game='talk'").all()
 .map(m=>({...m,tags:JSON.parse(m.tags)}));
db.close();
const models=['openai/gpt-6-luna','anthropic/claude-haiku-5.5'];
const voiceApi=createElevenLabs({getKey:()=>keys.elevenlabs});
const llm=createLlm({getKey:()=>keys.openrouter,fetch:async(url,init)=>{
 const res=await fetch(url,{...init,redirect:'error'});
 if(res.ok){
  const {model,id,usage}=await res.clone().json();
  if(model!==JSON.parse(init.body).model)throw Error('model mismatch');
  usd+=usage.cost;
  log({kind:'provider',model,id,usd:usage.cost});
 }else console.warn('OpenRouter HTTP',res.status);
 return res;
}});
const out=join(root,'build',name),set=join(out,'set');
fs.mkdirSync(out);
fs.mkdirSync(join(set,'.godot'),{recursive:true});
fs.mkdirSync(join(set,'tools','atlas'),{recursive:true});
fs.writeFileSync(join(out,'.gdignore'),'');
for(const piece of ['scripts','scenes','audio','art','docs/concepts/stage-08','.godot/imported','.godot/uid_cache.bin','.godot/global_script_class_cache.cfg','tools/atlas/film'])
 fs.cpSync(join(root,piece),join(set,piece),{recursive:true});
fs.writeFileSync(join(set,'project.godot'),fs.readFileSync(join(root,'project.godot'),'utf8')
 .replace('override=1280','override=1920').replace('override=720','override=1080').replace('quality=0.96','quality=0.92'));
const rate=60;
let usd=0,chars=0,credits=0,requests=0,dir;
function log(e){
 fs.appendFileSync(join(dir,'events.jsonl'),JSON.stringify(e)+'\n');
 if(['voice','move','event','end'].includes(e.kind))console.log(e.frame,e.who??e.i??'',e.say??e.event??e.action??e.kind);
}
async function ask(i,type,schema,system,context){
 if(++requests>125||!(usd<0.22))throw Error('OpenRouter recording limit');
 const resp=await llm.chat({model:models[i],temperature:type==='control'?0.2:0.97,effort:'low',
  schema,schemaName:'duet_'+type,timeoutMs:40000,maxTokens:1000,
  messages:[{role:'system',content:system},{role:'user',content:JSON.stringify(context)}]});
 if(!resp.json)throw Error('missing decision');
 return resp.json;
}
async function voice(i,say,feeling,n){
 const text=say.replaceAll('読取機','よみとりき').replaceAll('四角','しかく').replaceAll('台車','だいしゃ');
 if((chars+=text.length)>900)throw Error('ElevenLabs recording limit');
 const {bytes,cost}=await voiceApi.speak({voiceId:v.voices[actors[i]],model:v.model,
  ...emoteVoice({model:v.model,settings:v,text,style:feeling==='laugh'&&/はは|ふふ/.test(text)?'emote':feeling})},AbortSignal.timeout(35000));
 const wav='line'+n+'.wav';
 fs.writeFileSync(join(dir,wav),bytes);
 const duration=(bytes.length-44)/48000;
 if(duration<0.18||duration>12)throw Error('invalid speech');
 credits+=cost??0;
 return {duration,wav,cost};
}
async function film(stage){
 dir=join(out,'stage'+stage);fs.mkdirSync(dir);
 const exe=process.env.GODOT_EXE??'C:/Godot_v4.7-stable_win64.exe/Godot_v4.7-stable_win64.exe';
 const {game,child}=await startGame(exe,stage,['--path',set,'--position','-8000,-8000','--disable-vsync','--fixed-fps',String(rate),
  '--write-movie',join(dir,'take.avi'),'--log-file',join(dir,'godot.log'),'--script','res://tools/atlas/film/camera.gd'],false,dir);
 const heartbeat=setInterval(()=>game.read().catch(()=>{}),10000);
 let session,frame=0;
 async function step(frames,clips=[]){
  const lines=clips.filter(l=>l.end>frame&&l.start<frame+frames).map(({i,say,start,end})=>({who:i,text:say,start,end}));
  fs.writeFileSync(join(dir,'tmp'),JSON.stringify({frames,lines}));
  fs.renameSync(join(dir,'tmp'),join(dir,'run'));
  frame+=frames;
  const until=Date.now()+60000;
  while(frames){
   await sleep(15);
   if(fs.existsSync(join(dir,'ready'))&&fs.readFileSync(join(dir,'ready'),'utf8')===String(frame))break;
   if(child.exitCode!==null||Date.now()>until)throw Error('render timeout');
  }
 }
 try{
  const run=await game.take();
  const recall=(who,s)=>rankMemories(memories,{who,game:'rabidora',growth:100,limit:2,query:[s.title,s.objective,...memories.map(m=>m.summary)]}).map(m=>m.summary);
  log({kind:'start',stage,models,rate,engine:v.model,memories:actors.map(w=>recall(w,{}).length)});
  session=createDuet({game,run,ask,voice,personas,recall,log,rate});
  await step(22);
  while(frame<rate*54){
   const result=await session.tick(frame);
   if(result.done)break;
   await step(18,result.lines);
  }
  const {state}=await game.read();
  log({kind:'end',frame,cleared:state.cleared,mistakes:state.relay?.mistakes,usd,credits,chars,requests});
  if(!state.cleared)throw Error('stage unfinished');
 }finally{
  clearInterval(heartbeat);
  session?.close();
  if(child.exitCode===null){
   await step(0);
   await Promise.race([once(child,'exit'),sleep(8000,0,{ref:false})]);
   if(child.exitCode===null)child.kill();
  }
  game.close();
 }
}
for(const stage of ids)await film(Number(stage));
