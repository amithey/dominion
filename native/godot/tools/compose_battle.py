"""Builds DOMINION's battle sounds (audio/battle/*.ogg) out of real recordings, all of them CC0 (public domain).

    python3 tools/compose_battle.py <firearm library> <sfx library> <usc library> [name ...]

firearm library: github.com/buddingmonkey/FreeFirearmsSFXLibrary (Ben Jaszczak's Free Firearm Sound Library, CC0)
sfx library:     github.com/Robj1925/free-sfx-library, folder sounds/lavender-cc0-sounds (rubberduck, Kenney, Ben Burnes; CC0)
usc library:     archive.org, the USC Optical Sound Effects Library (CC0), its .wav files in one folder for each of these items:
                 Red_Library_Explosions, Red_Library_Guns_Artillery, SSE_Library_EXPLOSIONS, SSE_Library_GUNS
Ordinary speakers give little below 100 Hz, so the weight of a blast is kept between 100 and 400 Hz, not in a sub-bass hum.
Needs numpy, scipy and soundfile. With names, only the sounds that begin with them are built again.

How a sound is made. Explosions, cannon, howitzers, mortars and naval guns are single events cut out of real recordings of
those very things (REAL below), one recording to a variant. They were made on film, which kept nothing above 5 kHz or under
90 Hz and pressed the peak flat; `real` gives those back and otherwise leaves them alone. Rifles and machine guns are takes
of real ones, near, middle and far microphones together. What is heard from afar is another recording again, dulled by the
air; it is not the near sound turned down. scripts/battle_sounds.gd plays them.
"""
import sys
import zlib
from pathlib import Path
import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt, fftconvolve, resample

SR = 44100
OUT = Path(__file__).resolve().parents[1] / "audio" / "battle"
GUNS, SFX, USC = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
ONLY = sys.argv[4:]
rng = np.random.default_rng(1)
variant = 0                  # which take of its sound is being made: each has a recording of its own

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


