"""DOMINION's score: audio/score/{horizon,council,frontier}.ogg. Python 3, numpy, scipy and soundfile; every note is made here.

Three stems of one piece on one clock: horizon (peace), council (tension) and frontier (battle). audio.gd fades between
them as the world changes, so a bar of one fits the same bar of another. The piece has eight sections of eight bars, each
with its own harmony, instruments and weight, four minutes and more before a bar returns.
"""
from pathlib import Path
import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt, fftconvolve

SR = 32000
OUT = Path(__file__).resolve().parents[1] / "audio" / "score"
OUT.mkdir(exist_ok=True)
BEAT = 60 / 62.0
BAR = 4 * BEAT
SECTIONS, BARS = 8, 8
LENGTH = int(SECTIONS * BARS * BAR * SR)
rng = np.random.default_rng(41)

# Roots and chords (MIDI), D minor and its neighbours; a bar each.
D, F, G, A, Bb, C, Gm, Em = (50, [0, 3, 7, 10]), (53, [0, 4, 7, 9]), (55, [0, 4, 7, 9]), (57, [0, 3, 7, 10]), (46, [0, 4, 7, 11]), (48, [0, 4, 7, 14]), (55, [0, 3, 7, 10]), (52, [0, 3, 6, 10])
HARMONY = [
    [D, D, Bb, Bb, F, F, C, C], [D, Bb, F, C, D, Bb, Gm, A], [Bb, C, D, D, Bb, C, F, F], [Gm, Gm, D, D, Em, A, D, D],
    [F, C, D, Bb, F, C, Gm, A], [D, D, G, G, D, D, Bb, A], [Gm, Bb, F, C, Gm, Bb, A, A], [Bb, F, C, D, Bb, Gm, A, D],
]
# Which instruments play in each section: (pads, melody, low pulse, bells) 0..1
WEIGHT = [(0.7, 0.0, 0.3, 0.5), (0.9, 0.8, 0.5, 0.0), (0.6, 0.4, 0.0, 0.8), (1.0, 0.0, 0.8, 0.3),
          (0.8, 1.0, 0.6, 0.0), (0.5, 0.3, 0.0, 1.0), (1.0, 0.6, 1.0, 0.0), (0.7, 0.9, 0.3, 0.4)]
SCALE = [0, 2, 3, 5, 7, 8, 10]


def hz(note):
    return 440 * 2 ** ((note - 69) / 12)


def low(x, f, order=2):
    return sosfilt(butter(order, f, fs=SR, output="sos"), x)


def band(x, a, b):
    return sosfilt(butter(2, [a, b], fs=SR, btype="bandpass", output="sos"), x)


def strings(note, seconds, bright, attack=0.9):
    """A section, not a player: seven detuned saws, each with its own slow vibrato, behind a soft filter."""
    t = np.arange(int((seconds + 1.6) * SR)) / SR
    x = np.zeros(len(t))
    for _ in range(7):
        f = hz(note) * (1 + rng.normal(0, 0.0022)) * (1 + 0.0028 * np.sin(2 * np.pi * rng.uniform(4.2, 5.8) * t + rng.uniform(0, 6)) * np.minimum(t, 1))
        p = np.cumsum(f) / SR + rng.random()
        x += 2 * (p % 1) - 1
    x = low(x, min(bright, SR * 0.4))
    env = np.minimum(t / attack, 1) ** 1.3 * np.where(t < seconds, 1, np.exp(-(t - seconds) / 0.45))
    return x / 7 * env


def brass(note, seconds, force):
    t = np.arange(int((seconds + 0.5) * SR)) / SR
    env = np.minimum(t / 0.13, 1) * np.where(t < seconds, 1 - 0.25 * t / seconds, 0.75 * np.exp(-(t - seconds) / 0.16))
    p = 2 * np.pi * np.cumsum(hz(note) * (1 + 0.002 * np.sin(2 * np.pi * 4.6 * t))) / SR
    return sum(np.sin(h * p) / h * np.clip(env * force * 9 - h * 0.7, 0, 1) for h in range(1, 13)) * env


def flute(note, seconds):
    t = np.arange(int((seconds + 0.4) * SR)) / SR
    env = np.minimum(t / 0.16, 1) * np.where(t < seconds, 1, np.exp(-(t - seconds) / 0.12))
    p = 2 * np.pi * np.cumsum(hz(note) * (1 + 0.005 * np.sin(2 * np.pi * 5 * t) * np.clip(t - 0.3, 0, 1))) / SR
    breath = band(rng.normal(size=len(t)), hz(note) * 0.9, min(hz(note) * 3, SR * 0.4)) * 0.07
    return (np.sin(p) + 0.22 * np.sin(2 * p) + 0.08 * np.sin(3 * p) + breath) * env


