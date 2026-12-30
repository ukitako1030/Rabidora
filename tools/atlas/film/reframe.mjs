// Re-render non-random rooms from the actual decisions. Refuse divergent gameplay.
import {startGame} from '../session/game.mjs';
import {once} from 'node:events';
import fs from 'node:fs';
import {join,resolve} from 'node:path';
import {setTimeout as sleep} from 'node:timers/promises';
import assert from 'node:assert/strict';

const source=resolve(process.argv[2]),set=join(source,'..','set');
const events=fs.readFileSync(join(source,'events.jsonl'),'utf8').trim().split('\n').map(JSON.parse);
const {stage,rate}=events[0];
assert(stage<17&&events.at(-1).cleared,'requires a completed, non-random practice stage');
const dir=join(source,'reframed');
fs.mkdirSync(dir);
const scriptDir=join(set,'tools/atlas/film');
fs.copyFileSync(join(import.meta.dirname,'display.gd'),join(scriptDir,'display.gd'));
const exe=process.env.GODOT_EXE??'C:/Godot_v4.7-stable_win64.exe/Godot_v4.7-stable_win64.exe';
const {game,child}=await startGame(exe,stage,['--path',set,'--position','-8000,-8000','--disable-vsync','--fixed-fps',String(rate),
 '--write-movie',join(dir,'take.avi'),'--log-file',join(dir,'godot.log'),'--script','res://tools/atlas/film/camera.gd'],false,dir);
const actual=[],key=p=>[p.event,p.actor,p.time];
game.listen(p=>{if(p.event==='game')actual.push(key(p.data))});
try{
 const run=await game.take();
 const lines=events.filter(e=>e.kind==='voice').map(e=>({who:e.i,text:e.say,start:e.start,end:e.end}));
 let frame=0;
 while(frame<events.at(-1).frame){
  for(const {i,action} of events.filter(e=>e.kind==='move'&&e.frame===frame))
   await game.send('act',{run,action,player:i});
  const frames=frame===0?22:18;
  fs.writeFileSync(join(dir,'tmp'),JSON.stringify({frames,lines}));
  fs.renameSync(join(dir,'tmp'),join(dir,'run'));
  frame+=frames;
  const until=Date.now()+45000;
  while(!fs.existsSync(join(dir,'ready'))||fs.readFileSync(join(dir,'ready'),'utf8')!==String(frame)){
   await sleep(25);
   if(child.exitCode!==null||Date.now()>until)throw Error('render timeout');
  }
  await game.read();
 }
 fs.writeFileSync(join(dir,'run'),'{"frames":0}');
 await once(child,'exit');
 assert.deepEqual(actual,events.filter(e=>e.kind==='event').map(key));
 console.log('Verified',actual);
 fs.writeFileSync(join(dir,'matched.json'),JSON.stringify(actual));
}finally{
 game.close();
 if(child.exitCode===null)child.kill();
}