# Single events in the USC recordings: (file, start, length in seconds). No voices, and nothing else begins within them.
REAL = {
    "small": [("EXPLReal_Grenade explodes_CHS", 0, 3.5), ("EXPLReal_Hand grenade; 3", 0.7, 0.85), ("EXPLReal_Hand grenade; 3", 1.55, 1.7),
              ("EXPLReal_2 small muffled", 0, 2.2), ("R29-59", 0.1, 1.7), ("R29-59", 1.8, 1.65), ("R29-59", 4.4, 2.0), ("R11-53", 2.0, 2.3),
              ("EXPLReal_Explosion with falling", 0, 2.6)],
    "medium": [("R30-06", 3.0, 5), ("R30-06", 9.6, 5), ("R30-06", 24.5, 4.2), ("R30-07", 4.0, 2.4), ("R30-07", 6.3, 4), ("R30-07", 12.4, 5),
               ("EXPLReal_Heavy explosions; 2", 0, 4.8), ("EXPLReal_Heavy explosions; 2", 5.1, 5), ("EXPLReal_Single heavy explosions 1", 0, 4.2),
               ("EXPLReal_Single heavy explosions 2", 0, 4.4), ("EXPLReal_Heavy sharp", 0, 3.2), ("R09-47", 0.4, 5.5), ("R09-47", 6.6, 5.5),
               ("EXPLReal_Dynamite", 0, 5.4), ("EXPLReal_Explosion; bomb or shell", 0, 6)],
    "large": [("EXPLReal_Several large", 21.6, 9), ("EXPLReal_Several large", 31.0, 6.8), ("EXPLReal_Several large", 38.1, 8.4),
              ("EXPLReal_Several large", 46.8, 9), ("EXPLReal_Large explosion with debris", 0, 9), ("EXPLReal_Land explosion", 0, 7.8),
              ("R30-07", 19.8, 8), ("R09-53", 0.1, 6), ("EXPLReal_Heavy explosion with reverb", 0.2, 6.4)],
    "huge": [("EXPLReal_Violent explosion", 0.4, 11), ("EXPLReal_Violent explosion", 12.5, 6.8), ("R09-48", 1.0, 6), ("R30-07", 39.9, 8), ("R11-55", 0.9, 8)],
    "water": [("EXPLReal_Underwater explosions", 0, 4.8), ("EXPLReal_Underwater explosions", 6.6, 5.4), ("EXPLReal_Underwater explosions", 12.0, 5.4),
              ("EXPLReal_Depth charge", 0.4, 5), ("EXPLReal_Depth charge", 12.1, 6), ("EXPLReal_Depth charge", 24.9, 6)],
    "cannon": [("R12-37", 6.1, 3.3), ("R12-37", 9.5, 2.9), ("R12-37", 13.5, 2.9), ("GUNArtl_squad firing 37mm", 3.2, 2.6), ("R12-07", 0.5, 2.5),
               ("R12-07", 5.8, 2.9), ("R12-07", 8.8, 1.9), ("GUNCano_Cannon shot", 0, 4.6)],
    "naval": [("GUNCano_6 inch", 0.2, 5.6), ("GUNCano_8 inch", 12.8, 6.8), ("GUNCano_8 inch", 0.2, 6.4), ("GUNCano_8? gun", 0, 7.5), ("GUNCano_Big cannon", 0.1, 4.6)],
    "howitzer": [("R12-36", 8.1, 5.3), ("R12-36", 13.4, 3.5), ("R12-36", 17.0, 3.7), ("R12-38", 1.1, 4.2), ("R12-38", 5.3, 4.2), ("R12-39", 11.4, 1.9)],
    "mortar": [("GUNArtl_Mortar Fire; long", 0.4, 3.0), ("GUNArtl_Mortar fire_", 0.9, 2.6), ("GUNArtl_Mortar fire_", 4.4, 3.6),
               ("GUNArtl_Mortar fire_", 10.2, 4.2), ("GUNArtl_Mortar fire_", 18.0, 4.2)],
    "rocket": [("GUNArtl_Bazooka shooting", 1.2, 2.6), ("GUNArtl_Bazooka shooting", 6.0, 2.6), ("GUNArtl_Bazooka shooting", 10.8, 2.6),
               ("GUNArtl_Bazooka shooting", 15.7, 2.6), ("GUNArtl_Bazooka shot_", 0, 4.6)],
    "distant": [("GUNCano_Distant cannon", 3.2, 3.5), ("GUNCano_Distant cannon", 15.7, 3.5), ("GUNCano_Distant cannon", 19.3, 4.0),
                ("GUNCano_Distant cannon", 23.4, 5.0), ("GUNCano_Distant cannon", 28.7, 4.8), ("EXPLReal_Medium distant", 0, 6.2)],
    "atom": [("EXPLReal_Atomic bomb explosion then", 0, 14.5), ("EXPLReal_Atomic bomb_CHS", 0.3, 24)],
}


