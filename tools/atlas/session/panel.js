// Loaded only into the local ATLAS web client launched with the Rabidora add-on.
{
  let sequence=0;
  const avatars=['luna','athena'];
  const last=[false,false];
  function cue(i,form) {
    const target=$('f_'+avatars[i])?.contentWindow;
    if (!target) return;
    target.postMessage({keshin2d:'cue',c:form?'chibi:on':'chibi:off'},location.origin);
  }
  function applySession(session) {
    for (let i=0;i<2;i++) {
      const active=!!session?.forms?.[i];
      if (last[i]!==active) {
        last[i]=active;
        cue(i,active);
      }
    }
    if (session?.status==='error' && !CLEAN) showAlert(session.reason || 'ラビドラとの接続が切れました');
  }
  on('rabidora',v=>{ ++sequence; applySession(v.session); });
  for (let i=0;i<2;i++) {
    $('f_'+avatars[i])?.addEventListener('load',()=>{ if(last[i]) cue(i,true); });
  }
  // A twin can be loading or in the middle of changing form when the cue arrives.
  const retry=[0,0];
  window.addEventListener('message',e=>{
    if(e.origin!==location.origin || e.data?.keshin2d!=='cued') return;
    const i=avatars.findIndex(id=>$('f_'+id)?.contentWindow===e.source);
    if(i<0 || e.data.c!==(last[i]?'chibi:on':'chibi:off')) return;
    if(e.data.ok) { retry[i]=0; return; }
    if(++retry[i]<=5) setTimeout(()=>cue(i,last[i]),450);
    else { retry[i]=0; if(!CLEAN) showAlert('モデルの変身に失敗しました。対応モデルと読み込み状況を確認してください。'); }
  });
  const seen=sequence;
  getJSON('/api/rabidora').then(v=>{if(v && sequence===seen) applySession(v.session);});
  if(!CLEAN) {
    const panel=document.createElement('section');
    panel.className='spSec';
    panel.innerHTML='<div class="spRow"><b>ラビドラ　／　Labyrinth of Pandora</b> <button type="button" class="btn go">ふたりで実況を始める</button></div><p class="hint"></p>';
    $('spMcSec').before(panel);
    const button=panel.querySelector('button'), hint=panel.querySelector('p');
    hint.textContent='ゲームはスタンバイ中です。ATLASの長期記憶・声・モデルを使います。開始すると設定に応じて費用がかかります。';
    button.onclick=async()=>{
      if(startBusy) return;
      button.disabled=true;
      try {
        const r=await startWith({game:'rabidora'},toGameScene);
        if(r && !r.ok) { hint.textContent=r.error; hint.classList.add('bad'); }
      } finally { button.disabled=false; }
    };
  }
}
