"""Builds DOMINION's battle sounds (audio/battle/*.ogg) out of real recordings, all of them CC0 (public domain).

    python3 tools/compose_battle.py <firearm library> <sfx library> [name ...]

firearm library: github.com/buddingmonkey/FreeFirearmsSFXLibrary (Ben Jaszczak's Free Firearm Sound Library, CC0)
sfx library:     github.com/Robj1925/free-sfx-library, folder sounds/lavender-cc0-sounds (rubberduck, Kenney, Ben Burnes; CC0)
Ordinary speakers give little below 100 Hz, so the weight of a blast is kept between 100 and 400 Hz, not in a sub-bass hum.
Needs numpy, scipy and soundfile. With names, only the sounds that begin with them are built again.

How a sound is made. The guns were recorded at 96 and 192 kHz by microphones near, at middle distance and far away. A gun
bigger than a rifle is a rifle's shot played slower: the pressure wave of a blast keeps its shape and stretches with the
charge, and at that rate of sampling it stays full of detail at a fifth of its speed. Each sound is layered from different
takes (the crack, the body, the ground's answer), so no two variants share a recording in the same place. What is heard
from afar is made of the far microphones' takes, dulled by the air and smeared by echoes; it is not the near sound turned
down. scripts/battle_sounds.gd plays them.
"""
import sys
import zlib
from pathlib import Path
import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt, fftconvolve, resample

SR = 44100
OUT = Path(__file__).resolve().parents[1] / "audio" / "battle"
GUNS, SFX = Path(sys.argv[1]), Path(sys.argv[2])
ONLY = sys.argv[3:]
rng = np.random.default_rng(1)

# ---------------------------------------------------------------- recordings

# The takes: (file, microphone). P files are the library's own prepared shots.
NEAR = {
    "ak": ["Prepared SFX/AK-47/C_28P", "Master Tracks/AK-47/C_25", "Master Tracks/AK-47/C_28", "Prepared SFX/SKS/U_14P"],
    "ar": ["Prepared SFX/AR-15/D_32P", "Master Tracks/AR-15/D_31", "Master Tracks/AR-15/D_32"],
    "bolt": ["Prepared SFX/Mosin Nagant/M_21P", "Prepared SFX/1917/B_24P", "Prepared SFX/Tikka/W_29P", "Prepared SFX/Arisaka/E_25P",
             "Prepared SFX/Savage 10 .300 Blackout/T_27P"],
    "shotgun": ["Prepared SFX/Nova/O_21P", "Prepared SFX/CD/H_21P", "Prepared SFX/Model 12/K_22P", "Prepared SFX/Mossberg/N_30P"],
}
MID = {
    "ak": ["Prepared SFX/AK-47/C_31P", "Prepared SFX/SKS/U_19P"],
    "ar": ["Prepared SFX/AR-15/D_24P"],
    "bolt": ["Prepared SFX/Mosin Nagant/M_26P", "Prepared SFX/1917/B_16P", "Prepared SFX/Tikka/W_24P", "Prepared SFX/Arisaka/E_18P"],
    "shotgun": ["Prepared SFX/Nova/O_17P", "Prepared SFX/Mossberg/N_26P", "Prepared SFX/Model 12/K_17P", "Prepared SFX/CD/H_16P"],
}
FAR = {
    "ak": ["Master Tracks/AK-47/C_17", "Master Tracks/AK-47/C_23", "Master Tracks/AK-47/C_24"],
    "ar": ["Master Tracks/AR-15/D_25", "Master Tracks/AR-15/D_26"],
    "bolt": ["Master Tracks/Mosin Nagant/M_23", "Master Tracks/Mosin Nagant/M_25", "Master Tracks/1917/B_21", "Master Tracks/1917/B_22",
             "Master Tracks/Tikka/W_23", "Master Tracks/Tikka/W_25"],
    "shotgun": ["Master Tracks/Nova/O_15", "Master Tracks/Nova/O_17"],
}
_takes = {}


def filt(x, sr, low=None, high=None, order=2):
    if low:
        x = sosfilt(butter(order, low, fs=sr, btype="highpass", output="sos"), x)
    if high and high < sr * 0.49:
        x = sosfilt(butter(order, high, fs=sr, btype="lowpass", output="sos"), x)
    return x


