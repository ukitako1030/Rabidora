import numpy as np
import pathlib, subprocess, tempfile, wave

R = 22050
OUT = pathlib.Path('audio')
OUT.mkdir(exist_ok=True)

def compose(name, beat, chords, melody, style):
    length = 64 * beat
    n = round(length * R)
    a = np.zeros(n, dtype=np.float64)
    rng = np.random.default_rng(712 if style == 'rails' else 843)
    def note(start, pitch, duration, gain, voice):
        t = np.arange(round(duration * R)) / R
        f = 440 * 2 ** ((pitch - 69) / 12)
        phase = 2 * np.pi * f * t
        attack = .025 if voice != 'pad' else .24
        release = .12 if voice != 'pad' else .42
        env = np.minimum(t / attack, 1) * np.minimum((duration-t) / release, 1)
        if voice == 'brass':
            s = np.sin(phase) + .32*np.sin(2*phase)*np.exp(-t*1.4) + .15*np.sin(3*phase)*np.exp(-t*2)
            env *= np.exp(-t*.8)
        elif voice == 'bell':
            s = np.sin(phase) + .25*np.sin(2*phase)*np.exp(-3*t) + .12*np.sin(3*phase)*np.exp(-5*t)
            env *= np.exp(-t*1.1)
        elif voice == 'pad':
            s = np.sin(phase) + .15*np.sin(phase*2) + .12*np.sin(phase*1.003)
        else:
            s = np.sin(phase) + .18*np.sin(phase*2)
            env *= np.exp(-t*1.1)
        idx = (np.arange(len(t)) + round(start*R)) % n
        np.add.at(a, idx, gain*s*env)
    def drum(start, kind, gain):
        duration = .18 if kind == 'kick' else .08
        t = np.arange(round(duration*R))/R
        if kind == 'kick':
            s = np.sin(2*np.pi*(48*t + 35*.035*(1-np.exp(-t/.035))))*np.exp(-t*24)
        else:
            noise = rng.standard_normal(len(t))
            s = np.r_[0, np.diff(noise)] * np.exp(-t*55) * .32
        idx = (np.arange(len(t))+round(start*R)) % n
        np.add.at(a, idx, gain*s)
    for bar in range(16):
        c = chords[bar % len(chords)]
        st = bar * 4 * beat
        note(st, c[0]-12, beat*1.8, .10, 'bass')
        note(st+2*beat, c[0]-12, beat*1.6, .075, 'bass')
        for p in c[1:]:
            note(st, p, beat*3.8, .022 if style=='rails' else .035, 'pad')
        for j in range(8):
            if style == 'rails':
                note(st+j*beat/2, c[[0,2,1,2,0,3,1,2][j]]+12, beat*.38, .036, 'bell')
                drum(st+j*beat/2, 'hat', .018 if j%2 else .025)
            elif j%2 == 0:
                note(st+j*beat/2, c[[0,1,2,3][j//2]]+12, beat*.8, .030, 'bell')
        if style == 'rails':
            for j in (0, 2): drum(st+j*beat, 'kick', .065)
            for j in (1, 3): drum(st+j*beat, 'hat', .043)
        else:
            drum(st, 'kick', .028)
        for j, interval in enumerate(melody[bar % len(melody)]):
            if interval is not None:
                note(st+j*beat, interval, beat*.83, .060 if style=='rails' else .065, 'brass' if style=='rails' else 'bell')
    # Match the measured mean loudness of existing stage music, preserving dynamics.
    a *= (10**(-25/20))/np.sqrt(np.mean(a*a))
    peak = np.max(np.abs(a))
    if peak > .75: a *= .75/peak
    with tempfile.TemporaryDirectory() as temp:
        wav = pathlib.Path(temp)/'track.wav'
        with wave.open(str(wav), 'wb') as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(R)
            w.writeframes(np.rint(np.clip(a,-1,1)*32767).astype('<i2').tobytes())
        subprocess.run(['ffmpeg','-loglevel','error','-y','-i',str(wav),'-c:a','libvorbis','-q:a','4',str(OUT/(name+'.ogg'))],check=True)
    print(name, 'seconds', length, 'RMS dB', round(20*np.log10(np.sqrt(np.mean(a*a))),2), 'peak dB', round(20*np.log10(np.max(np.abs(a))),2), 'seam delta', round(abs(a[0]-a[-1]),6))

compose('rails', .75, [[48,55,60,64],[45,52,57,60],[41,48,53,57],[43,50,55,59]], [[72,76,79,76],[69,72,76,74],[69,72,77,76],[74,71,67,None],[76,79,81,79],[76,72,69,72],[77,76,72,69],[71,74,67,None]], 'rails')
compose('skylight', .9, [[48,55,60,64],[43,50,55,59],[45,52,57,60],[41,48,53,57],[48,55,60,64],[43,50,55,59],[41,48,53,57],[43,50,55,59]], [[76,None,79,81],[79,76,74,None],[72,None,76,81],[79,77,76,None],[72,76,79,84],[83,79,74,None],[81,77,76,72],[74,None,71,None]], 'sky')
