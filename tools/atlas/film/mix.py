import numpy as np
from scipy.io import wavfile
from scipy.signal import resample_poly
from pathlib import Path
import json,subprocess as sp,re,sys,os
# Usage: python tools/atlas/film/mix.py OUTPUT_DIRECTORY STAGE_DIRECTORY...
def footage(d):
 return d/'reframed/take.avi' if (d/'reframed/matched.json').exists() else d/'take.avi'

def run(args):
 return sp.run(args,stdout=sp.PIPE,stderr=sp.PIPE,check=True)
def level(path):
 x=run(['ffmpeg','-hide_banner','-i',str(path),'-vn','-af','loudnorm=print_format=json','-f','null','-']).stderr.decode('utf8','replace')
 return float(re.search(r'"input_i"\s*:\s*"([^"]+)"',x)[1])
def tc(sec):
 ms=round(sec*1000)
 return f'{ms//3600000:02}:{ms//60000%60:02}:{ms//1000%60:02},{ms%1000:03}'
def part(d,trim=False):
 events=[json.loads(l) for l in (d/'events.jsonl').read_text('utf8').splitlines()]
 movie=footage(d)
 frames=int(run(['ffprobe','-v','error','-select_streams','v','-show_entries','stream=nb_frames','-of','csv=p=0',str(movie)]).stdout)
 game=np.frombuffer(run(['ffmpeg','-v','error','-i',str(movie),'-vn','-ar','48000','-ac','2','-f','f32le','-']).stdout,dtype='<f4').copy().reshape(-1,2)
 print(d,frames,len(game),frames/60,flush=True)
 assert abs(frames*800-len(game))<1600
 freeze=None
 if trim:
  cleared=next(e['time'] for e in events if e.get('event')=='clear')
  freeze=next((e['start'] for e in events if 'wav' in e and e['start']>cleared*60),None)
  if freeze:
   frames=min(frames,freeze+60)
 game=game[:frames*800]
 game*=10**(min(9,-28-level(movie))/20)
 lines=[]
 for e in events:
  if 'wav' not in e:continue
  if freeze and e['start']>=freeze:continue
  wav=d/e['wav']
  alternate=d/('read-'+e['wav'])
  if alternate.exists():wav=alternate
  sr,x=wavfile.read(wav)
  assert sr==24000 and x.ndim==1
  y=resample_poly(x.astype(float)/32768,2,1)
  if len(y)/48000>e['duration']+0.11:
   ratio=len(y)/48000/e['duration']
   y=np.frombuffer(run(['ffmpeg','-v','error','-i',str(wav),'-af',f'atempo={ratio}','-ar','48000','-f','f32le','-']).stdout,dtype='<f4').copy()
  vol=level(wav)
  assert -40<vol<-5
  y*=10**((-20-vol)/20)
  y[:192]*=np.linspace(0,1,192)
  y[-192:]*=np.linspace(1,0,192)
  start=e['frame']*800
  game[start:start+len(y),:]+=y[:,None]*np.array([1.04,0.95] if e['who']=='luna' else [0.95,1.04])
  lines.append((start/48000,(start+len(y))/48000,('ルナ' if e['who']=='luna' else 'アテナ')+'　'+e['text']))
 game[:9600]*=np.linspace(0,1,9600)[:,None]
 game[-28000:]*=np.linspace(1,0,28000)[:,None]
 wavfile.write(d/'mix.wav',48000,game.astype('float32'))
 return frames,lines,freeze
def finish(dirs,trim):
 subs=[]; offset=0; chapters=[]
 args=['ffmpeg','-v','error','-y']
 graph=[];order=''
 for i,d in enumerate(dirs):
  frames,lines,freeze=part(d,d.name in trim)
  chapters.append(dict(stage=d.name,start=offset,frames=frames))
  for j,(a,b,t) in enumerate(lines):
   if j+1<len(lines):b=min(b,lines[j+1][0])
   subs.append(f'{len(subs)+1}\n{tc(a+offset)} --> {tc(b+offset)}\n{t}\n\n')
  args+=['-threads','3','-i',str(footage(d)),'-i',str(d/'mix.wav')]
  length=frames/60
  cut=f'trim=end_frame={freeze},tpad=stop_mode=clone:stop={frames-freeze},' if freeze else ''
  graph.append(f'[{2*i}:v]{cut}setpts=PTS-STARTPTS,scale=out_color_matrix=bt709:in_range=pc:out_range=tv,format=yuv420p,fade=in:d=0.18,fade=out:st={length-0.38}:d=0.38[v{i}]')
  graph.append(f'[{2*i+1}:a]alimiter=limit=0.84:attack=5:release=70:level=0:latency=1,atrim=duration={length}[a{i}]')
  order+=f'[v{i}][a{i}]'
  offset+=length
 graph.append(order+f'concat=n={len(dirs)}:v=1:a=1[v][a]')
 Path('chapters.json').write_text(json.dumps(chapters),'utf8')
 Path('duo.srt').write_text(''.join(subs),'utf8')
 args+=['-i','duo.srt','-filter_complex_threads','3','-filter_complex',';'.join(graph),'-map','[v]','-map','[a]','-map',f'{len(dirs)*2}:s','-c:s','mov_text','-metadata:s:s:0','language=jpn','-disposition:s:0','0','-metadata:s:a:0','language=jpn','-metadata','title=ラビドラ ｜ ルナとアテナの通信チャレンジ','-c:v','libx264','-threads','6','-crf','16','-preset','veryfast','-color_primaries','bt709','-color_trc','bt709','-colorspace','bt709','-c:a','aac','-b:a','256k','-movflags','+faststart','Luna-Athena.mp4']
 sp.run(args,check=True)
 print('loudness',level('Luna-Athena.mp4'))
if __name__=='__main__':
 if len(sys.argv)<3:raise SystemExit('mix.py OUTPUT_DIRECTORY STAGE_DIRECTORY ...')
 inputs=[Path(d).resolve() for d in sys.argv[2:] if not d.startswith('--trim=')]
 trim={d.split('=',1)[1] for d in sys.argv[2:] if d.startswith('--trim=')}
 folder=Path(sys.argv[1])
 folder.mkdir(parents=True,exist_ok=True)
 os.chdir(folder)
 finish(inputs,trim)