def bell(note, soft=1.0):
    t = np.arange(int(3.2 * SR)) / SR
    f = hz(note)
    return sum(a * np.sin(2 * np.pi * f * r * t) * np.exp(-t * d) for r, a, d in [(1, 1, 1.5), (2.01, 0.5, 2.4), (3.02, 0.22, 4), (5.4, 0.1 * soft, 9)]) * np.minimum(t / 0.004, 1)


def pluck(note, seconds=0.5):
    """A low string struck short: the pulse under the tension."""
    t = np.arange(int(seconds * SR)) / SR
    p = hz(note) * t
    return low((2 * (p % 1) - 1) + 0.6 * (2 * ((p * 1.004) % 1) - 1), 900) * np.exp(-t * 8) * np.minimum(t / 0.006, 1)


def drum(size, force):
    """A big skin drum: the stick, the skin that drops in pitch, the shell."""
    t = np.arange(int(1.5 * SR)) / SR
    f = (62 / size) * (1 + 0.7 * np.exp(-t * 26)) * rng.uniform(0.985, 1.015)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 4.2 * size ** 0.5)
    x += 0.5 * np.sin(2 * np.pi * np.cumsum(f * 1.59) / SR) * np.exp(-t * 9)
    x += band(rng.normal(size=len(t)), 180, 2600) * np.exp(-t * 55) * 0.6 * force
    return x * force


def rim(force):
    t = np.arange(int(0.2 * SR)) / SR
    return band(rng.normal(size=len(t)), 900, 6000) * np.exp(-t * 42) * force


class Stem:
    def __init__(self):
        self.dry = np.zeros((LENGTH, 2))
        self.wet = np.zeros((LENGTH, 2))

    def put(self, x, at, gain, pan=0.5, hall=0.35):
        i = np.arange(int(at * SR), int(at * SR) + len(x)) % LENGTH      # what runs over the end belongs to the beginning
        y = x[:, None] * np.sqrt([1 - pan, pan]) * gain
        self.dry[i] += y
        self.wet[i] += y * hall

    def save(self, name, level):
        n = int(3.6 * SR)
        t = np.arange(n) / SR
        out = self.dry.copy()
        for c in range(2):
            ir = low(rng.normal(size=n), 3800) * np.exp(-t * 1.9) * np.minimum(t / 0.03, 1)
            ir /= np.sqrt((ir ** 2).sum())
            tail = fftconvolve(np.concatenate([self.wet[-n:, c], self.wet[:, c]]), ir)[n:n + LENGTH]
            out[:, c] += tail * 1.1
        out = sosfilt(butter(2, 32, fs=SR, btype="highpass", output="sos"), out, axis=0)
        rms = np.sqrt((out ** 2).mean())
        out = np.tanh(out * 10 ** (level / 20) / rms * 1.1) / 1.1
        with sf.SoundFile(OUT / (name + ".ogg"), "w", SR, 2, format="OGG", subtype="VORBIS") as f:
            for i in range(0, LENGTH, 8192):
                f.write(out[i:i + 8192])
        print(name, "%.0f s" % (LENGTH / SR), "peak %.2f" % np.abs(out).max(), "rms %.1f dB" % (20 * np.log10(np.sqrt((out ** 2).mean()))))


def tune(section):
    """A melody of the section's own: it leans on the chord on strong beats and walks the scale between them."""
    note, line = 74, []
    r = np.random.default_rng(100 + section)
    for bar in range(BARS):
        root, chord = HARMONY[section][bar]
        rhythm = [[3, 1], [2, 2], [4], [1.5, 0.5, 2], [2, 1, 1], [0]][r.integers(0, 6)] if bar % 4 != 3 else [4]
        beat = 0.0
        for k, long in enumerate(rhythm):
            if long == 0:
                continue
            wanted = [n for o in range(5, 7) for n in ((root % 12 + c) % 12 + 12 * o for c in chord)] if k == 0 else \
                     [n for n in range(62, 84) if (n - 50) % 12 in SCALE]
            near = sorted(wanted, key=lambda n: abs(n - note) + (0.5 if n == note else 0))[:3]
            note = int(near[r.integers(len(near))])
            line.append((bar * BAR + beat * BEAT, note, long * BEAT))
            beat += long
    return line


