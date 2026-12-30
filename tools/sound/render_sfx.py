"""Render Labyrinth of Pandora's original PCM sound effects.

Run `python tools/sound/render_sfx.py` with NumPy and SciPy installed.
Locally synthesized layers and three original Stable Audio texture recordings. A fixed random seed makes them reproducible.
"""

from pathlib import Path
import struct
import wave

import numpy as np
from scipy import signal
from scipy.io import wavfile


RATE = 48000
TAU = 2 * np.pi
ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "audio" / "sfx"


def time(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def envelope(t, attack, release, decay=None):
    end = t.size / RATE
    fade_in = np.sin(np.clip(t / attack, 0, 1) * np.pi / 2) ** 2
    fade_out = np.sin(np.clip((end - t - 1 / RATE) / release, 0, 1) * np.pi / 2) ** 2
    return fade_in * fade_out if decay is None else fade_in * fade_out * np.exp(-t / decay)


def swept(t, start, end, harmonics=(1.0,), curve=1.0, phase_mod=0):
    fraction = t / max(t[-1], 1 / RATE)
    phase = TAU * np.cumsum(start + (end - start) * fraction**curve) / RATE
    phase = phase + phase_mod * np.sin(phase * 1.499)
    return sum(weight * np.sin(phase * harmonic) for harmonic, weight in enumerate(harmonics, 1))


def filtered_noise(rng, t, low, high):
    white = rng.standard_normal(t.size)
    sos = signal.butter(2, (low, high), btype="bandpass", fs=RATE, output="sos")
    filtered = signal.sosfilt(sos, white)
    return filtered / max(np.sqrt(np.mean(filtered**2)), 0.001)


class Effect:
    def __init__(self, rng, seconds):
        self.rng = rng
        self.samples = np.zeros((time(seconds).size, 2))

    def add(self, start, mono, level, pan=0):
        position = round(start * RATE)
        data = mono[: max(0, self.samples.shape[0] - position)]
        gains = np.array([np.sqrt(1 - pan), np.sqrt(1 + pan)])
        self.samples[position : position + data.size] += data[:, None] * gains * level

    def texture(self, name, position, seconds, amount, speed=1.0, offset=0.0):
        rate, pcm = wavfile.read(Path(__file__).with_name("textures") / (name + ".wav"))
        t = time(seconds)
        x = (offset + speed * t) * rate
        source = np.column_stack([np.interp(x, np.arange(len(pcm)), side) for side in pcm.T])
        source /= max(1, np.max(np.abs(source)))
        source *= envelope(t, 0.011, 0.20)[:, None]
        start = round(position*RATE)
        self.samples[start:start+len(t)] += source * amount

    def sweep(self, start, seconds, hz, end_hz, level, *, pan=0, attack=0.008,
              release=0.035, decay=None, harmonics=(1, 0.2), curve=1, fm=0):
        t = time(seconds)
        oscillator = swept(t, hz, end_hz, harmonics, curve, fm)
        self.add(start, oscillator * envelope(t, attack, release, decay), level, pan)

    def noise(self, start, seconds, low, high, level, *, pan=0, attack=0.007,
              release=0.025, decay=None, flutter=0):
        t = time(seconds)
        source = filtered_noise(self.rng, t, low, high)
        if flutter:
            source *= 0.55 + 0.45 * np.cos(TAU * t * flutter)
        self.add(start, source * envelope(t, attack, release, decay), level, pan)

    def resonator(self, start, seconds, hz, level, *, pan=0, decay=0.09,
                  ratios=(1, 2.04, 2.73, 4.31), weights=(1, 0.27, 0.14, 0.06)):
        t = time(seconds)
        resonances = sum(
            weight * np.sin(TAU * t * hz * ratio + self.rng.uniform(-0.7, 0.7))
            * np.exp(-t * np.sqrt(ratio) / decay)
            for ratio, weight in zip(ratios, weights)
            if hz * ratio < 6300
        )
        self.add(start, resonances * envelope(t, 0.0025, 0.04), level, pan)

    def impact(self, start, body, level, *, pan=0, dense=False):
        self.sweep(start, 0.11, body * 1.3, body * 0.7, level, pan=pan, attack=0.002,
                   decay=0.034, harmonics=(1, 0.33, 0.1), curve=0.4)
        self.noise(start, 0.073, 210, 1400, level * 0.29, pan=pan, attack=0.002,
                   decay=0.02)
        if dense:
            self.noise(start, 0.046, 1400, 4100, level * 0.24, pan=pan, attack=0.0015,
                       decay=0.014)

    def reflections(self, amount):
        dry = self.samples.copy()
        sos = signal.butter(1, 2900, fs=RATE, output="sos")
        dark = signal.sosfilt(sos, dry, axis=0)
        for seconds, gain, crossed in [(0.017, 0.24, True), (0.033, 0.18, False),
                                       (0.058, 0.12, True), (0.093, 0.09, True)]:
            delay = round(seconds * RATE)
            reflected = dark[:, ::-1] if crossed else dark
            self.samples[delay:] += reflected[:-delay] * gain * amount


def power(rng):
    fx = Effect(rng, 1.05)
    fx.impact(0, 104, 0.9, dense=True)
    fx.resonator(0.008, 0.31, 197, 0.22, decay=0.065)
    fx.noise(0.013, 0.52, 570, 3800, 0.094, attack=0.012, release=0.16, flutter=43)
    arcs = [(0.009, 0.077, -0.21, 0.49), (0.077, 0.048, 0.38, 0.28),
            (0.136, 0.089, -0.47, 0.43), (0.224, 0.054, 0.18, 0.28),
            (0.28, 0.072, 0.49, 0.33), (0.372, 0.087, -0.30, 0.23),
            (0.489, 0.063, 0.19, 0.14), (0.563, 0.05, -0.24, 0.09)]
    for offset, duration, pan, level in arcs:
        fx.noise(offset, duration, 780, 5000, level, pan=pan, attack=0.002,
                 decay=0.023, flutter=float(rng.uniform(110, 220)))
        fx.sweep(offset + 0.002, duration, float(rng.uniform(620, 960)), 340,
                 level * 0.44, pan=pan, attack=0.002, decay=0.022,
                 harmonics=(1, 0.22, 0.16, 0.07), fm=2.2)
    t = time(0.94)
    phase = TAU * (60 * t - 11 * 0.12 * (1 - np.exp(-t / 0.12)))
    motor = sum(weight * np.sin(phase * order) for order, weight in
                [(1, 0.42), (2, 0.61), (3, 0.31), (4, 0.17), (5, 0.07), (7, 0.04)])
    fx.add(0.095, motor * envelope(t, 0.29, 0.29), 0.29)
    fx.resonator(0.60, 0.37, 312, 0.056, pan=0.23, decay=0.115)
    fx.texture("arc", 0.001, 0.99, 0.96, speed=1.16, offset=0.018)
    fx.reflections(0.65)
    return fx


def hack(rng):
    fx = Effect(rng, 1.08)
    fx.impact(0, 194, 0.23, pan=-0.15)
    fx.resonator(0.016, 0.17, 461, 0.16, pan=-0.18, decay=0.039)
    fx.sweep(0.043, 0.21, 310, 1010, 0.19, pan=-0.36, attack=0.022,
             curve=1.55, harmonics=(1, 0.24, 0.12), fm=0.65)
    fx.sweep(0.088, 0.20, 1490, 740, 0.13, pan=0.39, attack=0.03,
             harmonics=(1, 0.14), fm=0.60)
    for index, (offset, hz) in enumerate([(0.205, 583), (0.252, 776), (0.292, 682),
                                          (0.353, 960), (0.393, 742), (0.438, 1050),
                                          (0.484, 894), (0.528, 1175)]):
        pan = (-0.39 if index % 2 == 0 else 0.36) + (index / 7 - 0.5) * 0.20
        fx.sweep(offset, 0.048, hz * 1.075, hz, 0.29, pan=pan, attack=0.004,
                 release=0.019, harmonics=(1, 0.26, 0.12), fm=0.85)
        fx.noise(offset, 0.03, 1450, 3300, 0.058, pan=pan, attack=0.0015, decay=0.011)
    fx.sweep(0.588, 0.125, 440, 296, 0.20, attack=0.003, decay=0.035,
             harmonics=(1, 0.32, 0.13))
    for offset, hz, pan, level in [(0.628, 480, -0.22, 0.21), (0.685, 640, 0.16, 0.28),
                                   (0.743, 960, 0.24, 0.23)]:
        fx.resonator(offset, 0.30, hz, level, pan=pan, decay=0.105,
                     ratios=(1, 1.99, 2.97, 4.04), weights=(1, 0.23, 0.08, 0.025))
    fx.texture("data", 0.046, 0.60, 0.16, speed=1.62, offset=0.04)
    fx.reflections(0.85)
    return fx


def transform(rng):
    fx = Effect(rng, 0.94)
    fx.impact(0.008, 117, 0.41)
    fx.noise(0.05, 0.42, 320, 1700, 0.097, pan=-0.23, attack=0.12, release=0.11)
    fx.sweep(0.025, 0.44, 196, 524, 0.18, attack=0.071, release=0.12,
             harmonics=(1, 0.37, 0.17, 0.08), curve=1.3, fm=0.73)
    for index, hz in enumerate([294, 392, 494, 588, 784]):
        fx.resonator(0.13 + index * 0.071, 0.45, hz, 0.23, pan=(-1) ** index * 0.3,
                     decay=0.15, ratios=(1, 2.01, 3.08, 3.98))
    fx.impact(0.426, 146, 0.35, dense=True)
    fx.resonator(0.455, 0.46, 1176, 0.14, pan=0.21, decay=0.16)
    fx.texture("stardust", 0.014, 0.90, 0.47, speed=1.21)
    fx.reflections(1.35)
    return fx


def owl(rng):
    fx = Effect(rng, 0.94)
    fx.noise(0.012, 0.24, 210, 1370, 0.19, pan=-0.39, attack=0.061, release=0.098)
    fx.noise(0.181, 0.32, 280, 2200, 0.16, pan=0.35, attack=0.091, release=0.12)
    for offset, seconds, hz, pan, level in [(0.141, 0.158, 442, -0.13, 0.31),
                                            (0.348, 0.231, 544, 0.13, 0.51)]:
        t = time(seconds)
        contour = hz * (1 + 0.09 * np.sin(np.pi * t / t[-1]) - 0.075 * (t / t[-1])**2)
        phase = TAU * np.cumsum(contour) / RATE + 0.23 * np.sin(TAU * 23 * t)
        hoot = np.sin(phase) + 0.42 * np.sin(2 * phase) + 0.12 * np.sin(3 * phase)
        hoot *= 0.91 + 0.09 * np.sin(TAU * t * 37)
        fx.add(offset, hoot * envelope(t, 0.041, 0.082), level, pan)
    for offset, hz, pan in [(0.17, 661, -0.34), (0.303, 880, 0.24),
                            (0.493, 1108, -0.22), (0.565, 1320, 0.33)]:
        fx.resonator(offset, 0.34, hz, 0.13, pan=pan, decay=0.12)
    fx.reflections(1.0)
    return fx


def revert(rng):
    fx = Effect(rng, 0.63)
    fx.noise(0, 0.39, 290, 1800, 0.11, pan=0.18, attack=0.039, release=0.14)
    for index, hz in enumerate([987, 742, 588, 392]):
        fx.resonator(0.018 + index * 0.06, 0.31, hz, 0.22, pan=(1 - index) * 0.16,
                     decay=0.089)
    fx.sweep(0.08, 0.34, 510, 158, 0.35, attack=0.018, release=0.15,
             harmonics=(1, 0.22, 0.09), curve=0.66, fm=0.44)
    fx.impact(0.278, 133, 0.21)
    fx.reflections(1.0)
    return fx


def current(rng):
    t = time(3)
    core = sum(weight * np.sin(TAU * t * hz + rng.uniform(0, TAU)) for hz, weight in
               [(60, 0.31), (120, 0.48), (180, 0.21), (240, 0.14), (300, 0.09),
                (420, 0.05), (540, 0.025), (660, 0.012)])
    core *= 0.89 + 0.06 * np.sin(TAU * t * 2 / 3) + 0.05 * np.sin(TAU * t * 7 / 3)
    bins = np.fft.rfftfreq(t.size, 1 / RATE)
    band = np.exp(-((bins - 780) / 405) ** 2) + 0.32 * np.exp(-((bins - 1540) / 670) ** 2)
    band[0] = 0
    stereo = []
    for side in [0, 1]:
        phase = rng.uniform(0, TAU, bins.size)
        breath = np.fft.irfft(band * np.exp(1j * phase), n=t.size)
        breath /= np.std(breath)
        texture = breath * (0.68 + 0.20 * np.sin(TAU * t * (side + 2) / 3 + side)
                            + 0.12 * np.sin(TAU * t * 60 + side))
        stereo.append(core + texture * 0.064)
    return np.column_stack(stereo)


def jump(rng):
    fx = Effect(rng, 0.27)
    fx.noise(0, 0.113, 140, 1750, 0.17, pan=-0.10, attack=0.004, decay=0.038)
    fx.impact(0.002, 105, 0.25)
    fx.sweep(0.021, 0.17, 165, 485, 0.53, pan=0.10, attack=0.011,
             release=0.079, harmonics=(1, 0.48, 0.24, 0.07), curve=0.60, fm=0.57)
    fx.resonator(0.044, 0.15, 748, 0.093, pan=-0.2, decay=0.041)
    fx.reflections(0.45)
    return fx


def land(rng):
    fx = Effect(rng, 0.23)
    fx.impact(0.002, 110, 0.74, dense=True)
    fx.resonator(0.011, 0.165, 242, 0.15, pan=-0.13, decay=0.048)
    fx.noise(0.024, 0.123, 240, 1450, 0.12, pan=0.20, attack=0.008, decay=0.028)
    fx.reflections(0.44)
    return fx


def step(rng):
    fx = Effect(rng, 0.17)
    fx.noise(0, 0.081, 350, 2650, 0.23, pan=-0.19, attack=0.003, decay=0.016)
    fx.impact(0.008, 140, 0.62)
    fx.noise(0.031, 0.056, 1200, 3500, 0.085, pan=0.25, attack=0.004, decay=0.017)
    fx.reflections(0.32)
    return fx


def fly(rng):
    fx = Effect(rng, 0.33)
    for offset, pan, level in [(0.004, -0.31, 0.30), (0.087, 0.22, 0.20)]:
        fx.noise(offset, 0.18, 330, 2510, level, pan=pan, attack=0.026, release=0.09)
        fx.noise(offset + 0.025, 0.103, 105, 390, level * 0.49, pan=pan, attack=0.019,
                 release=0.064)
    fx.sweep(0.021, 0.18, 269, 464, 0.22, attack=0.019, release=0.104,
             harmonics=(1, 0.16), fm=0.40)
    fx.reflections(0.54)
    return fx


def fall(rng):
    fx = Effect(rng, 0.54)
    fx.noise(0.005, 0.33, 390, 2010, 0.15, pan=-0.19, attack=0.034, release=0.14)
    fx.sweep(0.006, 0.36, 622, 135, 0.42, attack=0.025, release=0.077,
             harmonics=(1, 0.25, 0.065), curve=0.78, fm=0.75)
    fx.sweep(0.048, 0.27, 953, 286, 0.12, pan=0.37, attack=0.03, release=0.14)
    fx.impact(0.292, 83, 0.38, pan=0.06)
    fx.reflections(0.88)
    return fx


def switch(rng):
    fx = Effect(rng, 0.24)
    fx.noise(0.001, 0.062, 650, 4190, 0.21, pan=-0.12, attack=0.001, decay=0.015)
    fx.resonator(0.004, 0.15, 534, 0.43, pan=-0.12, decay=0.042)
    fx.impact(0.05, 182, 0.47, pan=0.13, dense=True)
    fx.resonator(0.063, 0.15, 341, 0.26, pan=0.14, decay=0.038)
    fx.reflections(0.40)
    return fx


def plate(rng):
    fx = Effect(rng, 0.35)
    fx.impact(0.003, 145, 0.61, dense=True)
    fx.resonator(0.009, 0.28, 267, 0.33, pan=-0.16, decay=0.090,
                 ratios=(1, 1.43, 2.94, 4.81))
    fx.resonator(0.051, 0.24, 540, 0.18, pan=0.16, decay=0.071)
    fx.reflections(0.62)
    return fx


def lift(rng):
    fx = Effect(rng, 0.72)
    fx.impact(0, 105, 0.55, dense=True)
    fx.noise(0.022, 0.42, 240, 1350, 0.145, pan=-0.19, attack=0.045, release=0.09,
             flutter=24)
    fx.sweep(0.029, 0.45, 73, 131, 0.42, attack=0.06, release=0.14,
             harmonics=(1, 0.77, 0.46, 0.21, 0.08), curve=0.58, fm=0.26)
    for offset, hz, pan in [(0.078, 300, 0.30), (0.138, 247, -0.23), (0.196, 314, 0.26),
                            (0.249, 294, -0.31), (0.299, 346, 0.16)]:
        fx.resonator(offset, 0.19, hz, 0.12, pan=pan, decay=0.037)
    fx.noise(0.39, 0.26, 690, 2900, 0.09, pan=0.26, attack=0.028, release=0.15)
    fx.reflections(0.87)
    return fx


def door(rng):
    fx = Effect(rng, 0.76)
    fx.impact(0.003, 132, 0.56, dense=True)
    fx.resonator(0.007, 0.30, 229, 0.27, pan=-0.14, decay=0.066)
    fx.noise(0.063, 0.43, 105, 770, 0.18, pan=-0.21, attack=0.065, release=0.09,
             flutter=20)
    fx.noise(0.084, 0.35, 460, 1750, 0.12, pan=0.27, attack=0.078, release=0.11)
    fx.sweep(0.060, 0.42, 199, 98, 0.23, attack=0.072, release=0.13,
             harmonics=(1, 0.63, 0.14), fm=0.35)
    fx.impact(0.415, 87, 0.73, pan=0.13, dense=True)
    fx.resonator(0.422, 0.28, 179, 0.23, pan=0.24, decay=0.075)
    fx.reflections(0.83)
    return fx


def restart(rng):
    fx = Effect(rng, 0.62)
    fx.noise(0, 0.29, 210, 2290, 0.20, pan=-0.29, attack=0.13, release=0.025)
    fx.sweep(0.016, 0.26, 351, 118, 0.28, pan=-0.13, attack=0.043, release=0.02,
             harmonics=(1, 0.33, 0.14), fm=1.1)
    fx.impact(0.229, 157, 0.60, dense=True)
    fx.resonator(0.257, 0.31, 382, 0.33, pan=0.12, decay=0.073)
    fx.resonator(0.312, 0.28, 572, 0.29, pan=-0.11, decay=0.084)
    fx.reflections(0.85)
    return fx


def denied(rng):
    fx = Effect(rng, 0.32)
    for offset, hz, pan, level in [(0.005, 291, -0.13, 0.58), (0.111, 206, 0.10, 0.41)]:
        fx.sweep(offset, 0.14, hz, hz * 0.91, level, pan=pan, attack=0.006,
                 release=0.058, harmonics=(1, 0.42, 0.15), fm=0.88, decay=0.09)
        fx.noise(offset, 0.064, 450, 1950, 0.099, pan=pan, attack=0.003, decay=0.018)
    fx.reflections(0.47)
    return fx


def ui(rng):
    fx = Effect(rng, 0.16)
    fx.noise(0, 0.036, 1150, 3700, 0.16, attack=0.002, decay=0.009)
    fx.resonator(0.004, 0.12, 592, 0.58, pan=-0.08, decay=0.034,
                 ratios=(1, 1.99, 2.68, 4.16), weights=(1, 0.31, 0.13, 0.035))
    fx.reflections(0.29)
    return fx


def select(rng):
    fx = Effect(rng, 0.24)
    fx.noise(0, 0.045, 780, 2900, 0.11, attack=0.002, decay=0.010)
    fx.resonator(0.004, 0.16, 614, 0.45, pan=-0.16, decay=0.043)
    fx.resonator(0.045, 0.17, 920, 0.55, pan=0.14, decay=0.056)
    fx.reflections(0.47)
    return fx


def link(rng):
    fx = Effect(rng, 0.44)
    fx.impact(0.005, 166, 0.21)
    fx.sweep(0.021, 0.12, 279, 521, 0.23, pan=-0.23, attack=0.008,
             release=0.057, harmonics=(1, 0.23), fm=0.64)
    fx.resonator(0.086, 0.29, 535, 0.44, pan=-0.13, decay=0.092)
    fx.resonator(0.118, 0.27, 802, 0.34, pan=0.21, decay=0.086)
    fx.reflections(0.70)
    return fx


def clear(rng):
    fx = Effect(rng, 1.26)
    for index, (offset, hz) in enumerate([(0.0, 440.0), (0.118, 554.37), (0.236, 659.26),
                                          (0.349, 880.0), (0.499, 1108.73)]):
        pan = -0.23 + 0.10 * index
        fx.resonator(offset, 0.64, hz, 0.32, pan=pan, decay=0.14,
                     ratios=(1, 2.0, 3.013, 4.052), weights=(1, 0.16, 0.07, 0.023))
        fx.sweep(offset + 0.014, 0.28, hz * 0.50, hz * 0.50, 0.13, pan=pan,
                 attack=0.016, release=0.14, harmonics=(1, 0.1))
    for hz, pan in [(220, -0.19), (329.63, 0.18), (554.37, 0.0)]:
        fx.sweep(0.42, 0.69, hz, hz, 0.12, pan=pan, attack=0.08,
                 release=0.33, harmonics=(1, 0.22, 0.08))
    fx.reflections(1.21)
    return fx


def ending(rng):
    fx = Effect(rng, 2.28)
    fx.noise(0.01, 0.77, 190, 1760, 0.067, attack=0.44, release=0.31)
    for offset, hz, pan in [(0.10, 392.0, -0.27), (0.28, 587.33, -0.13),
                            (0.455, 739.99, 0.24), (0.656, 880.0, -0.16),
                            (0.856, 1174.66, 0.24), (1.17, 987.77, 0.12)]:
        fx.resonator(offset, 1.0, hz, 0.24, pan=pan, decay=0.23,
                     ratios=(1, 2.0, 2.994, 4.014), weights=(1, 0.14, 0.045, 0.021))
    for hz, pan in [(146.83, 0), (196, -0.29), (293.66, 0.28), (369.99, 0.13)]:
        fx.sweep(0.62, 1.53, hz, hz, 0.13, pan=pan, attack=0.20, release=0.73,
                 harmonics=(1, 0.21, 0.07), fm=0.13)
    fx.reflections(1.70)
    return fx


# Peak levels are dBFS. Routine interaction sounds leave room for music and voices.
CUES = [
    (jump, -12), (land, -14), (power, -5), (hack, -7), (switch, -11),
    (lift, -10), (door, -9), (fall, -10), (restart, -10), (clear, -8), (ui, -17),
    (plate, -11), (transform, -7), (revert, -10), (fly, -15), (denied, -13),
    (ending, -9), (select, -15), (owl, -8), (current, -19), (step, -21), (link, -12),
]


def pcm_16(samples, peak_db, looping):
    if not looping:
        # Trim subsonic movement and soften the material above the consonant range.
        sos = signal.butter(2, (48, 9100), btype="bandpass", fs=RATE, output="sos")
        samples = signal.sosfilt(sos, samples, axis=0)
        fade_samples = round(0.025 * RATE)
        samples[-fade_samples:] *= np.sin(np.linspace(np.pi / 2, 0, fade_samples))[:, None] ** 2
    samples *= 10 ** (peak_db / 20) / np.max(np.abs(samples))
    return np.round(samples * 32767).astype("<i2")


def write_wave(path, pcm, looping):
    with wave.open(str(path), "wb") as stream:
        stream.setparams((2, 2, RATE, 0, "NONE", "not compressed"))
        stream.writeframes(pcm.tobytes())
    if looping:
        header = struct.pack("<9I", 0, 0, round(1e9 / RATE), 60, 0, 0, 0, 1, 0)
        loop = struct.pack("<6I", 0, 0, 0, len(pcm) - 1, 0, 0)
        chunk = b"smpl" + struct.pack("<I", len(header + loop)) + header + loop
        with path.open("r+b") as stream:
            stream.seek(0, 2)
            stream.write(chunk)
            size = stream.tell()
            stream.seek(4)
            stream.write(struct.pack("<I", size - 8))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for index, (render, peak_db) in enumerate(CUES):
        name = render.__name__
        looping = render is current
        result = render(np.random.default_rng(15871 + index))
        samples = result if looping else result.samples
        pcm = pcm_16(samples, peak_db, looping)
        write_wave(OUT / f"{name}.wav", pcm, looping)
        rms = 20 * np.log10(np.sqrt(np.mean((pcm.astype(float) / 32768)**2)))
        print(f"{name:10s} {len(pcm) / RATE:5.2f} s   {peak_db:3d} dBFS peak  {rms:5.1f} dBFS RMS")


if __name__ == "__main__":
    main()
