import numpy as np, wave, subprocess, pathlib
R=22050; beat=.5; n=int(32*R); out=pathlib.Path('audio'); out.mkdir(exist_ok=True)
chords=[[48,55,60,64],[45,52,57,60],[41,48,53,57],[43,50,55,59]]
patterns=[[0,2,1,3,2,1,3,1],[0,1,3,2,1,3,2,3],[3,1,2,0,2,1,0,1],[0,2,3,1,2,3,1,2],[0,1,2,3,2,1,3,2]]
names=['title','stage_a','stage_b','stage_c','ending']
def note(a, start, midi, length, gain, voice):
 t=np.arange(int(length*R))/R; f=440*2**((midi-69)/12); p=2*np.pi*f*t
 env=np.minimum(t/.035,1)*np.exp(-t*(2.5 if voice=='bell' else 1.15))*np.minimum((length-t)/.12,1)
 if voice=='bell': s=np.sin(p)+.28*np.sin(2*p)*np.exp(-3*t)+.12*np.sin(3*p)*np.exp(-5*t)
 elif voice=='bass': s=np.sin(p)+.18*np.sin(2*p)
 else: s=np.sin(p)+.24*np.sin(2*p)+.09*np.sin(3*p)
 idx=(np.arange(len(t))+int(start*R))%n; a[idx]+=gain*s*env
for k,name in enumerate(names):
 a=np.zeros(n,dtype=np.float64)
 for bar in range(16):
  c=chords[bar%4]; start=bar*2
  note(a,start,c[0]-12,1.6,.12,'bass')
  for j in range(4): note(a,start+j*.5,c[patterns[k][(j+bar*2)%8]],.75,.075,'bell')
  if bar%2==0:
   for m in c[1:]: note(a,start,m,2.8,.025,'pad')
  if k in (1,2,3):
   note(a,start+1,c[0]-12,.5,.065,'bass')
   for j in range(4): note(a,start+j*.5+.25,c[(j+2)%4]+12,.22,.018,'bell')
 # Peak normalization leaves headroom and avoids hard limiting.
 a*=.55/max(.55,np.max(np.abs(a)))
 wav=out/(name+'.wav')
 with wave.open(str(wav),'wb') as w:
  w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((a*32767).astype('<i2').tobytes())
 subprocess.run(['ffmpeg','-loglevel','error','-y','-i',str(wav),'-c:a','libvorbis','-q:a','4',str(out/(name+'.ogg'))],check=True)
 wav.unlink()