def takes(table, kind):
    """Every single shot of a kind of gun from one distance: [(samples, rate)], each from just before its crack."""
    key = (id(table), kind)
    if key in _takes:
        return _takes[key]
    found = []
    for name in table[kind]:
        x, sr = sf.read(GUNS / (name + ".wav"), always_2d=True)
        x = x[:, int(np.abs(x).max(0).argmax())]      # one microphone: two added together would comb
        x = filt(x - x.mean(), sr, low=18)
        loud = np.abs(x)
        block = sr // 200
        env = loud[: len(loud) // block * block].reshape(-1, block).max(1)
        starts, last = [], -10**9
        for i in np.where(env > env.max() * 0.35)[0]:
            if i - last > 200:                       # a second of quiet: a new shot, not an echo
                starts.append(i)
            last = i
        for n, i in enumerate(starts):
            first = i * block + int(np.argmax(loud[i * block:(i + 1) * block] > env[i] * 0.3))
            end = starts[n + 1] * block - sr // 5 if n + 1 < len(starts) else len(x)
            shot = x[max(0, first - sr // 1000):min(end, first + int(2.6 * sr))].copy()
            if len(shot) < sr * 0.6:
                continue
            fade = min(len(shot) // 3, sr // 2)
            shot[-fade:] *= np.cos(np.linspace(0, np.pi / 2, fade)) ** 2
            found.append((shot / np.abs(shot).max(), sr))
    _takes[key] = found
    return found


def shot(table, kind, speed, seconds=None):
    """A take chosen at random, played at `speed` of its own (slower is bigger and deeper)."""
    pool = takes(table, kind)
    x, sr = pool[rng.integers(len(pool))]
    if seconds:
        x = x[: int(seconds * speed * sr)]
    n = max(16, int(len(x) / (sr * speed) * SR))
    y = resample(x, n)
    fade = min(n // 4, SR // 8)
    y[-fade:] *= np.linspace(1, 0, fade)
    return y / np.abs(y).max()


_files = {}


def clip(pattern, speed=1.0):
    """A recording of the sfx library whose path matches, chosen at random."""
    if pattern not in _files:
        _files[pattern] = sorted(SFX.glob(pattern))
        assert _files[pattern], "no recording: " + pattern
    path = _files[pattern][rng.integers(len(_files[pattern]))]
    x, sr = sf.read(path, always_2d=True)
    x = x[:, 0] - x[:, 0].mean()
    x = resample(x, max(16, int(len(x) / (sr * speed) * SR)))
    return x / (np.abs(x).max() + 1e-9)

# ---------------------------------------------------------------- shaping


def silence(seconds):
    return np.zeros(int(seconds * SR))


def put(dst, src, gain=1.0, at=0.0):
    i = int(at * SR)
    n = min(len(src), len(dst) - i)
    if n > 0:
        dst[i:i + n] += src[:n] * gain
    return dst


def noise(seconds, low, high):
    x = filt(rng.normal(size=int(seconds * SR)), SR, low, high)
    return x / (np.abs(x).max() + 1e-9)


def drive(x, amount):
    """Presses the peak down onto the body, as loud sound does to an ear and a microphone."""
    return np.tanh(x * amount) / np.tanh(amount)


def echoes(x, seconds, wet, dull, scatter=26, first=0.06):
    """The land's answer: scattered returns that thin out and lose their edge, not one repeating echo."""
    n = int(seconds * SR)
    ir = np.zeros(n)
    for _ in range(scatter):
        t = first + (seconds - first) * rng.random() ** 1.7
        ir[min(n - 1, int(t * SR))] += rng.choice([-1, 1]) * np.exp(-3.2 * t / seconds) * rng.uniform(0.4, 1)
    t = np.arange(n) / SR
    haze = filt(rng.normal(size=n), SR, 40, dull) * np.exp(-5.5 * t / seconds) * np.minimum(t / max(first, 0.01), 1)
    ir = ir / np.sqrt((ir ** 2).sum()) + 0.8 * haze / np.sqrt((haze ** 2).sum())
    back = filt(fftconvolve(x, ir), SR, None, dull)
    back = back / (np.abs(back).max() + 1e-9)
    y = np.zeros(len(back))
    y[: len(x)] = x
    return y + wet * back


def rumble(seconds, low, high, decay, attack=0.02):
    t = np.arange(int(seconds * SR)) / SR
    slow = np.interp(t, np.arange(0, seconds + 0.2, 0.11), rng.uniform(0.35, 1, len(np.arange(0, seconds + 0.2, 0.11))))
    return noise(seconds, low, high) * np.exp(-t / decay) * np.minimum(t / attack, 1) * slow


def thump(seconds, f0, f1, glide, decay):
    t = np.arange(int(seconds * SR)) / SR
    f = f1 + (f0 - f1) * np.exp(-t / glide)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / decay) * np.minimum(t / 0.003, 1)


def save(name, x, peak=0.93, rate=SR, low=38):
    x = filt(x, SR, low=low)
    x = x + 0.55 * filt(x, SR, 150, 1800, 1)                    # the body, which an ordinary speaker can carry
    x = drive(x / np.abs(x).max(), 2.0)
    limit = LONGEST.get(name.rsplit("_", 1)[0], 4.5)            # a voice is let go once the ear has lost it under the battle
    t = np.arange(len(x)) / SR
    loop = name.endswith("loop")
    if not loop:
        x = x * np.where(t < limit * 0.35, 1, np.exp(-(t - limit * 0.35) / (limit * 0.16)))
    e = np.abs(x)
    over = np.where(e > e.max() * 10 ** (-44 / 20))[0]
    if not loop:
        x = x[: over[-1] + 1]                                   # no silent tail holds a voice
        fade = min(len(x) // 3, int(0.12 * SR))
        x[-fade:] *= np.linspace(1, 0, fade)
        x[:44] *= np.linspace(0, 1, 44)
    if rate != SR:
        x = resample(x, int(len(x) * rate / SR))
    x = x / np.abs(x).max() * peak
    if loop and name != "front_loop":
        x *= min(1.0, 10 ** (-16 / 20) / x.std())               # engines all at one level: soundscape.gd's table sets the rest
    assert np.isfinite(x).all() and x.std() > 1e-4, name
    OUT.mkdir(exist_ok=True)
    with sf.SoundFile(OUT / (name + ".ogg"), "w", rate, 1, format="OGG", subtype="VORBIS") as f:
        for i in range(0, len(x), 8192):                        # (one long write overflows libsndfile's encoder)
            f.write(x[i:i + 8192])
    print("%-20s %.2f s" % (name, len(x) / rate))

# ---------------------------------------------------------------- guns


def round_of(kind, speed, body=0.45, bark=1.6, seconds=1.4, far=0.0):
    """One round heard from close by: the near microphone's crack over the middle one's body."""
    x = silence(seconds + 0.4)
    put(x, shot(NEAR, kind, speed * rng.uniform(0.97, 1.03), seconds))
    put(x, shot(MID, kind, speed * rng.uniform(0.94, 1.04), seconds), body, 0.004)
    if far:
        put(x, shot(FAR, kind, speed * rng.uniform(0.9, 1.0), seconds), far, 0.03)
    return drive(x, bark)


def burst(kinds, rounds, gap, speed, body=0.45, bark=1.6, tail=1.2, seconds=0.9, bolt=0.0):
    """Rounds fired one after another, every one another take, never exactly on the beat."""
    x = silence(rounds * gap + tail + 0.6)
    at = 0.0
    for i in range(rounds):
        put(x, round_of(kinds[rng.integers(len(kinds))], speed, body, bark, seconds), rng.uniform(0.78, 1.0), at)
        if bolt:                                              # the action: steel on steel between the shots
            put(x, filt(clip("100-CC0-wood-metal-SFX/metal_hit_0*.ogg", rng.uniform(1.1, 1.5)), SR, 900), bolt * rng.uniform(0.5, 1), at + gap * 0.45)
        at += gap * rng.uniform(0.93, 1.08)
    x = echoes(x, tail, 0.16, 1800)
    return drive(x / np.abs(x).max(), 1.5)


def gun(kind, speed, crack, seconds, sub, bark=2.2, roll=1.8, dull=900):
    """A cannon: a sharp muzzle crack, the slowed blast under it, the ground's thump, and the shot rolling away."""
    x = silence(seconds)
    put(x, shot(NEAR, kind, speed * 2.1), crack)
    put(x, shot(NEAR, "shotgun", speed * rng.uniform(0.95, 1.05)), 1.0)
    put(x, shot(MID, kind, speed * rng.uniform(0.9, 1.0)), 0.75, 0.008)
    put(x, shot(FAR, "bolt", speed * 0.8), 0.4, 0.05)
    put(x, thump(0.9, 120 * rng.uniform(0.9, 1.1), 46, 0.05, 0.1), sub * 0.4)
    x = drive(x / np.abs(x).max(), bark)
    x = echoes(x, roll, 0.24, dull, 30, 0.12)
    put(x, rumble(seconds, 48, 380, roll * 0.42, 0.08), 0.26, 0.05)
    return x


def far_shots(kinds, rounds, gap, speed, dull, seconds, wet=0.75):
    """From afar: the far microphones, no edge left, the shots running into their own echoes."""
    x = silence(rounds * gap + 1.6 / speed)
    at = 0.0
    for i in range(rounds):
        put(x, shot(FAR, kinds[rng.integers(len(kinds))], speed * rng.uniform(0.95, 1.05)), rng.uniform(0.65, 1.0), at)
        at += gap * rng.uniform(0.92, 1.1)
    x = filt(x, SR, 45, dull)
    x = echoes(x / np.abs(x).max(), seconds, wet, dull * 0.7, 34, 0.09)
    return drive(x / np.abs(x).max(), 1.8)

# ---------------------------------------------------------------- blasts


def blast(speed, seconds, crack, sub, roll, dull=700, grit=0.3, bark=2.6):
    """A burst of high explosive: the shock (a crack that clips the ear), the blast wind, the ground's blow, a long roll."""
    x = silence(seconds)
    put(x, shot(NEAR, rng.choice(["bolt", "ak"]), speed * 2.6), crack)
    for i in range(2):                                        # the front is never clean: it arrives in folds
        put(x, shot(NEAR, "shotgun", speed * rng.uniform(0.85, 1.15)), 0.9, i * rng.uniform(0.012, 0.04) / speed * 0.2)
    put(x, shot(MID, "bolt", speed * rng.uniform(0.7, 0.9)), 0.8, 0.02)
    put(x, clip("25-CC0-bang-sfx/bang_0[1-7].ogg", min(1.0, speed * 2.4)), 0.7, 0.004)
    put(x, thump(1.2, 105 * rng.uniform(0.85, 1.15), 40, 0.07, 0.08 + 0.012 / speed), sub * 0.4)
    x = drive(x / np.abs(x).max(), bark)
    t = np.arange(len(x)) / SR
    dirt = noise(seconds, 300, 5200) * np.exp(-t / (0.10 / speed * 0.35 + 0.06)) * np.minimum(t / 0.02, 1)
    x += dirt * grit
    x = echoes(x, roll, 0.3, dull, 36, 0.1)
    put(x, rumble(seconds, 45, 420, roll * 0.45, 0.12), 0.42, 0.06)
    return x


def shower(patterns, count, seconds, low, speeds=(0.7, 1.2), heavy=0.35):
    """What a blast threw up comes down: many small falls, thick at first, then the odd late piece."""
    x = silence(seconds + 1.0)
    for i in range(count):
        at = 0.05 + seconds * rng.random() ** 1.6
        y = clip(patterns[rng.integers(len(patterns))], rng.uniform(*speeds))
        y = filt(y, SR, low, rng.uniform(2200, 9000))
        put(x, y, rng.random() ** 2 * 0.9 + 0.1, at)
    put(x, rumble(seconds, 60, 420, seconds * 0.4, 0.15), heavy)
    return drive(x / np.abs(x).max(), 1.7)


def motor(seconds, rise, fall, low, high, crackle):
    """A rocket's motor: torn, crackling noise that swells, then dulls as it leaves."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    raw = rng.normal(size=n)
    y = np.zeros(n)
    for a in range(0, n, 2048):                              # the sound of it darkens piece by piece
        k = (a / n) ** 0.7
        w = np.hanning(4096)
        seg = np.zeros(4096)
        part = raw[a:a + 4096]
        seg[: len(part)] = part
        f = np.fft.rfft(seg)
        hz = np.fft.rfftfreq(4096, 1 / SR)
        top = high * (1 - k) + 420 * k
        f *= 1 / (1 + (hz / top) ** 3) * (hz / (hz + low))
        seg = np.fft.irfft(f) * w
        m = min(4096, n - a)
        y[a:a + m] += seg[:m]
    y /= np.abs(y).max()
    flutter = np.interp(t, np.arange(0, seconds + 0.1, 0.017), rng.uniform(0.45, 1, len(np.arange(0, seconds + 0.1, 0.017))))
    pops = np.zeros(n)
    hits = rng.integers(0, n, int(seconds * 260))
    pops[hits] = rng.exponential(1, len(hits))
    pops = filt(pops, SR, 180, 3800)
    pops /= np.abs(pops).max()
    env = np.minimum(t / rise, 1) * np.exp(-np.maximum(t - rise, 0) / fall)
    return drive((y * flutter + pops * crackle) * env, 1.8)


def launch(seconds, rise, fall, low, high, kick, speed, crackle=0.5):
    x = silence(seconds + 0.5)
    put(x, shot(NEAR, "shotgun", speed), kick)
    put(x, shot(MID, "shotgun", speed * 0.8), kick * 0.6, 0.01)
    put(x, motor(seconds, rise, fall, low, high, crackle), 0.85, 0.02)
    return echoes(x / np.abs(x).max(), 1.4, 0.2, 1100)


def ricochet():
    seconds = rng.uniform(0.7, 1.2)
    t = np.arange(int(seconds * SR)) / SR
    f = rng.uniform(1900, 3600) * np.exp(-t * rng.uniform(0.5, 1.3)) * (1 + 0.012 * np.sin(2 * np.pi * rng.uniform(16, 38) * t))
    p = 2 * np.pi * np.cumsum(f) / SR
    x = (np.sin(p) + 0.4 * np.sin(2.01 * p)) * np.exp(-t / 0.22) * np.minimum(t / 0.02, 1) * 0.35
    x += filt(rng.normal(size=len(t)), SR, 2500, 7000) * np.exp(-t / 0.18) * 0.05
    put(x, clip("100-CC0-wood-metal-SFX/metal_hit_0*.ogg", rng.uniform(1.0, 1.6)), 0.8)
    return x


def incoming():
    seconds = rng.uniform(0.62, 0.72)
    t = np.arange(int(seconds * SR)) / SR
    k = t / seconds
    f = rng.uniform(1500, 1900) * (1 - 0.55 * k ** 1.4)
    air = filt(rng.normal(size=len(t)), SR, 500, 3600)
    air /= np.abs(air).max()
    whistle = np.sin(2 * np.pi * np.cumsum(f * (1 + 0.01 * filt(rng.normal(size=len(t)), SR, None, 60) * 30)) / SR)
    return (whistle * 0.28 + air * 0.9) * (0.06 + k ** 2.4)


def drone():
    """A racing drone leaving: four small motors that never quite agree, spinning up and away."""
    seconds = 1.5
    t = np.arange(int(seconds * SR)) / SR
    x = np.zeros(len(t))
    for i in range(4):
        f = rng.uniform(215, 245) * (1 + 0.9 * np.minimum(t / 0.35, 1) ** 1.5 + 0.03 * np.sin(2 * np.pi * rng.uniform(3, 8) * t + i))
        p = 2 * np.pi * np.cumsum(f) / SR
        x += sum(np.sin(h * p + i) / h ** 0.8 for h in range(1, 10))
    x = x / np.abs(x).max() + 0.25 * noise(seconds, 900, 6000)
    return filt(x, SR, 180, 6500) * np.minimum(t / 0.05, 1) * np.exp(-np.maximum(t - 0.4, 0) / 0.4)


def struck():
    """A bullet in the earth: a dull slap and a spit of grit."""
    x = silence(0.5)
    put(x, filt(clip("kenney_impactsounds/Audio/impactSoft_*.ogg", rng.uniform(0.9, 1.4)), SR, 170), 0.9)
    put(x, clip("100-cc0-sfx-2/sfx100v2_stones_0*.ogg", rng.uniform(0.8, 1.3)), 0.45, 0.012)
    put(x, thump(0.12, 210, 110, 0.02, 0.02), 0.18)
    return x


def nuke():
    x = silence(15)
    put(x, blast(0.13, 6, 0.9, 1.0, 5.0, 420), 1.0)
    put(x, blast(0.075, 9, 0.2, 1.2, 7.0, 260), 1.0, 0.5)
    put(x, filt(clip("Micro Pack - Chairmat/Fake Thunder *.wav", 0.7), SR, 24, 300), 0.8, 1.2)
    put(x, rumble(14, 20, 90, 4.5, 1.2), 1.1, 0.4)
    return drive(x / np.abs(x).max(), 2.4)


def distant_front():
    """Half a minute of a front beyond the hills: guns, bursts and small arms at no fixed beat."""
    seconds = 36
    x = silence(seconds + 5)
    for i in range(20):
        put(x, filt(shot(FAR, "bolt", rng.uniform(0.09, 0.2)), SR, 30, rng.uniform(160, 420)), rng.uniform(0.25, 1), rng.uniform(0, seconds))
    for i in range(16):
        put(x, far_shots(["ak", "ar"], int(rng.integers(2, 9)), rng.uniform(0.07, 0.11), rng.uniform(0.7, 1), rng.uniform(500, 1100), 1.4),
            rng.uniform(0.06, 0.2), rng.uniform(0, seconds))
    x += 0.10 * filt(rng.normal(size=len(x)), SR, 28, 110)
    x = echoes(x / np.abs(x).max(), 2.6, 0.5, 420)
    n = int(seconds * SR)
    y = x[:n].copy()
    y[: len(x) - n] += x[n:2 * n]                            # its end runs on under its beginning
    return drive(y / np.abs(y).max(), 2.0)

# ---------------------------------------------------------------- engines


def wander(t, pace, low, high):
    """A value that drifts: engines hunt round their speed, and no two seconds of one are alike."""
    marks = np.arange(0, t[-1] + 2 * pace, pace)
    points = rng.uniform(low, high, len(marks))
    return np.interp(t, marks, points)


def wrap(x, seconds, over=1.5):
    """Joins the end to the beginning, so that a loop has no seam."""
    n, m = int(seconds * SR), int(over * SR)
    y = x[:n].copy()
    k = np.linspace(0, np.pi / 2, m)
    y[:m] = y[:m] * np.sin(k) + x[n:n + m] * np.cos(k)
    return y


def pistons(t, hz, cylinders, ring, rough):
    """An engine fires cylinder by cylinder; each has its own strength and rings the block and the exhaust."""
    beat = np.cumsum(hz) / SR * cylinders / 2
    n = np.floor(beat).astype(int)
    fires = np.where(np.diff(n) > 0)[0]
    own = rng.uniform(0.55, 1.0, cylinders)
    x = np.zeros(len(t))
    x[fires] = own[np.arange(len(fires)) % cylinders] * rng.uniform(1 - rough, 1 + rough, len(fires))
    k = np.arange(int(0.09 * SR)) / SR
    body = sum(a * np.sin(2 * np.pi * f * k + i) * np.exp(-k / d) for i, (f, a, d) in enumerate(ring))
    body += filt(rng.normal(size=len(k)), SR, 200, 2600) * np.exp(-k / 0.006) * 0.8
    x = fftconvolve(x, body)[: len(t)]
    return x / np.abs(x).max()


def engine(kind):
    seconds = {"heli_loop": 11.0}.get(kind, 14.0)
    t = np.arange(int((seconds + 1.6) * SR)) / SR
    if kind == "tank_loop":        # a heavy diesel, its fan, and the tracks: links over the sprocket, now and then a squeal
        hz = 13.5 * wander(t, 0.8, 0.94, 1.07)
        x = pistons(t, hz, 12, [(62, 1, 0.03), (118, 0.8, 0.02), (260, 0.35, 0.012)], 0.25)
        x += 0.16 * filt(rng.normal(size=len(t)), SR, 300, 1500) * wander(t, 0.4, 0.6, 1)
        at = 0.0
        while at < t[-1]:
            put(x, filt(clip("kenney_impactsounds/Audio/impactMetal_medium_*.ogg", rng.uniform(0.6, 0.9)), SR, 350, 4200), rng.uniform(0.05, 0.2), at)
            at += rng.uniform(0.085, 0.13)
        for _ in range(5):
            k = np.arange(int(rng.uniform(0.25, 0.6) * SR)) / SR
            f = rng.uniform(900, 1500) * (1 + 0.05 * np.sin(2 * np.pi * rng.uniform(5, 9) * k))
            put(x, np.sin(2 * np.pi * np.cumsum(f) / SR) * np.hanning(len(k)), 0.05, rng.uniform(0, seconds))
    elif kind == "engine_loop":    # a lorry's or a jeep's diesel, with tyres on the ground
        hz = 21 * wander(t, 0.9, 0.93, 1.07)
        x = pistons(t, hz, 6, [(84, 1, 0.024), (170, 0.7, 0.014), (430, 0.35, 0.007)], 0.2)
        x += 0.14 * filt(rng.normal(size=len(t)), SR, 180, 2400) * wander(t, 0.25, 0.4, 1)
    elif kind == "ship_loop":      # slow marine diesels far down in the hull, and the wash along it
        hz = 6.5 * wander(t, 1.6, 0.97, 1.03)
        x = 0.8 * pistons(t, hz, 12, [(48, 1, 0.05), (96, 0.8, 0.035), (150, 0.4, 0.02)], 0.15)
        wash = filt(rng.normal(size=len(t)), SR, 250, 3200)
        x += 0.13 * wash * wander(t, 0.9, 0.2, 1) ** 1.6
    elif kind == "heli_loop":      # blades: each beat slaps the air, the slap comes and goes with the wind; turbine above
        rate = 10.5 * wander(t, 1.2, 0.985, 1.015)
        phase = np.cumsum(rate) / SR
        slap = np.exp(-((phase % 1) / 0.11)) * wander(t, 0.7, 0.55, 1)
        x = slap * filt(rng.normal(size=len(t)), SR, 60, 900) * 1.2 + np.sin(2 * np.pi * phase * 2) * 0.25 * slap
        x += 0.35 * filt(rng.normal(size=len(t)), SR, 120, 1600) * (0.6 + 0.4 * np.sin(2 * np.pi * phase))
        whine = 2 * np.pi * np.cumsum(1850 * wander(t, 2.0, 0.995, 1.005)) / SR
        x += 0.045 * np.sin(whine) + 0.02 * np.sin(1.51 * whine)
    else:                          # a jet: torn air, broad and deep, with a thin whine from the compressor
        raw = rng.normal(size=len(t))
        x = 1.0 * filt(raw, SR, 70, 700) * wander(t, 0.13, 0.5, 1) + 0.5 * filt(raw, SR, 500, 4500) * wander(t, 0.07, 0.4, 1)
        whine = 2 * np.pi * np.cumsum(2900 * wander(t, 1.8, 0.99, 1.01)) / SR
        x += 0.05 * np.sin(whine)
    x = wrap(x / np.abs(x).max(), seconds)
    return drive(x / np.abs(x).max(), 1.6)

# ---------------------------------------------------------------- the list

# Seconds at which a sound has faded away, where that is not 4.5.
LONGEST = {"nuke_blast": 16, "blast_huge": 7.5, "blast_large": 5.5, "blast_small": 2.4, "far_blast_big": 8, "far_blast": 5.5, "far_artillery": 6,
           "far_cannon": 5, "far_small": 3, "far_mg": 3.2, "rifle": 2.2, "carbine": 2.2, "mg_burst": 2.6, "impact": 0.6, "autocannon": 3.2, "flak": 3}

METAL = ["100-CC0-wood-metal-SFX/metal_sheet_0*.ogg", "100-CC0-wood-metal-SFX/metal_falling_0*.ogg", "100-CC0-wood-metal-SFX/metal_hit_0*.ogg",
         "100-CC0-wood-metal-SFX/metal_slam_01.ogg", "kenney_impactsounds/Audio/impactPlate_heavy_*.ogg", "100-cc0-sfx-2/sfx100v2_metal_0*.ogg"]
STONE = ["100-cc0-sfx-2/sfx100v2_stones_0*.ogg", "kenney_impactsounds/Audio/impactMining_*.ogg", "kenney_impactsounds/Audio/impactGeneric_light_*.ogg"]
WOOD = ["100-CC0-wood-metal-SFX/wood_falling_0*.ogg", "100-CC0-wood-metal-SFX/wood_breaking_0*.ogg", "100-CC0-wood-metal-SFX/wood_cracking_0*.ogg"]
GLASS = ["100-CC0-SFX/glass_0*.ogg", "100-cc0-sfx-2/sfx100v2_glass_0*.ogg", "kenney_impactsounds/Audio/impactGlass_heavy_*.ogg"]
EARTH = ["100-cc0-sfx-2/sfx100v2_stones_0*.ogg", "kenney_impactsounds/Audio/impactSoft_*.ogg", "kenney_impactsounds/Audio/footstep_grass_*.ogg"]
u = lambda a, b: rng.uniform(a, b)

# name: (variants, recipe, sample rate)
SOUNDS = {
    # Close by. The number of rounds and their gap are those of Ordnance.GUNS.
    "rifle": (7, lambda: burst(["ak"], 3, 0.088, u(0.97, 1.04)), SR),
    "carbine": (6, lambda: burst(["ar"], 4, 0.072, u(0.98, 1.06), 0.4), SR),
    "sniper": (5, lambda: echoes(round_of("bolt", u(0.84, 0.94), 0.55, 1.9, 1.8, 0.3), 2.4, 0.3, 1500), SR),
    "mg_burst": (6, lambda: burst(["ak", "bolt"], 6, 0.066, u(0.84, 0.9), 0.4, 1.8, 1.3, 0.7, 0.05), SR),
    "heavy_mg": (6, lambda: burst(["bolt", "shotgun"], 5, 0.077, u(0.56, 0.62), 0.5, 2.0, 1.5, 0.8, 0.07), SR),
    "autocannon": (6, lambda: burst(["shotgun", "bolt"], 5, 0.11, u(0.4, 0.46), 0.5, 2.3, 1.8, 1.0, 0.1), SR),
    "flak": (5, lambda: burst(["shotgun", "bolt"], 10, 0.046, u(0.54, 0.6), 0.35, 2.0, 1.6, 0.6, 0.06), SR),
    "cannon": (7, lambda: gun("bolt", u(0.27, 0.32), 0.75, 3.2, 0.7), SR),
    "naval_gun": (5, lambda: gun("bolt", u(0.2, 0.24), 0.5, 4.0, 0.9, 2.4, 2.6, 700), SR),
    "naval_fast": (4, lambda: burst(["shotgun"], 3, 0.24, u(0.33, 0.38), 0.6, 2.4, 2.0, 1.2, 0.05), SR),
    "artillery_fire": (6, lambda: gun("shotgun", u(0.18, 0.22), 0.3, 4.2, 1.0, 2.2, 3.0, 520), SR),
    "mortar_fire": (5, lambda: echoes(put(filt(shot(NEAR, "shotgun", u(0.42, 0.5), 0.8), SR, 60, 620),
                                          thump(0.4, u(150, 185), 92, 0.05, 0.07), 0.8), 1.0, 0.2, 700), SR),
    "railgun": (4, lambda: gun("ar", u(0.3, 0.36), 1.0, 2.8, 0.5) + 0.0, SR),
    "rocket_launch": (6, lambda: launch(u(1.3, 1.6), 0.05, 0.36, 260, 5200, 0.6, u(0.5, 0.65)), SR),
    "missile_launch": (6, lambda: launch(u(2.6, 3.2), 0.14, 0.8, 90, 3600, 0.75, u(0.26, 0.34), 0.7), SR),
    "torpedo_launch": (3, lambda: filt(put(launch(1.3, 0.08, 0.3, 80, 900, 0.7, 0.4, 0.2), rumble(1.4, 90, 700, 0.5, 0.05), 0.5), SR, None, 900), SR),
    "fpv_launch": (3, drone, SR),
    "incoming": (4, incoming, SR),
    "ricochet": (6, ricochet, SR),
    "impact": (8, struck, SR),
    "impact_metal": (6, lambda: echoes(put(filt(clip("100-CC0-wood-metal-SFX/metal_hit_0*.ogg", u(0.9, 1.4)), SR, 500),
                                           filt(clip("kenney_impactsounds/Audio/impactMetal_light_*.ogg", u(0.9, 1.3)), SR, 700), 0.6, 0.006), 0.4, 0.12, 3000), SR),
    # Bursts by size: a grenade or small shell, a tank's shell, a bomb or heavy shell, a magazine going up.
    "blast_small": (7, lambda: blast(u(0.46, 0.58), 1.8, 0.9, 0.35, 1.1, 1300, 0.3, 2.2), SR),
    "blast_medium": (8, lambda: blast(u(0.27, 0.34), 3.0, 0.75, 0.6, 1.9, 850, 0.32), SR),
    "blast_large": (6, lambda: blast(u(0.17, 0.21), 4.4, 0.6, 0.9, 3.0, 600, 0.34), SR),
    "blast_huge": (4, lambda: blast(u(0.1, 0.125), 6.5, 0.45, 1.1, 4.6, 430, 0.36, 3.0), SR),
    "blast_water": (4, lambda: put(filt(blast(u(0.2, 0.26), 3.2, 0.25, 1.0, 1.8, 420, 0.1), SR, None, 1100),
                                   noise(2.6, 500, 6500) * np.hanning(int(2.6 * SR)) ** 1.5, 0.34, 0.12), SR),
    "nuke_blast": (2, nuke, 32000),
    # What comes down afterwards.
    "debris_earth": (5, lambda: shower(EARTH, 46, u(1.0, 1.5), 150), 32000),
    "debris_metal": (5, lambda: shower(METAL, 20, u(1.1, 1.7), 160, (0.55, 1.0), 0.2), 32000),
    "debris_rubble": (5, lambda: shower(STONE + WOOD, 60, u(1.8, 2.6), 90, (0.4, 0.9), 0.7), 32000),
    "debris_glass": (4, lambda: shower(GLASS, 16, u(0.8, 1.3), 500, (0.8, 1.2), 0.1), 32000),
    # The same from afar.
    "far_small": (7, lambda: far_shots(["ak", "ar"], int(rng.integers(3, 6)), 0.09, u(0.88, 1.0), 1500, 1.8), 22050),
    "far_sniper": (4, lambda: far_shots(["bolt"], 1, 0.1, u(0.8, 0.9), 1300, 2.4), 22050),
    "far_mg": (6, lambda: far_shots(["ak", "bolt"], int(rng.integers(5, 9)), 0.07, u(0.75, 0.85), 1100, 1.9), 22050),
    "far_auto": (5, lambda: far_shots(["bolt", "shotgun"], 5, 0.11, u(0.38, 0.46), 700, 2.2), 22050),
    "far_cannon": (7, lambda: far_shots(["bolt", "shotgun"], 1, 0.1, u(0.23, 0.32), 420, 3.0, 0.9), 22050),
    "far_artillery": (6, lambda: far_shots(["bolt", "shotgun"], 1, 0.1, u(0.13, 0.18), 260, 3.8, 1.0), 22050),
    "far_launch": (4, lambda: filt(launch(u(2.4, 3.0), 0.3, 0.8, 60, 900, 0.5, 0.25, 0.3), SR, 40, 700), 22050),
    "far_blast": (8, lambda: put(far_shots(["shotgun", "bolt"], 1, 0.1, u(0.15, 0.23), 340, 3.4, 1.0), rumble(3.2, 28, 170, 0.9, 0.05), 0.45), 22050),
    "far_blast_big": (5, lambda: put(far_shots(["shotgun", "bolt"], 1, 0.1, u(0.08, 0.11), 210, 5.0, 1.1), rumble(5.5, 24, 110, 1.6, 0.1), 0.6), 22050),
}

if __name__ == "__main__":
    for name, (count, recipe, rate) in SOUNDS.items():
        if ONLY and not any(name.startswith(o) for o in ONLY):
            continue
        for i in range(count):
            rng = np.random.default_rng(zlib.crc32(("%s %d" % (name, i)).encode()))
            save("%s_%d" % (name, i), recipe(), rate=rate)
    for name in ("tank_loop", "engine_loop", "ship_loop", "heli_loop", "jet_loop"):
        if not ONLY or name in ONLY:
            rng = np.random.default_rng(zlib.crc32(name.encode()))
            save(name, engine(name), 0.8, 32000)
    if not ONLY or "front" in ONLY:
        rng = np.random.default_rng(77)
        save("front_loop", distant_front(), 0.8, 22050)
