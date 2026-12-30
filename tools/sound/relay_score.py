"""Synthesize four stereo interaction cues. Durations follow sentinel.gd and relay.gd."""
from pathlib import Path
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

RATE = 48000
TAU = 2 * np.pi
OUT = Path(__file__).resolve().parents[2] / "audio" / "sfx"
rng = np.random.default_rng(41)


def clock(duration):
    return np.arange(round(RATE*duration)) / RATE


def place(mix, start, source, pan=0):
    i = round(start*RATE)
    span = mix[i:i+len(source)]
    span += source[:len(span), None] * np.sqrt([1-pan, 1+pan])


def save(name, mix, peak):
    mix *= np.minimum(1, clock(len(mix)/RATE)[::-1] / 0.016)[:, None]
    mix = np.tanh(mix / np.max(np.abs(mix)) * 1.25)
    wavfile.write(OUT / (name + ".wav"), RATE, np.round(mix * (peak*32767)).astype("<i2"))


def bell(t, f, d):
    phase = TAU * f * t
    note = np.sin(phase + .7*np.sin(phase*2)*np.exp(-38*t))
    note += (.24*np.sin(phase*2.004) + .18*np.sin(phase*3.01)) * np.exp(-16*t)
    return note * np.minimum(1, t/.002) * np.exp(-t/d)


def hiss(t, low, high):
    band = butter(3, (low, high), btype="bandpass", fs=RATE, output="sos")
    return sosfilt(band, rng.normal(size=len(t)))


def signal():
    t = clock(.2)
    mix = np.zeros((len(t), 2))
    place(mix, 0, bell(t, 659.255, .066), -.15)
    place(mix, .041, .78*bell(t, 1318.51, .048), .23)
    place(mix, .072, .16*bell(t, 1977.77, .038), -.42)
    save("signal", mix, .48)


def warning():
    t = clock(1.35)
    mix = np.zeros((len(t), 2))
    for start, f in [(0, 369.99), (.49, 440), (.94, 554.36)]:
        phase = TAU * f * (t + .0025*np.exp(-32*t))
        pulse = (np.sin(phase) + .35*np.sin(2*phase) + .1*np.sin(3*phase))
        pulse *= np.minimum(t/.006, 1) * np.clip((.16-t)/.06, 0, 1)
        place(mix, start, pulse)
        place(mix, start+.115, .2*pulse, -.5)
        place(mix, start+.185, .13*pulse, .5)
    save("warning", mix, .43)


def ray():
    t = clock(.31)
    mix = np.zeros((len(t), 2))
    env = np.minimum(1, t/.002) * np.exp(-7*t)
    for pan in (-.7, .7):
        phase = TAU*(151*t + (59+pan)*(-np.expm1(-25*t)))
        beam = np.sin(phase + 1.75*np.sin(phase*.52)) + .52*hiss(t, 1800, 9800)
        place(mix, 0, beam*env, pan)
    place(mix, 0, 1.6*np.sin(TAU*(61*t + 5*(-np.expm1(-72*t))))*env)
    save("ray", mix, .72)


def pandora():
    t = clock(1.4)
    mix = np.zeros((len(t), 2))
    # The two arpeggios converge when the beams meet, then bloom into a suspended ninth.
    for side in (-1, 1):
        for i, f in enumerate((329.63, 493.88, 659.26, 830.61, 987.77, 1479.98)):
            place(mix, i*.099+.027*(side+1), bell(t, f*(1+side*.0016), .175), side*(.87-.12*i))
        place(mix, 0, .26*hiss(t, 2500, 9500)*np.exp(-((t-.64)/.165)**2), .68*side)
    for i, f in enumerate((164.81, 246.94, 329.63, 415.3, 493.88, 739.99, 987.77, 1318.51)):
        body = np.sin(TAU*f*t) * np.minimum(1,t/.039) * np.exp(-4.8*t)
        place(mix, .63+i*.006, (.8*body+bell(t,f,.28))*(1-i*.08), (-1)**i*.38)
    place(mix, .64, 2.5*np.sin(TAU*(82.406*t + 2.7*(-np.expm1(-58*t))))*np.exp(-9*t))
    for i in range(12):
        f = rng.choice([1318.51, 1661.22, 1975.53, 2489.02, 2959.96])
        place(mix, .67+i*.042, .3*bell(t, f, .064), rng.uniform(-.9, .9))
    save("pandora", mix, .81)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    signal()
    warning()
    ray()
    pandora()
