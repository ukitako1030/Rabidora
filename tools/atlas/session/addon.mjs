// Opt-in, process-local adapter. Refuse incompatible versions instead of editing the user's ATLAS checkout.
import { readFileSync,existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { registerHooks } from 'node:module';
import { createSession } from './conductor.mjs';

let game, active, clientSource, sessionOptions;
export function bindGame(connection, options) { game=connection; sessionOptions=options; }
export const addon={
  get panel(){ return clientSource; },
  snapshot:()=>({session:active?.state()??null}),
  async check(memory,keys,settings) {
    if (!game || game.closed) return 'ラビドラを同梱のランチャーから起動してください。';
    if (!keys?.openrouter) return 'ATLASのOpenRouter接続を設定してください。';
    if (settings?.tts?.engine==='gemini' && !keys.gemini) return 'ATLASのGemini音声を設定してください。';
    if (settings?.tts?.engine==='elevenlabs' && (!keys.elevenlabs || !['luna','athena'].every(w=>settings.tts.elevenlabs.voices?.[w])))
      return 'ATLASのElevenLabs接続とふたりの声を設定してください。';
    let memoryInfo;
    try { memoryInfo=memory?.inspect({limit:1}); } catch { return '長期記憶を確認できませんでした。'; }
    if (memoryInfo?.settings?.enabled!==true || memoryInfo?.status?.error)
      return 'ATLASの長期記憶を有効にして、エラーがないか確認してください。';
    const info=await game.read();
    if(!info.state?.broadcast || !info.state.on_hold || info.state.cleared || info.modal ||
      info.state.paused || info.slots?.length!==2 || !info.slots.every(s=>s.eligible && s.provider==='atlas' && !s.claimed))
      return 'ラビドラを実況開始待ちにしてください。前の回が終了処理中なら数秒待ってください。';
    return '';
  },
  create(input) {
    if (!game || game.closed || !input.opts.recall) throw Error('ゲームと長期記憶の接続を確認してください。');
    active=createSession({...input,game,opts:{...input.opts,...sessionOptions}});
    return active;
  },
};

export function findAtlas(path) {
  if(path) return resolve(path);
  const suffix='ProjectPandora/03_配信システム/duo-talk';
  const roots=[process.env.USERPROFILE && resolve(process.env.USERPROFILE,'Documents/GitHub'),
    resolve(import.meta.dirname,'../../../..'),resolve(import.meta.dirname,'../../../../../..')];
  const base=roots.filter(Boolean).find(folder=>existsSync(resolve(folder,suffix,'server.mjs')));
  if(!base) throw Error('ATLASのduo-talkが見つかりません。--atlas=フォルダー を指定してください。');
  return resolve(base,suffix);
}

function replaceOne(source,search,replacement) {
  const pos=source.indexOf(search);
  if(pos<0 || pos!==source.lastIndexOf(search)) throw Error('ATLASの版が異なります。未対応の箇所: '+search.slice(0,55));
  return source.slice(0,pos)+replacement+source.slice(pos+search.length);
}

export function adapt(dir) {
  const server=resolve(dir,'server.mjs');
  const read=p=>readFileSync(p,'utf8').replaceAll('\r\n','\n');
  let source=read(server);
  const panel=read(resolve(dir,'public/app.js'));
  const html=read(resolve(dir,'public/index.html'));
  for (const tag of ['id="spMcSec"','id="f_luna"','id="f_athena"','src="app.js"'])
    if (!html.includes(tag)) throw Error('対応するATLASの操作画面が見つかりません。');
  for (const tag of ['function startWith(','function toGameScene(','const CLEAN =','const $ =', "on('minecraft'",'startBusy'])
    if(!panel.includes(tag)) throw Error('ATLASの操作画面に互換性がありません。');
  clientSource=panel+'\n'+read(resolve(import.meta.dirname,'panel.js'));
  function change(search,replacement) { source=replaceOne(source,search,replacement); }
  change('async function main(args) {','export async function main(args) {');
  const api="if (path === '/api/events' && method === 'GET') {";
  change(api,`if (path === '/api/rabidora' && method === 'GET') return json(res, rabidora.snapshot());
      if (path === '/duo/app.js' && ['GET','HEAD'].includes(method)) {
        res.writeHead(200, {'Content-Type':'text/javascript; charset=utf-8'});
        res.end(method === 'HEAD' ? undefined : rabidora.panel);
        return;
      }
      `+api);
  const guard="if (data.game === 'minecraft' || data.game === 'factorio') {";
  change(guard,`if (data.game === 'rabidora') {
            if (isDemo() || Object.keys(data).some(k=>k!=='game'))
              throw problem(400,'ラビドラは通常セッションから開始してください。');
            if (['running','paused','stopping'].includes(director.state().status))
              throw problem(409,'現在の会話を終了してから開始してください。');
            const reason = await rabidora.check(memory,keys,await settingsStore.get());
            if (reason) throw problem(409,reason);
          } else `+guard);
  const worldKit="const kit = !rehearsal && (options.game === 'minecraft' ? minecraft : options.game === 'factorio' ? factorio :";
  change(worldKit,worldKit.replace("(options.game", "(options.game === 'rabidora' ? rabidora : options.game"));
  const worldTitle="const title = options.game === 'factorio' ? 'Factorio' :";
  change(worldTitle,worldTitle.replace('= ', "= options.game === 'rabidora' ? 'ラビドラ' : "));
  change("opts: { ...(factory ? { practice,", "opts: { ...(kind==='rabidora' ? {minutes:settings.limits.minutes,maxTurns:settings.limits.maxTurns} : {}), ...(factory ? { practice,");
  change('function emitWorld(kind = worldRun?.kind) {',
    "function emitWorld(kind = worldRun?.kind) {\n    if (kind==='rabidora') hub.emit(kind, {session:worldState(kind)});");
  change('got?.minecraft || got?.factorio','got?.minecraft || got?.factorio || got?.rabidora');
  change("if (worldRun?.kind === 'factorio') await endWorld(worldRun);",
    "if (['factorio','rabidora'].includes(worldRun?.kind)) await endWorld(worldRun);");
  return {server,source:'import {addon as rabidora} from '+JSON.stringify(import.meta.url)+';\n'+source,client:clientSource};
}

export async function loadAtlas(dir) {
  const {server,source}=adapt(dir);
  const url=pathToFileURL(server).href;
  const hook=registerHooks({
    load(id,context,next) {
      if (id===url) return {format:'module',source,shortCircuit:true};
      return next(id,context);
    }
  });
  try {
    const atlas=await import(url);
    if (typeof atlas.main!=='function') throw Error('このプロセスではATLASがすでに読み込まれています。');
    return atlas;
  } finally { hook.deregister(); }
}