def event(group, n):
    """The n-th recording of a kind of event, from its first crack on."""
    name, start, seconds = REAL[group][n % len(REAL[group])]
    found = [f for f in USC.glob("*/*.wav") if f.name.startswith(name)]
    assert len(found) == 1, (name, found)
    x, sr = sf.read(found[0], always_2d=True)
    x = filt(x[int(start * sr):int((start + seconds) * sr), 0], sr, low=30)
    loud = np.abs(x[: int(1.2 * sr)])
    first = int(np.argmax(loud > loud.max() * 0.3))
    x = x[max(0, first - sr // 500):]
    return x / np.abs(x).max(), sr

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


def press(x, ratio=3.0, floor=-34.0, release=0.09):
    """A compressor: what follows the crack is lifted towards it by turning the level, so the wave itself stays as it was
    recorded. A gunshot's peak is over in a millisecond; without this only a click is heard, not the shot."""
    x = x / np.abs(x).max()
    block = 44
    n = len(x) // block + 1
    peaks = np.abs(np.pad(x, (0, n * block - len(x)))).reshape(n, block).max(1)
    fall = np.exp(-block / SR / release)
    level = 0.0
    env = np.empty(n)
    for i, v in enumerate(peaks):
        level = max(v, level * fall)
        env[i] = level
    env = np.maximum(env, 10 ** (floor / 20))
    gain = np.interp(np.arange(len(x)), np.arange(n) * block, env ** (1 / ratio - 1))
    y = x * gain
    return y / np.abs(y).max()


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
    if not name.startswith(AS_RECORDED):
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


def round_of(kind, speed, near=0.55, far=0.25, seconds=2.4):
    """One round as it was recorded: the crack from the near microphone, the shot and the land's own answer from the middle
    and far ones. No echo is added: the takes were made outdoors and have a real one."""
    x = silence(seconds + 0.3)
    put(x, shot(MID, kind, speed * rng.uniform(0.98, 1.02), seconds), 1.0)
    put(x, shot(NEAR, kind, speed * rng.uniform(0.98, 1.02), seconds), near)
    put(x, shot(FAR, kind if kind in FAR else "bolt", speed * rng.uniform(0.94, 1.0), seconds), far, 0.018)
    return x / np.abs(x).max()


def burst(kinds, rounds, gap, speed, near=0.55, far=0.25, ratio=2.6, bolt=0.0):
    """Rounds fired one after another, every one another take of the same gun, never exactly on the beat."""
    kind = kinds[rng.integers(len(kinds))]
    x = silence(rounds * gap + 2.8)
    at = 0.0
    for i in range(rounds):
        put(x, round_of(kind, speed * rng.uniform(0.985, 1.015), near, far), rng.uniform(0.8, 1.0), at)
        if bolt:                                              # the action: steel on steel between the shots
            put(x, filt(clip("100-CC0-wood-metal-SFX/metal_hit_0*.ogg", rng.uniform(1.1, 1.5)), SR, 900), bolt * rng.uniform(0.5, 1), at + gap * 0.45)
        at += gap * rng.uniform(0.94, 1.06)
    return press(x, ratio)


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

# ---------------------------------------------------------------- the real thing


def level_of(x, release=0.02):
    """How loud it is from moment to moment."""
    k = np.exp(-np.arange(int(release * 5 * SR)) / SR / release)
    return np.sqrt(np.maximum(fftconvolve(x ** 2, k / k.sum())[: len(x)], 0))


def real(group, speed=1.0, settle=0.9, crack=0.35, air=0.3, depth=0.4):
    """A recording of the thing itself. The film pressed its first second flat, so its fall is restored (`settle`: seconds in
    which it loses 8.7 dB once the shock is past). What the film could not hold is laid back along the recording's own loudness:
    the air above 4 kHz, the ground under 90 Hz, and the shock's edge, a real crack from a near microphone."""
    global variant
    x, sr = event(group, variant)
    x = resample(x, int(len(x) / (sr * speed) * SR))
    t = np.arange(len(x)) / SR
    hush = level_of(x, 0.05)
    x = x * np.clip(hush / (hush.max() * 0.012), 0, 1) ** 1.5       # the film's own hiss, once the sound has sunk into it
    x = x * np.exp(-np.maximum(t - 0.07, 0) / settle)
    top, floor = level_of(filt(x, SR, 1200, 4000)), level_of(filt(x, SR, 70, 220), 0.05)
    hiss = filt(rng.normal(size=len(x)), SR, 3600, 11000)
    ground = filt(rng.normal(size=len(x)), SR, 42, 95)
    y = x + air * 1.6 * hiss / hiss.std() * top + depth * ground / ground.std() * floor
    y = y / np.abs(y).max()
    edge = shot(NEAR, "bolt" if speed > 0.9 else "shotgun", max(0.5, speed * 0.8), 0.5)
    put(y, filt(edge, SR, 700), crack)
    return y / np.abs(y).max()


def afar(group, speed, dull, roll, wet=0.35):
    """The same from kilometres off: the air has taken the edge, and the land goes on answering."""
    x, sr = event(group, variant)
    x = resample(x, int(len(x) / (sr * speed) * SR))
    t = np.arange(len(x)) / SR
    x = filt(x, SR, 45, dull) * np.exp(-np.maximum(t - 0.3, 0) / (roll * 0.6)) * np.minimum(t / 0.012, 1)
    low = filt(rng.normal(size=len(x)), SR, 42, 100)
    x = x + 0.45 * low / low.std() * level_of(x, 0.08)
    return echoes(x / np.abs(x).max(), roll, wet, dull * 0.8, 34, 0.12)

# ---------------------------------------------------------------- blasts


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
    put(x, real("rocket", speed, 0.35, 0.2), kick)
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
    x = silence(16)
    put(x, real("huge", 0.62, 3.0, 0.5), 1.0)
    y = real("atom", 0.8, 9.0, 0.0, 0.1, 0.9)
    put(x, y * np.minimum(np.arange(len(y)) / SR / 0.8, 1), 0.9, 0.25)
    put(x, filt(clip("Micro Pack - Chairmat/Fake Thunder *.wav", 0.7), SR, 24, 300), 0.35, 1.6)
    return drive(x / np.abs(x).max(), 1.5)


def distant_front():
    """Half a minute of a front beyond the hills: guns, bursts and small arms at no fixed beat."""
    seconds = 36
    x = silence(seconds + 5)
    global variant
    for i in range(22):
        variant = i
        put(x, afar(("distant", "howitzer", "medium")[i % 3], rng.uniform(0.7, 0.95), rng.uniform(220, 480), 2.6), rng.uniform(0.2, 1), rng.uniform(0, seconds))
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

AS_RECORDED = ("rifle", "carbine", "sniper", "mg_burst", "heavy_mg", "autocannon", "flak", "naval_fast", "cannon", "naval_gun",
               "artillery_fire", "mortar_fire", "railgun", "blast_", "far_cannon", "far_artillery", "far_blast")
# Seconds at which a sound has faded away, where that is not 4.5.
LONGEST = {"nuke_blast": 16, "blast_huge": 7.5, "blast_large": 5.5, "blast_small": 2.4, "far_blast_big": 8, "far_blast": 5.5, "far_artillery": 6,
           "far_cannon": 5, "far_small": 3, "far_mg": 3.2, "rifle": 3, "carbine": 3, "mg_burst": 3.4, "heavy_mg": 3.6, "sniper": 3.4, "impact": 0.6, "autocannon": 4, "flak": 3.4}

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
    "rifle": (7, lambda: burst(["ak"], 3, 0.088, u(0.98, 1.03)), SR),
    "carbine": (6, lambda: burst(["ar"], 4, 0.072, u(0.98, 1.04)), SR),
    "sniper": (5, lambda: press(round_of("bolt", u(0.94, 1.0), 0.6, 0.4), 3.0), SR),
    "mg_burst": (6, lambda: burst(["ak", "bolt"], 6, 0.066, u(0.88, 0.95), 0.5, 0.25, 2.8, 0.03), SR),
    "heavy_mg": (6, lambda: burst(["bolt"], 5, 0.077, u(0.68, 0.75), 0.6, 0.3, 3.0, 0.04), SR),
    "autocannon": (6, lambda: burst(["bolt", "shotgun"], 5, 0.11, u(0.5, 0.57), 0.6, 0.35, 3.2, 0.05), SR),
    "flak": (5, lambda: burst(["bolt"], 10, 0.046, u(0.62, 0.7), 0.5, 0.2, 2.6, 0.03), SR),
    "cannon": (8, lambda: real("cannon", u(0.88, 0.96), 0.55, 0.5), SR),
    "naval_gun": (5, lambda: real("naval", u(0.84, 0.92), 1.1, 0.4, 0.3, 0.55), SR),
    "naval_fast": (4, lambda: burst(["bolt", "shotgun"], 3, 0.24, u(0.4, 0.46), 0.6, 0.4, 3.2), SR),
    "artillery_fire": (6, lambda: real("howitzer", u(0.84, 0.92), 0.85, 0.35, 0.28, 0.55), SR),
    "mortar_fire": (5, lambda: real("mortar", u(0.96, 1.04), 0.4, 0.12, 0.2, 0.4), SR),
    "railgun": (4, lambda: real("cannon", u(1.1, 1.2), 0.45, 1.0, 0.6), SR),
    "rocket_launch": (6, lambda: launch(u(1.3, 1.6), 0.05, 0.36, 260, 5200, 0.9, u(1.0, 1.1)), SR),
    "missile_launch": (6, lambda: launch(u(2.6, 3.2), 0.14, 0.8, 90, 3600, 0.9, u(0.75, 0.85), 0.7), SR),
    "torpedo_launch": (3, lambda: filt(put(launch(1.3, 0.08, 0.3, 80, 900, 0.7, 0.9, 0.2), rumble(1.4, 90, 700, 0.5, 0.05), 0.5), SR, None, 900), SR),
    "fpv_launch": (3, drone, SR),
    "incoming": (4, incoming, SR),
    "ricochet": (6, ricochet, SR),
    "impact": (8, struck, SR),
    "impact_metal": (6, lambda: echoes(put(filt(clip("100-CC0-wood-metal-SFX/metal_hit_0*.ogg", u(0.9, 1.4)), SR, 500),
                                           filt(clip("kenney_impactsounds/Audio/impactMetal_light_*.ogg", u(0.9, 1.3)), SR, 700), 0.6, 0.006), 0.4, 0.12, 3000), SR),
    # Bursts by size: a grenade or small shell, a tank's shell, a bomb or heavy shell, a magazine going up.
    "blast_small": (9, lambda: real("small", u(0.96, 1.06), 0.45, 0.5), SR),
    "blast_medium": (12, lambda: real("medium", u(0.9, 1.0), 0.85, 0.45), SR),
    "blast_large": (9, lambda: real("large", u(0.8, 0.9), 1.5, 0.4, 0.32, 0.55), SR),
    "blast_huge": (5, lambda: real("huge", u(0.7, 0.78), 2.4, 0.4, 0.34, 0.65), SR),
    "blast_water": (6, lambda: real("water", u(0.86, 0.96), 1.1, 0.1, 0.5, 0.55), SR),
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
    "far_cannon": (7, lambda: afar("cannon", u(0.84, 0.94), 700, 2.4), 22050),
    "far_artillery": (6, lambda: afar("howitzer", u(0.78, 0.88), 480, 3.2), 22050),
    "far_launch": (4, lambda: filt(launch(u(2.4, 3.0), 0.3, 0.8, 60, 900, 0.6, 0.75, 0.3), SR, 40, 700), 22050),
    "far_blast": (8, lambda: afar(("distant", "medium")[variant % 2], u(0.8, 0.95), 560, 3.0), 22050),
    "far_blast_big": (5, lambda: afar("large", u(0.66, 0.76), 380, 4.6, 0.45), 22050),
}

if __name__ == "__main__":
    for name, (count, recipe, rate) in SOUNDS.items():
        if ONLY and not any(name.startswith(o) for o in ONLY):
            continue
        for i in range(count):
            variant = i
            rng = np.random.default_rng(zlib.crc32(("%s %d" % (name, i)).encode()))
            save("%s_%d" % (name, i), recipe(), rate=rate)
    for name in ():   # engines are real recordings since 2027-01: tools/compose_places.py
        if not ONLY or name in ONLY:
            rng = np.random.default_rng(zlib.crc32(name.encode()))
            save(name, engine(name), 0.8, 32000)
    if not ONLY or "front" in ONLY:
        rng = np.random.default_rng(77)
        save("front_loop", distant_front(), 0.8, 22050)
