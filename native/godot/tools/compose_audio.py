"""Rebuild DOMINION's original sound bank. Python 3, numpy and scipy."""
from pathlib import Path
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

out = Path(__file__).resolve().parents[1] / "audio" / "atlas"
out.mkdir(exist_ok=True)
rng = np.random.default_rng(718)
sr = 24000
tau = 2*np.pi


def clock(seconds):
    return np.arange(round(seconds*sr))/sr


def osc(t, hz):
    return np.sin(tau*t*hz)


def noise(t, low, high):
    x = sosfilt(butter(3, [low, high], fs=sr, btype='bandpass', output='sos'),
                rng.normal(size=len(t)))
    return x/x.std()


def render(name, x, loop=False):
    if loop:
        n = min(len(x)//6, sr//3)
        f = np.linspace(0, 1, n)
        if x.ndim == 2:
            f = f[:, None]
        x[-n:] = x[-n:]*(1-f) + x[:n]*f
        x = x[n:]
    else:
        x[:72] *= np.linspace(0, 1, 72)
        x[-240:] *= np.linspace(1, 0, 240)
    assert np.isfinite(x).all() and x.std() > 1e-5
    wavfile.write(out / (name+'.wav'), sr, np.int16(x*(23500/np.abs(x).max())))


def strike(x, start, wave, gain=1):
    i = round(start*sr)
    end = min(len(x), i+len(wave))
    x[i:end] += gain*wave[:end-i]


# Short glass, wood and relay motifs. Frequencies in MIDI notes.
motifs = dict(hover=[81], click=[69, 76], denied=[53, 48], ready=[62, 69, 74],
              alert=[76, 75, 76], trade=[66, 71, 78], accord=[57, 64, 69, 73],
              science=[74, 81, 85, 90], news=[59, 66], site=[50, 57],
              foot=[62, 66], vehicle=[45, 52], tank=[38, 45], ship=[47, 54],
              jet=[69, 81], heli=[57, 62], drone=[78, 85], sub=[42, 54],
              robot=[71, 74], prop=[64, 71], load=[50, 55], unload=[55, 50],
              start=[50, 54, 57], pause=[64, 57], resume=[57, 64],
              victory=[50, 57, 66, 69, 74, 81], loss=[59, 54, 50, 47])
for name, notes in motifs.items():
    short = name in ('hover', 'click')
    dt = .019 if short else .15 if name in ('victory', 'loss') else .075
    t = clock(.085 if short else dt*5+.18)
    for v in range(3):
        x = np.zeros_like(clock(len(notes)*dt+t[-1]))
        for j, note in enumerate(notes):
            hz = 440*2**((note-69)/12)*rng.uniform(.994, 1.006)
            tone = osc(t,hz)+.27*osc(t,hz*2.003)+.11*osc(t,hz*3.98)
            bell = tone*np.exp(-t*6/t[-1]) + .23*noise(t, 650, 5200)*np.exp(-t*145)
            strike(x, j*dt, bell*(1-np.exp(-t*620)), rng.uniform(.78, 1))
        render(f'{name}_{v}', x)

# Moving sources and places.
for name, hz, pulse, high in [('drone', 214, 33, 2100), ('robot', 131, 7, 1750),
                              ('sub', 43, 4, 420), ('prop', 83, 18, 1350),
                              ('works', 51, 2, 1850), ('grid', 50, .75, 760),
                              ('harbor', 63, .33, 940)]:
    t = clock(5.33)
    phase = hz*t+.072*osc(t,1.2)+.05*osc(t,3.51)
    x = sum(osc(phase,k)/k for k in (1,2,3,5,7)) + .55*noise(t, 58, high)
    x *= .66+.22*osc(t,pulse)+.12*osc(t,pulse*.49)
    if name == 'harbor':
        x += 2*noise(t,260,3200)*(.55+.35*osc(t,.43))
    render(name,x,True)

for name, lo, hi, pace in [('grass',750,5800,.34),('stone',1900,6300,.31),
                           ('snow',370,3800,.39),('sand',290,2400,.37),
                           ('water',480,4800,.42),('build',1100,6100,.49),
                           ('repair',2400,6900,.27),('fire',120,2200,.08)]:
    x = np.zeros_like(clock(14*pace+.4))
    t = clock(.29)
    for j in range(14):
        a = noise(t,lo,hi)*np.exp(-t*rng.uniform(16,32))
        if name in ('build','repair','stone'):
            a += osc(t, rng.choice([810,1250,1640]))*np.exp(-t*33)
        b = noise(t,55,148)*np.exp(-t*24)
        strike(x,.37+j*pace+rng.uniform(-.025,.025),(a+b)*np.minimum(t*400,1),rng.uniform(.45,1))
    render(name,x,True)

for name,lo,hi in [('frost',80,570),('dunes',170,1700),('night',2100,5700),
                   ('grove',360,5100),('river',230,2800)]:
    t = clock(12.33)
    x = noise(t,lo,hi)*(.6+.22*osc(t,.19)+.12*osc(t,.54))
    for _ in range(18):
        p = clock(rng.uniform(.1,.52))
        hz = rng.uniform(2800,4100) if name=='night' else rng.uniform(1400,2400) if name=='grove' else rng.uniform(280,590)
        chirp = osc(p,hz+p*hz*.28)*np.sin(np.pi*p/p[-1])**2
        if name=='night':
            chirp *= 1+osc(p,23)
        strike(x,rng.uniform(.4,11.7),chirp,.76 if name in ('night','grove') else .14)
    render(name,x,True)

# The score has its own tool, compose_score.py, and the battle compose_battle.py.
