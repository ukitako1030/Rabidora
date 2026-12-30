// Usage: node tools/atlas/launch.mjs --check | --start [--journey=3 | --stage=12] [--atlas=...]
import { resolve } from 'node:path';
import { existsSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { findAtlas, bindGame, loadAtlas, adapt } from './session/addon.mjs';
import { startGame } from './session/game.mjs';

const args=process.argv.slice(2);
const value=name=>args.find(s=>s.startsWith('--'+name+'='))?.slice(name.length+3);
async function main() {
  const dir=findAtlas(value('atlas'));
  const {source,client}=adapt(dir);
  for(const code of [source,client]) {
    const checked=spawnSync(process.execPath,['--input-type=module','--check'],{input:code,encoding:'utf8',windowsHide:true});
    if(checked.status!==0) throw Error('ATLASの版と追加機能に互換性がありません。');
  }
  const atlas=await loadAtlas(dir);
  if(args.includes('--check') || !args.includes('--start')) {
    console.log('ATLAS連携の互換性検査に合格しました。ゲーム・本番運転席・モデルは起動していません。');
    return;
  }
  const exe=resolve(import.meta.dirname,'../../Rabidora.exe');
  const build=existsSync(exe) ? exe : resolve(import.meta.dirname,'../../build/Windows/Rabidora.exe');
  if(!existsSync(build)) throw Error('Windows版のRabidora.exeが見つかりません。');
  const journey=value('journey')!==undefined;
  if (journey && value('stage')!==undefined) throw Error('物語と練習のどちらかを指定してください。');
  const stage=Number(journey?value('journey'):value('stage')||1);
  const instance=await startGame(build,stage,[],journey,null,args.includes('--unassisted'));
  const {game,child}=instance;
  bindGame(game);
  const heartbeat=setInterval(()=>game.send('ping').catch(()=>clearInterval(heartbeat)),9000);
  heartbeat.unref();
  child.on('exit',()=>{
    clearInterval(heartbeat);
    game.close();
    console.log('ラビドラが終了しました。ATLASの収録を停止したらこのウィンドウを閉じてください。');
  });
  try {
    console.log('ATLASの運転席から「ふたりで実況を始める」を選択すると、設定したモデルと音声を利用します。');
    await atlas.main(['--open']);
  } catch(e) { game.close(); throw e; }
}
main().catch(err=>{
  const local={unassisted_unavailable:'このゲーム本体は攻略補助なしに対応していません。最新版で再ビルドしてください。',game_launch_failed:'ゲームの起動に失敗しました。',game_launch_timeout:'ゲームの接続がタイムアウトしました。',invalid_stage:'ステージは1～26から指定してください。',invalid_journey:'物語は1～12、EXは13～17から指定してください。'};
  console.error(local[err.code] || (err.code?'起動できませんでした。ATLASのバージョンと設定を確認してください。':err.message));
  process.exitCode=1;
});