horizon, council, frontier = Stem(), Stem(), Stem()
for s in range(SECTIONS):
    pads, song, pulse, bells = WEIGHT[s]
    start = s * BARS * BAR
    melody = tune(s)
    for b in range(BARS):
        root, chord = HARMONY[s][b]
        at = start + b * BAR
        swell = 0.75 + 0.25 * np.sin(np.pi * (b + 0.5) / BARS)
        # peace: a wide string chord, its bass, bells high over it
        for i, c in enumerate(chord):
            horizon.put(strings(root + 12 + c, BAR, 1000 + 700 * swell), at, 0.20 * pads * swell, 0.2 + 0.2 * i, 0.6)
        horizon.put(strings(root - 12, BAR, 420), at, 0.34 * (0.5 + 0.5 * pads), 0.5, 0.3)
        for _ in range(rng.poisson(2.4 * bells)):
            horizon.put(bell(root + 24 + chord[rng.integers(len(chord))]), at + rng.integers(0, 8) * BEAT / 2, 0.07 * rng.uniform(0.5, 1), rng.uniform(0.2, 0.8), 0.9)
        # tension: low close strings that swell, a pulse that is not always there, a cold bell
        council.put(strings(root, BAR, 520, 1.6), at, 0.34, 0.35, 0.5)
        council.put(strings(root + chord[1] + (12 if b % 2 else 0), BAR, 640, 1.8), at, 0.17 * swell, 0.7, 0.6)
        if s % 2 == 1:
            council.put(strings(root + 24 + chord[-1], BAR, 1900, 2.2), at, 0.045, 0.6, 0.9)
        steps = [0, 1.5, 2, 3, 3.5] if s % 3 == 0 else [0, 1, 1.5, 2.5, 3] if s % 3 == 1 else [0, 2, 2.5]
        for j in steps:
            if pulse > 0 or b % 2 == 0:
                council.put(pluck(root - 12 + (chord[2] if j == steps[-1] else 0)), at + j * BEAT + rng.normal(0, 0.006), 0.42 * (0.45 + 0.55 * pulse) * rng.uniform(0.8, 1), 0.45, 0.25)
        if b % 4 == 2:
            council.put(bell(root + 36 + chord[1], 2), at + BEAT, 0.045, 0.3, 1.0)
        if b in (0, 4):
            council.put(drum(1.2, 0.8), at, 0.4, 0.5, 0.6)
        # battle: drums whose pattern changes with every section and thickens towards its end, brass, driving low strings
        r = np.random.default_rng(900 + s)
        pattern = [(k, r.uniform(0.5, 1)) for k in range(16) if k in (0, 6, 10) or r.random() < 0.24 + 0.035 * b]
        for k, force in pattern:
            big = k in (0, 10)
            frontier.put(drum(1.25 if big else 0.72, force), at + k * BEAT / 4 + rng.normal(0, 0.004), 0.62 if big else 0.34, 0.5 if big else r.uniform(0.25, 0.75), 0.4)
        for k in range(0, 16, 2):
            if s not in (2, 5):
                frontier.put(pluck(root - 12 + (12 if k % 8 == 6 else 0), 0.34), at + k * BEAT / 4, 0.36 * (1 if k % 4 == 0 else 0.65), 0.4, 0.2)
            if rng.random() < 0.55:
                frontier.put(rim(rng.uniform(0.2, 0.6)), at + (k + 1) * BEAT / 4, 0.16, 0.7, 0.3)
        if b % 2 == 0 or s in (3, 6):
            for i, c in enumerate([0, 7, 12]):
                frontier.put(brass(root - 12 + c, BAR * (0.9 if b % 4 == 2 else 0.45), 0.85), at, 0.17, 0.3 + 0.2 * i, 0.5)
        if s in (1, 4, 6, 7):
            frontier.put(strings(root + 12 + chord[1], BAR, 2100, 0.25), at, 0.12, 0.65, 0.5)
    for when, note, long in melody:
        if song > 0:
            voice = flute(note, long * 0.95) if s % 2 else strings(note, long * 0.95, 2300, 0.25)
            horizon.put(voice, start + when, (0.085 if s % 2 else 0.2) * song, 0.6 if s % 2 else 0.35, 0.8)
        if s in (3, 4, 7) and long >= BEAT:
            frontier.put(brass(note - 12, long * 0.9, 0.75), start + when, 0.12, 0.6, 0.6)
horizon.save("horizon", -17.5)
council.save("council", -17.5)
frontier.save("frontier", -18.0)
