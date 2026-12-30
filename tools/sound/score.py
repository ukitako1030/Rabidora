"""Build gap-free Vorbis stage loops from the original stereo masters.
Requires numpy, scipy and an ffmpeg with libvorbis. See docs/sound.md.
"""
import argparse
import json
from pathlib import Path
import re
import subprocess
import numpy as np
from scipy.io import wavfile
from scipy import signal, ndimage

BASE = Path(__file__).resolve().parents[2]
AUDIO = BASE / "audio"
WORK = BASE / "build" / "music"


def get_pcm(file):
    rate, data = wavfile.read(file)
    return rate, data.astype(np.float32) / (2**(8 * data.dtype.itemsize - 1))


def loop_points(rate, stereo):
    # Find matching sections using onset timing, spectral similarity, tempo
    # stability, and a penalty on pickup fades. All search units here are 10ms.
    mono = stereo.mean(axis=1)
    pcm = signal.resample_poly(mono, 8000, rate)
    frames = np.lib.stride_tricks.sliding_window_view(pcm, 512)[::80]
    fft = np.abs(np.fft.rfft(frames * np.hanning(512).astype('f'), axis=1))
    grid = np.unique(np.geomspace(2, 244, 34).astype(int))
    bands = np.sqrt(np.add.reduceat(fft[:, :246]**2, grid, axis=1))
    db = 20*np.log10(bands+0.005)
    db = np.maximum(db, np.percentile(db, 90, axis=0)-40)
    shape = (db - db.mean(axis=0)) / (db.std(axis=0)+1.0)
    shape = ndimage.gaussian_filter1d(shape, 1.5, axis=0)
    pulse = np.maximum(0, np.diff(db, axis=0, prepend=db[0:1])).mean(axis=1)
    pulse = ndimage.gaussian_filter1d(pulse, 1.15)
    pulse /= pulse.std() + 1e-5
    energy = np.sqrt(np.mean(bands**2, axis=1))
    loud = ndimage.uniform_filter1d(energy, 260) / np.median(energy)
    def peaks(x):
        x = x-x.mean(axis=0)
        corr = signal.correlate(x,x,mode="full",method="fft")
        return corr[len(x)-1:] / max(0.001, corr[len(x)-1])
    rhythm = peaks(pulse)
    chord = np.mean([peaks(x) for x in shape.T], axis=0)
    score = (rhythm + chord*0.8) / np.maximum(0.20, 1-np.arange(len(shape))/len(shape))
    candidates = signal.find_peaks(score, distance=7)[0]
    candidates = [int(k) for k in candidates if 4350 < k < len(pulse)-425]
    best = []
    for lag in sorted(candidates, key=lambda k: -score[k])[:48]:
        error = np.abs(shape[:-lag]-shape[lag:]).mean(axis=1)
        onset_error = np.abs(pulse[:-lag]-pulse[lag:])
        err = error + onset_error*0.32
        start_cost = 0.24 * ndimage.uniform_filter1d(err,48) + 0.39 * ndimage.uniform_filter1d(err,153) + 0.37 * ndimage.uniform_filter1d(err,430)
        start_cost += 0.18 * (np.abs(np.log(loud[lag:]+1e-6))+np.abs(np.log(loud[:-lag]+1e-6)))
        start_cost += np.arange(len(err))*0.000033
        cut = int(np.argmin(start_cost[125:-110]))+125
        cost = start_cost[cut] - 0.07*score[lag] - 0.000036*lag
        best.append((cost,cut,lag))
    cost, start, lag = min(best)
    head, length = round(rate*(start+3.2)/100), round(rate*lag/100)
    # Resolve sample phase within one onset bin in a short window around the cut.
    span = int(0.14*rate)
    delta = int(0.014*rate)
    x = mono[head-span:head+span]
    y = mono[head+length-span-delta:head+length+span+delta]
    corr = signal.correlate(y, x, mode="valid", method="fft")
    offset = int(np.argmax(corr))-delta
    return [head, length + offset, int(0.48*rate)]


def loop(stereo, head, length, blend):
    # Output starts just after the crossfade. End sample and first sample
    # are two consecutive samples from the source, including both channels.
    lo = head - blend//2
    assert 0 < lo < lo+blend < lo+length < lo+length+blend <= len(stereo)
    a = stereo[lo+length:lo+length+blend]
    b = stereo[lo:lo+blend]
    correlation = max(0, np.sum(a*b) / np.sqrt(np.sum(a*a)*np.sum(b*b)+1.0e-12))
    theta = np.linspace(0, np.pi/2, blend)[:,None]
    gain = (1+correlation*np.sin(2*theta))**-0.5
    seam = (a*np.cos(theta)+b*np.sin(theta))*gain
    return np.vstack((stereo[lo+blend:lo+length], seam)).astype('<f4')


def render(name, rate, pcm, level):
    base = ['ffmpeg','-nostdin','-hide_banner','-y','-f','f32le','-ac','2','-ar',str(rate),'-i','-']
    analysis = subprocess.run(base+['-af','ebur128=peak=true','-f','null','-'], input=pcm.tobytes(),
                              capture_output=True, check=True).stderr.decode(errors='replace').split("Summary:")[-1]
    lufs = float(re.search(r'I:\s+(-?[\d.]+) LUFS',analysis)[1])
    peak = float(re.search(r'Peak:\s+(-?[\d.]+) dBFS',analysis)[1])
    gain = min(level-lufs, -1.6-peak)
    # Keep dynamics intact and reserve intersample headroom for the game mix.
    out = AUDIO / (name+'.ogg')
    subprocess.run(base+['-loglevel','error','-af',f'volume={gain:.2f}dB','-c:a','libvorbis','-q:a','6',
                         '-metadata','artist=Project Pandora','-metadata',f'title={name}',str(out)],
                   input=pcm.tobytes(), check=True)
    print(f"{name:12} {len(pcm)/rate:6.2f}s, {lufs+gain:.1f} LUFS, {peak+gain:.1f} dBTP", flush=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--find", action="store_true", help="Analyze original WAVs in build/music")
    ap.add_argument("sources",nargs="*")
    args = ap.parse_args()
    if args.find:
        points = {}
        for src in sorted(WORK.glob("*.wav")):
            if args.sources and src.stem not in args.sources:
                continue
            rate, pcm = get_pcm(src)
            if len(pcm) < 50 * rate:
                continue
            point = loop_points(rate, pcm)
            points[src.stem] = point
            print(src.stem, point, "seconds", [round(v/rate,3) for v in point], flush=True)
        (WORK / "points.json").write_text(json.dumps(points,indent=2))
    else:
        cfg = json.loads(Path(__file__).with_name("score.json").read_text(encoding='utf-8'))
        for name, track in cfg.items():
            if args.sources and name not in args.sources:
                continue
            rate, pcm = get_pcm(WORK / (track["source"] + ".wav"))
            render(name, rate, loop(pcm,*track["samples"]), track.get("lufs",-16.5))

if __name__ == '__main__':
    main()
