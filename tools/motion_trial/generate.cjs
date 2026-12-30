// Run from repository root. A single renderer produces the browser and model frames.
const fs=require('node:fs'),z=require('node:zlib'),crypto=require('node:crypto');
const dir='build/motion-blind/';
fs.mkdirSync(dir,{recursive:true});
function renderer(q){
 const W=576,H=324,mask=new Uint8Array(W*H),buf=new Uint8Array(W*H);
 function inside(x,y){
   if(q.shape===0) return x*x+y*y<1;
   if(q.shape===1) return y<.84 && y>Math.abs(x)*1.82-1.11;
   if(q.shape===2){
     let a=(Math.atan2(x,-y)+Math.PI*2+Math.PI/5)%(2*Math.PI/5)-Math.PI/5;
     return Math.hypot(x,y)*(Math.cos(a)+1.12*Math.abs(Math.sin(a)))<1.2;
   }
   y=-y+.06;
   return (x*x+y*y-1)**3-x*x*y**3<0;
 }
 if(q.type==='dots') for(let y=0;y<H;y++)for(let x=0;x<W;x++)
   mask[y*W+x]=inside((x-288)/107,(y-162)/107)?1:0;
 function noise(x,y,s){
   let h=Math.imul(x,1597334677)^Math.imul(y,3812015801)^s;
   h=Math.imul(h^(h>>>16),0x7feb352d);h=Math.imul(h^(h>>>15),0x846ca68b);
   return ((h^(h>>>16))>>>0)%100<29 ? 195:49;
 }
 return function frame(k){
   if(q.type==='bars'){
     for(let x=0;x<W;x++)buf[x]=(Math.floor((x+q.phase-q.step*k)/80)&1)?168:80;
     for(let y=1;y<H;y++)buf.copyWithin(y*W,0,W);
   }else{
     for(let y=0;y<H;y++)for(let x=0;x<W;x++){
       const j=y*W+x, fg=mask[j];
       buf[j]=noise(Math.floor((x+(fg?-1:1)*k*q.step)/3),Math.floor(y/3),q.seed^(fg*987654321));
     }
   }
   return buf;
 }
}
function int(n){const b=Buffer.alloc(4);b.writeUInt32BE(n);return b}
function chunk(name,data){const a=Buffer.concat([Buffer.from(name),data]);return Buffer.concat([int(data.length),a,int(z.crc32(a))])}
function png(gray){
 const rows=Buffer.alloc(577*324);
 for(let y=0;y<324;y++)rows.set(gray.subarray(y*576,y*576+576),y*577+1);
 return Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',Buffer.concat([int(576),int(324),Buffer.from([8,0,0,0,0])])),chunk('IDAT',z.deflateSync(rows)),chunk('IEND',Buffer.alloc(0))])
}
function shuffle(items){for(let i=items.length-1;i>0;i--){const j=crypto.randomInt(i+1);[items[i],items[j]]=[items[j],items[i]]}return items}
if(!fs.existsSync(dir+'trial.json')){
 const bars=shuffle([-2,2,7,-7]).map(step=>({type:'bars',phase:crypto.randomInt(160),step}));
 const dots=shuffle([0,1,2,3]).map(shape=>({type:'dots',shape,seed:crypto.randomInt(1e9),step:crypto.randomInt(2)?2:-2}));
 fs.writeFileSync(dir+'trial.json',JSON.stringify([...bars,...dots]));
}
const trials=JSON.parse(fs.readFileSync(dir+'trial.json'));
const tasks=trials.map((q,i)=>{
 const frame=renderer(q),bars=q.type==='bars';
 for(const k of [0,10,20,30])fs.writeFileSync(dir+i+'-'+k+'.png',png(frame(k)));
 if(bars && Math.abs(q.step)*10>=80)throw Error('alias');
 if(!bars){
   // Verify differentiation by temporal correlation, not a static silhouette.
   const a=frame(0).slice(),b=frame(10);let hits=0;
   for(let y=148;y<176;y++)for(let x=253;x<317;x++)hits+=a[y*576+x]===b[y*576+x+q.step*10];
   if(hits!==28*64)throw Error('motion');
 }
 return {title:bars?'縦縞の流れ':'動く隠し絵',question:bars?'縦縞が流れる向きは？':'背景と逆向きに動く点の集まりは何の形？',
 lines:['4枚は時間順。撮影間隔は約167ミリ秒。',bars?'隣り合う画像間の移動距離は縞1本の幅未満です。':'静止時はランダムな点です。中央の領域と背景の動きが異なります。'],
 options:bars?['左','右']:['丸','三角','星','ハート']};
});
fs.writeFileSync(dir+'tasks.json',JSON.stringify(tasks));
fs.writeFileSync(dir+'key.json',JSON.stringify(trials.map(q=>q.type==='bars'?(q.step>0?'B':'A'):'ABCD'[q.shape])));
if(fs.existsSync(__dirname+'/trial.html'))fs.writeFileSync(dir+'play.html',fs.readFileSync(__dirname+'/trial.html','utf8').replace('/*RENDER*/',renderer.toString()).replace('/*TRIALS*/',JSON.stringify(trials)));
console.log('8 tasks prepared; temporal checks passed')
