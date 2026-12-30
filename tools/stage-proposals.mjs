// Draft numeric parameters only. The headless Godot laboratory validates them.
import { readFile,writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
const model = process.argv.slice(2).find(arg=>!arg.startsWith('--')) || 'qwen3.5:4b-q4_K_M';
const base = 'http://127.0.0.1:11434/api/';
async function request(operation, options = {}) {
  const res = await fetch(base+operation, {redirect:'error',signal:AbortSignal.timeout(90000),...options});
  if (!res.ok) throw Error('Ollama HTTP '+res.status);
  return res.json();
}
const list = await request('tags');
const local = list.models.find(m=>m.name===model || m.model===model);
if (!local || local.remote_host || local.remote_model || /(^|[:-])cloud($|[:-])/i.test(model)) {
  throw Error('Specify an already installed local model');
}
const refine=process.argv.includes('--refine');
const bounds = {west_x:[300,530],east_x:[680,880],west_y:[550,640],east_y:[550,640],width:[155,245]};
let feedback='';
if (refine) {
  const report=JSON.parse(await readFile(resolve(import.meta.dirname,'../build/stage-lab.json'),'utf8'));
  const misses=report.rejected.slice(0,12).map(({layout,normal,reversed})=>({layout,normal:normal.plates,reversed:reversed.plates}));
  // Takeoff 589px/s and gravity 1640px/s² allow about 106px of elevation.
  const low=Math.ceil(678-589**2/(2*1640)+12);
  bounds.west_y[0]=bounds.east_y[0]=low;
  feedback=' Prior simulated failures: '+JSON.stringify(misses)+'. -1 means a player could not land on the pad. Use heights reachable from the ground within 93px, and vary the west platform x position.';
}
const properties=Object.fromEntries(Object.entries(bounds).map(([name,[minimum,maximum]])=>[name,{type:'integer',minimum,maximum}]));
const items={type:'object',properties,required:Object.keys(bounds),additionalProperties:false};
const prompt=`Design six distinct layouts for a side-view co-op platform game where each runner must press a different pad simultaneously. Floor y=678. Units are pixels, up is smaller y, x increases toward the exit. west_x/east_x are two platform centers. west_y/east_y are platform heights. Both platforms have the same width. Bounds: ${JSON.stringify(bounds)}. The difference east_x - west_x must be at least width + 55. After activation a bridge deploys from the right platform. Players can run and jump to reach the pads. Give each layout a different spatial challenge: low and wide, high and narrow, rising, falling, far apart, close together. Use the full range of the parameters. Return a JSON array of integer parameters only.`+feedback;
const result=await request('chat',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({
  model,stream:false,think:false,messages:[{role:'user',content:prompt}],
  format:{type:'array',minItems:6,maxItems:6,items},options:{num_ctx:4096,num_predict:900,temperature:0.55,seed:713}
})});
const rows=JSON.parse(result.message.content);
if (!Array.isArray(rows)||rows.length!==6) throw Error('Expected six layouts');
for (const row of rows) {
  if (Object.keys(row).length!==5 || !Object.keys(bounds).every(k=>Number.isSafeInteger(row[k]))) throw Error('Malformed layout');
}
await writeFile(resolve(import.meta.dirname,'../build/stage-proposals.json'),JSON.stringify(rows,null,2)+'\n');
console.log(model, 'produced', rows.length, 'layouts for tests/stage_lab.gd -- --verify --proposals');
