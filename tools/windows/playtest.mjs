// Build a portable, offline feedback sheet from the same Markdown that ships with the game.
import {readFileSync,writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
const file=p=>new URL('../../'+p,import.meta.url);
const doc=readFileSync(file('docs/playtest-checklist.md'),'utf8').trim().replaceAll('\r','');
const [intro,...parts]=doc.split('\n## ');
const version=intro.match(/v(\d+\.\d+\.\d+)/)[1];
const note=parts.pop().trim().split('\n').at(-1);
const artwork=readFileSync(file('art/foundry.png')).toString('base64');
let id=0;
const rows=parts.map((part,index)=>{
  const [heading,...lines]=part.trim().split('\n');
  const [title,extra]=heading.split('｜');
  const content=lines.filter(line=>line.startsWith('- [ ] ')).map(line=>{
    const [name,steps,goal]=line.slice(6).split('｜');
    if (!goal) throw Error('Malformed checklist entry '+line);
    const key=String(++id).padStart(2,'0');
    return `<article data-id="${key}"><div class="line"><span class="num">${key}</span>
      <h3>${name}</h3><select aria-label="${key} ${name}の判定">
      <option>未確認</option><option>OK</option><option>気になる</option><option>対象外</option></select></div>
      <p>${steps}</p><p class="goal"><b>目安</b> ${goal}</p>
      <label><span>メモ</span><textarea aria-label="${key} ${name}のメモ" rows="1" maxlength="1500" placeholder="気づいたことをひと言"></textarea></label></article>`;
  }).join('');
  return `<section><h2>${title}<small>${extra}</small></h2>${content}</section>`;
}).join('');
if (id!==36) throw Error('Update expected item count '+id);
const sheet=`<!doctype html><html lang="ja"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'; script-src 'unsafe-inline'">
<title>ラビドラ　プレイテスト</title>
<style>
*{box-sizing:border-box}body{margin:0;color:#ebf6ff;background:#07121e;font:16px/1.75 "Yu Gothic UI",Meiryo,sans-serif;color-scheme:dark}
header{background:linear-gradient(90deg,#061326ef 4%,#061326aa 53%,#0613263a),url(data:image/png;base64,${artwork}) left 22% / 200% auto no-repeat;border-bottom:2px solid #e6a351}
main,header div,nav div,footer{width:min(930px,91vw);margin:auto}
header div{padding:39px 0 30px}strong,.num{letter-spacing:.13em;font:700 14px ui-monospace,monospace;color:#5bf9f0}
h1{font-size:clamp(26px,5vw,42px);margin:0;letter-spacing:.04em}header p{max-width:660px;margin:6px 0 0;font-weight:600;text-shadow:0 2px 2px #061120}
nav{position:sticky;top:0;background:#0d2133fa;box-shadow:0 4px 18px #03091384;z-index:1;border-bottom:1px solid #25556d}
nav div,.line,article label{display:flex;align-items:center;gap:14px}nav div{padding:13px 0;flex-wrap:wrap}
button,select,textarea{font:inherit;border:1px solid #42718d;background:#081829;color:#f4fcff;border-radius:6px;padding:7px 13px}
button,select{cursor:pointer;font-weight:700}select{margin-left:auto}button:hover,select:hover{border-color:#62e2df}
button:focus-visible,textarea:focus-visible,select:focus-visible{outline:3px solid #ffc651;outline-offset:2px}
#export{color:#071421;background:#6bf2ec;border:1px solid #6bf2ec;margin-left:auto}
progress{accent-color:#64ece5;flex:1;max-width:240px;height:10px}
#count{font-weight:bold}#save{display:block;color:#aac3ce;font-size:14px;margin:17px 0}
h2{margin:36px 0 14px;color:#ffcd65;font-size:24px}
small{color:#bbd3dc;font-size:14px;margin-left:1.2em;font-weight:500}
article{padding:23px 28px 24px;background:#102537;border:1px solid #22445b;border-left:4px solid #39778c;margin:10px 0;border-radius:8px}
h3{font-size:20px;margin:0;line-height:1.45}p{margin:10px 0 0;overflow-wrap:anywhere}
.goal{color:#bad2dd}b{margin-right:6px;color:#64ece5}article label{margin-top:16px;font-size:14px;color:#aac3ce}
textarea{flex:1;min-width:0;resize:vertical;field-sizing:content;min-height:44px}
article[data-state="1"]{border-left-color:#6bf2ec}article[data-state="1"] select{color:#6bf2ec}
article[data-state="2"]{border-left-color:#ff9fbe}article[data-state="2"] select{color:#ff9fbe}
article[data-state="3"]{border-left-color:#73859a}
footer{padding:23px 0 60px;color:#bad2dd}footer button{margin-top:16px}footer p{font-size:14px}
@media(max-width:680px){header{background-size:auto,auto 240%}nav div{gap:8px;font-size:13px}button,select{padding:6px 8px}progress{display:none}
article{padding:16px 14px}h3{font-size:17px}h2{font-size:21px}small{display:block;margin-left:0}body{font-size:15px}
.line{gap:8px}.line select{width:96px;font-size:13px}article label span{display:none}}
@media print{body,header,article,select,textarea,nav{background:white!important;color:#111!important}nav,button,#save{display:none}header div{padding:10px 0}article{break-inside:avoid;padding:14px}.goal,b,small,h2,.num,strong,footer,article label,select{color:#222!important}header p{text-shadow:none}}
</style>
<header><div><strong>PROJECT PANDORA　 /　 V${version}</strong><h1>ラビドラ　プレイテスト</h1><p>物語マップから気になる面を選び、二人でうまくいった場面と迷った場所をメモしてください。マイクや有料サービスの確認は任意です。</p></div></header>
<nav><div><span id="count" aria-live="polite"></span><progress value="0" max="${id}"></progress><button id="filter">全項目 ▾</button><button id="export">結果を保存</button></div></nav>
<main><span id="save" role="status">この端末のブラウザーにだけ自動保存します。APIキーや個人情報は書かないでください。</span>${rows}</main>
<footer>${note}<p>「結果を保存」でテキストファイルを書き出せます。外部への送信は行いません。</p><button id="reset">記入内容を消去</button></footer>
<script>
'use strict';
const items=Array.from(document.querySelectorAll('article')), key='pandora-playtest-v${version}';
const q=s=>document.querySelector(s), select=a=>a.querySelector('select'), notes=a=>a.querySelector('textarea');
const rows=()=>items.map(a=>[select(a).selectedIndex,notes(a).value]);
let filter=0;
try{
 const entries=JSON.parse(localStorage.getItem(key)||'[]');
 items.forEach((a,i)=>{ const item=entries[i];if(item && [0,1,2,3].includes(item[0])){select(a).selectedIndex=item[0];notes(a).value=String(item[1]||'');} });
}catch{}
function update(){
 const done=items.filter(a=>select(a).selectedIndex).length;
 q('#count').textContent='記入済み　'+done+' / '+items.length;
 q('progress').value=done;
 items.forEach(a=>{const n=select(a).selectedIndex;a.dataset.state=n;a.hidden=filter===1?n!==0:filter===2?n!==2:false});
 document.querySelectorAll('section').forEach(s=>s.hidden=!s.querySelector('article:not([hidden])'));
 const empty=!items.some(a=>!a.hidden);
 q('#save').textContent=empty?'この条件に合う項目はありません。表示ボタンで切り替えられます。':'このブラウザー内に自動保存。APIキーや個人情報は書かないでください。';
 try{localStorage.setItem(key,JSON.stringify(rows()))}catch{q('#save').textContent='自動保存できません。閉じる前に「結果を保存」を押してください。'}
}
function exportText(){
 const lines=['ラビドラ v${version}　プレイテスト　'+new Date().toLocaleDateString('ja-JP'),''];
 items.forEach(a=>{lines.push(a.dataset.id+'  ['+select(a).value+'] '+a.querySelector('h3').textContent);
 if(notes(a).value.trim())lines.push('　'+notes(a).value.trim());});
 const link=document.createElement('a');
 link.href=URL.createObjectURL(new Blob(['\\ufeff'+lines.join('\\r\\n')],{type:'text/plain;charset=utf-8'}));
 link.download='ラビドラ-プレイテスト結果.txt'; link.click();setTimeout(()=>URL.revokeObjectURL(link.href),5000);
}
q('#export').onclick=exportText;
q('#filter').onclick=()=>{filter=(filter+1)%3;q('#filter').textContent=['全項目 ▾','未確認 ▾','気になる ▾'][filter];update();scrollTo(0,0)};
q('#reset').onclick=()=>{if(confirm('このブラウザーの判定とメモをすべて消去しますか？')){items.forEach(a=>{select(a).selectedIndex=0;notes(a).value=''});filter=0;q('#filter').textContent='全項目 ▾';update()}};
q('main').addEventListener('input',update);update();
</script></html>`;
writeFileSync(resolve(process.argv[2]||'build/Windows/テストチェックリスト.html'),sheet);
