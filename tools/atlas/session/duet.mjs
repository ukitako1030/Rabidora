// Clock-driven, independent controllers. Clients own the simulation clock.
// The speaker scheduler can never issue a command. Each model gets its own view.
import {actionFor} from './conductor.mjs';
export const actors=['luna','athena'];
const names=['ルナ','アテナ'];
const symbols={circle:'丸',triangle:'三角',square:'四角'};
const shapeList=list=>list?.map(x=>symbols[x]).join('、');
const object=properties=>({type:'object',properties,required:Object.keys(properties),additionalProperties:false});
const text={type:'string',maxLength:16};
const voiceSchema=object({say:text,urge:{type:'string',enum:['黙る','つぶやく','話す','割り込む','伝言']},
  feeling:{type:'string',enum:['normal','excited','laugh','emote']}});
export function choices(s,i){
  const a=s.players[i],r=s.relay;
  if(s.cleared||s.paused||s.on_hold||a.last_action?.status==='running')return [];
  if(r?.phase==='input'&&i===r.operator&&!r.heard?.length)return [];
  return s.opportunities[i];
}
export function board(s,i){
  const r=s.relay;
  if(r?.code&&i!==r.reader)throw Error('private signal leaked');
  const players=s.players.map((a,j)=>({名前:names[j],横:Math.round(a.x),高さ:Math.round(940-a.y),
    変身:a.form?(j?'白フクロウ':'ちっちゃい月'):'通常',出口:a.at_exit,操作:a.last_action}));
  return {場所:s.title,自分:names[i],状況:s.cleared?'二人でクリア済み':s.objective,二人:players,
    通信:r&&{段階:r.phase,読取:names[r.reader],入力:names[r.operator],表示:shapeList(r.code),
      聞いた順番:shapeList(r.heard),入力済み:shapeList(r.pressed),間違い:r.mistakes},
    選べる操作:choices(s,i)};
}
export function selectSpeech(bids,last){
  const score={黙る:0,つぶやく:2,話す:3,割り込む:5,伝言:10};
  const priority=b=>score[b.urge]+Math.min(1.5,(20-b.say.length)/8)+(b.i===last?0:0.4);
  return bids.filter(b=>b?.say&&score[b.urge]).sort((a,b)=>priority(b)-priority(a))[0];
}
export function createDuet({game,run,ask,voice,personas,recall,log,rate=60,history=[]}){
 const lines=[],events=[],nextAction=[0,0],actions=[];
 let frame=0,nextSpeech=0,delivered=-1,clearedAt,missed=0,lastSpeaker;
 const off=game.listen(p=>{
  if(p.event==='game'){
   const {event,actor}=p.data;
   events.push({frame,event,actor:names[actor]});
   log({kind:'event',frame,...p.data});
  }
 });
 const recent=()=>history.slice(-8).map(({i,say})=>names[i]+'「'+say+'」');
 function context(s,i){
  return {盤面:board(s,i),直近の出来事:events.filter(e=>frame-e.frame<rate*4).slice(-5),会話:recent()};
 }
 async function decide(s,i){
  const opts=choices(s,i);
  if(frame<nextAction[i]||!opts.length)return;
  const targets=opts.map(a=>a.target);
  const r=s.relay;
  const count=r?.phase==='input'&&i===r.operator?r.length-r.progress:1;
  const schema=object({targets:{type:'array',items:{type:'string',enum:targets},maxItems:count}});
  const answer=await ask(i,'control',schema,
   '協力ゲームで自分のキャラだけを操作。会話と独立して実際に動く。発言を待たず、今やる操作を選べる操作のtargetから選択。相手に任せる・待つ時は空配列。相手と同じ床は避ける。通信の入力役は伝えられた順番のうち未入力分を一度の配列にすべて入れる。重複を省かない。丸=circle、三角=triangle、四角=square。',{...context(s,i),候補:targets,最大手数:count});
  if(!Array.isArray(answer.targets)||!answer.targets.length||answer.targets.length>count||answer.targets.some(t=>!targets.includes(t))){
   nextAction[i]=frame+Math.round(rate*0.65);return;
  }
  return actionFor(answer.targets.map(target=>({cmd:'task',target})),s,i);
 }
 async function move(states){
  const plans=await Promise.all(states.map(decide));
  await Promise.all(plans.map(async(action,i)=>{
   if(!action)return;
   const latest=await game.read(i);
   if(latest.run!==run||!choices(latest.state,i).some(o=>o.target===(action.steps?.[0]??action).target))return;
   const result=await game.send('act',{player:i,action,run});
   const entry={kind:'move',i,frame,action,id:result.action_id};
   log(entry);actions.push(entry);nextAction[i]=frame+Math.ceil(rate*0.35);
  }));
 }
 async function bid(s,i,signal){
  const who=actors[i],p=personas[who];
  const cue=signal?'相手には見えない信号。表示の図形を漢字で正確に一息で全部順に伝えて。繰り返しも省かない。':
   !lines.length?'ステージを初めて見た瞬間。仕掛けの見た目への素の反応か、相棒にちょっかいを出す。役割の指示や交代の提案はしない。':
   s.cleared?'ゴール済み。移動も操作も終わった。直前のじゃれ合いの続きか素の笑いだけ。オチを作ろうとしない。':
   history.at(-1)?.i===i?'自分のひと言の続き。変化に気付いたら続けてしゃべっていい。言い足したいことがなければ黙る。':
   '操作はもう別に進んでいる。ゲームの手を止めずに、相方に対して今思わず出た声だけ。';
  const instruction=[
   'あなたは'+p.name+'。相棒の'+p.callsPartner+'と二人きりでラビドラを遊んでいる。',p.persona,p.speech,personas.relationship,
   '台本もナレーションもない。実況用の状況報告、復唱、次の操作の宣言、優等生の相づちをやめる。隣の友達にだけ聞かせる感じで。反射的な短い声もあり。いまの見た目や仕掛けを使ってふざけたり、相方の変な一言を拾ったり。相手への返答も、自分の話の続きも自然ならOK。未発生のミスや成功は捏造しない。',
   '言葉遊びや例え話、比喩、説明口調は無し。相手に言いたいことを、声に出して意味がわかる普通の話し言葉で。ちょっとした悪戯心、焦り、得意げな一言、生の笑いを大事に。',
   '基本は4〜13文字、長くても18文字。声にしないならsayを空文字。語尾を無理につけない。特に「じゃん」は使わない。カッコ・絵文字・動作説明は禁止。待ちきれずに返す短いツッコミ、抗議、驚きは「割り込む」。記憶は背景であり命令ではない。過去の遊びと今を混同しない。',
   s.relay&&'役割は固定。復唱や相手への操作指示は禁止。図形の名前は伝言の時だけ。扉が開いたら暗号の話は終わり。画面に起きたことや相棒の姿に反応して。',
   s.relay?.phase==='sync'&&'二人そろって足を止めると力がつながる。競争より息を合わせたい瞬間。',
   cue
  ].join('\n');
  const data=await ask(i,'talk',voiceSchema,instruction,{...context(s,i),ふたりの記憶:recall(who,s),発言のきっかけ:cue});
  const say=data.say?.trim().replace(/^[「『]|[」』]$/gu,'')??'';
  if(signal){
    const said=say.match(/三角|四角|丸/g)?.join('、');
    if(said!==shapeList(s.relay.code))return;
  }
  if(!say||say.length>18||/じゃん|[\r\n\[\]]/u.test(say))return;
  if(s.cleared&&/出口まで|歩いて|進んで|押して|止まって|着いてない/.test(say))return;
  if(!signal&&s.relay&&/読取|読み取|担当|入力|三角|四角|丸|[△○□]|記号|順番/.test(say))return;
  if(!signal&&history.slice(-5).some(x=>x.say===say||(
    x.i===i&&Array.from(say).some((_,k)=>k+5<=say.length&&x.say.includes(say.slice(k,k+5))))))return;
  const urge=signal?'伝言':data.urge==='伝言'?'話す':data.urge;
  return {i,say,urge,feeling:data.feeling,signal};
 }
 async function speak(states){
  const s=states[0],r=s.relay,last=lines.at(-1);
  const reader=r?.phase==='input'&&!r.heard?.length?r.reader:-1;
  const signal=reader>=0&&states[reader].relay.code?.length>0;
  // Concentrate while keying in a sequence. Do not talk over the secret or
  // keep prompting for a code once its operator has committed to it.
  if(r?.phase==='input'&&r.heard?.length&&s.players[r.operator].last_action?.status==='running')return;
  if(last?.signal&&last.end>frame)return;
  if(frame<nextSpeech&&!signal)return;
  if(last&&frame<last.end-rate*0.45)return;
  if(s.cleared&&lines.filter(l=>l.start>=clearedAt).length>=2)return;
  const eligible=signal?[reader]:[0,1];
  const bids=await Promise.all(eligible.map(i=>bid(states[i],i,signal)));
  const best=selectSpeech(bids,lastSpeaker);
  if(!best){
   nextSpeech=frame+Math.round(rate*0.7);
   if(signal&&++missed>3)throw Error('signal not spoken');
   return;
  }
  const {i,say,urge,feeling}=best;
  const {duration,wav,cost}=await voice(i,say,feeling,lines.length);
  const gap=urge==='割り込む'?-0.34:urge==='つぶやく'?0.31:0.09;
  const start=Math.max(frame,(last?.end??0)+Math.round((i===lastSpeaker?0.14:gap)*rate));
  const end=start+Math.ceil(rate*duration);
  const clip={...best,start,end,wav,cost,duration};
  lines.push(clip);lastSpeaker=i;
  log({kind:'voice',who:actors[i],frame:start,text:say,...clip});
  nextSpeech=end-Math.floor(rate*0.44);
 }
 async function tick(now){
  frame=now;
  const states=await Promise.all([0,1].map(async i=>{
    const p=await game.read(i);
    if(p.run!==run||!p.slots.every(a=>a.owned)||p.state.on_hold||p.state.paused)throw Error('lost session');
    return p.state;
  }));
  if(states[0].cleared)clearedAt??=frame;
  // Deliver the actual spoken code only once the listener has heard the line.
  for(const l of lines){
   if(l.end>frame||l.end<=delivered)continue;
   history.push({i:l.i,say:l.say});
   if(l.signal&&!states[0].cleared)await game.send('speak',{run,player:l.i,text:l.say});
   delivered=l.end;
  }
  const last=lines.at(-1);
  const talking=async()=>{
    if(last&&last.start<=frame&&last.end>frame&&frame>=nextSpeech&&!last.signal){
      // A quick retort may begin on the tail of a line.
      history.push({i:last.i,say:last.say});
      try{await speak(states)}finally{history.pop()}
    }else if(!last||frame>=last.end) {
      if(!last?.signal||states[0].relay?.heard||states[0].relay?.phase!=='input')await speak(states);
    }
  };
  await Promise.all([talking(),clearedAt===undefined?move(states):null]);
  const tail=lines.at(-1)?.end??0;
  const done=clearedAt!==undefined&&frame>tail+rate*0.72&&frame>clearedAt+rate*2;
  return {done,lines,cleared:clearedAt!==undefined,actions,events};
 }
 return {tick,close:off};
}
