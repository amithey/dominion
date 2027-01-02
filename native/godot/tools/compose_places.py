#!/usr/bin/env python3
"""Engines, weather, birds, towns and water out of real recordings (native/FOURTEEN-2027-01.md, 13).

    python3 tools/compose_places.py SOURCES            (needs numpy and ffmpeg)

SOURCES is a folder for the recordings; the ones missing in it are fetched. All are CC0 (public domain), from freesound.org by the
numbers below, as the 192 kbit/s copies the site offers. Out: audio/places/<name>.ogg, mono. A loop is the steadiest stretch of its
recording, its end blended into its start; each comes out as loud to the ear (A weighting) as the sound it replaces was, LEVELS, so
the mix that was measured before still holds.
"""
import os, re, subprocess, sys, urllib.request
import numpy as np

RATE = 44100
# name -> freesound number, author's number, seconds to take (0: the whole, once), low cut, high cut, [where to start]
SOUNDS = {
    "engine_loop": (128160, 1372389, 9, 45, 9000),      # a diesel lorry, idling
    "tank_loop": (438121, 2524442, 12, 40, 9000),       # an M4 tank driving slowly, tracks and all
    "heli_loop": (479511, 2524442, 12, 40, 9000),       # a helicopter in place
    "jet_loop": (135496, 92661, 6, 60, 12000),           # an F-18 passing
    "ship_loop": (264864, 1934171, 14, 35, 8000),       # a ship's diesel
    "prop": (695970, 924574, 12, 50, 9000),             # a light aircraft idling
    "drone": (683298, 5287430, 9, 90, 14000),           # a quadcopter hovering
    "wind_loop": (645305, 3139426, 26, 60, 11000),
    "dunes": (697217, 7678208, 24, 60, 10000),          # wind over an open desert
    "frost": (473816, 5454234, 26, 60, 11000),          # wind in a snow storm
    "grove": (353970, 39893, 30, 180, 15000),           # birds at dawn
    "amb_nature": (620099, 13130621, 34, 90, 14000),    # a field
    "night": (645863, 5902878, 26, 150, 15000),         # crickets
    "river": (637790, 612689, 22, 70, 14000),
    "surf_loop": (238975, 2670976, 32, 50, 13000),
    "harbor": (254130, 3530854, 20, 60, 12000),
    "amb_city": (479561, 2524442, 34, 60, 9000),        # distant traffic
    "build": (193351, 2979997, 26, 60, 12000),          # a building site
    "works": (393398, 5416641, 20, 50, 11000),          # a factory
    "fire": (679405, 14806311, 16, 220, 15000),
    "shower": (572701, 97550, 24, 90, 14000),
    "crow": (723570, 1544275, 0, 250, 12000),
    "gull": (738675, 3902754, 0, 400, 13000),
    "thunder": (840628, 16682330, 0, 25, 12000),
}
ONCE = {"crow": 2.6, "gull": 2.4, "thunder": 9.0}       # seconds of the sounds that do not loop
# dB(A) below full scale of the sounds these replaced
LEVELS = {"engine_loop": -24.2, "tank_loop": -19.6, "heli_loop": -16.8, "jet_loop": -17.2, "ship_loop": -25.5, "prop": -21.8, "drone": -19.7, "wind_loop": -27.1, "dunes": -18.8, "frost": -23.2, "grove": -18.5, "amb_nature": -22.1, "night": -17.8, "river": -17.5, "surf_loop": -22.7, "harbor": -18.2, "amb_city": -22.5, "build": -27.9, "works": -21.3, "fire": -22.0, "shower": -17.7, "crow": -18.3, "gull": -16.7, "thunder": -35.7}

def fetch(folder, name):
    number, author = SOUNDS[name][:2]
    path = os.path.join(folder, "%d.ogg" % number)
    if not os.path.exists(path):
        page = urllib.request.urlopen(urllib.request.Request("https://freesound.org/s/%d/" % number, headers={"User-Agent": "Mozilla/5.0"}), timeout=60).read().decode(errors="replace")
        if "creativecommons.org/publicdomain/zero" not in page: sys.exit("%s: %d is not CC0" % (name, number))
        url = "https://cdn.freesound.org/previews/%d/%d_%d-hq.ogg" % (number // 1000, number, author)
        data = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"}), timeout=120).read()
        open(path, "wb").write(data)
    return path

def read(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype="<f4").astype(float)

def band(x, low, high):
    """Both edges roll off over a third of an octave or so."""
    n = len(x) + RATE
    f = np.fft.rfftfreq(n, 1 / RATE)
    keep = 1 / np.sqrt(1 + (low / np.maximum(f, 1e-3)) ** 8) / np.sqrt(1 + (f / high) ** 8)
    return np.fft.irfft(np.fft.rfft(x, n) * keep, n)[:len(x)]

def ear(x):
    """Level in dB(A)."""
    f = np.maximum(np.fft.rfftfreq(len(x), 1 / RATE), 1.0)
    a = (12194 ** 2 * f ** 4) / ((f ** 2 + 20.6 ** 2) * np.sqrt((f ** 2 + 107.7 ** 2) * (f ** 2 + 737.9 ** 2)) * (f ** 2 + 12194 ** 2)) * 1.259
    p = np.abs(np.fft.rfft(x) * a) ** 2
    return 10 * np.log10(2 * p.sum() / len(x) ** 2 + 1e-12)

def envelope(x, step=0.1):
    s = int(RATE * step)
    k = len(x) // s
    return 20 * np.log10(np.sqrt((x[:k * s].reshape(k, s) ** 2).mean(1)) + 1e-6)

def steady(x, seconds):
    """Where the stretch begins that changes least and is not among the quiet ones."""
    e = envelope(x)
    n = int(seconds * 10)
    if len(e) <= n: return 0
    loud = np.percentile(e, 50)
    best = min(range(0, len(e) - n, 5), key=lambda i: e[i:i + n].std() + 0.5 * abs(e[i:i + n].max() - np.median(e[i:i + n])) + max(0.0, loud - e[i:i + n].mean()) * 0.6 + abs(e[i:i + 10].mean() - e[i + n - 10:i + n].mean()))
    return int(best * RATE * 0.1)

def loop(x, seconds):
    blend = min(2.0, seconds * 0.15, (len(x) / RATE - 1) * 0.15)
    seconds = min(seconds, len(x) / RATE - blend - 0.05)
    a = steady(x, seconds + blend)
    n, k = int(seconds * RATE), int(blend * RATE)
    y = x[a:a + n + k].copy()
    t = np.linspace(0, np.pi / 2, k)
    y[:k] = y[:k] * np.sin(t) + y[n:n + k] * np.cos(t)
    return y[:n]

def once(x, seconds):
    """The loudest call with the quiet before and after it."""
    e = envelope(x, 0.05)
    at = int(np.argmax(e))
    floor = np.percentile(e, 30) + 8
    while at > 0 and e[at - 1] > floor: at -= 1
    a = max(0, int((at * 0.05 - 0.04) * RATE))
    y = x[a:a + int(seconds * RATE)].copy()
    k, out = int(0.02 * RATE), int(min(0.6, seconds * 0.35) * RATE)
    y[:k] *= np.linspace(0, 1, k)
    y[-out:] *= np.linspace(1, 0, out) ** 1.5
    return y

def soft(x, top=0.89):
    """Peaks over two thirds of `top` are rounded, never cut."""
    knee = top * 0.66
    over = np.abs(x) > knee
    y = x.copy()
    y[over] = np.sign(x[over]) * (knee + (top - knee) * np.tanh((np.abs(x[over]) - knee) / (top - knee)))
    return y

def main():
    folder = sys.argv[1]
    here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio", "places")
    os.makedirs(here, exist_ok=True)
    os.makedirs(folder, exist_ok=True)
    for name in sys.argv[2:] or SOUNDS:
        number, author, seconds, low, high = SOUNDS[name]
        x = band(read(fetch(folder, name)), low, high)
        y = loop(x, seconds) if seconds else once(x, ONCE[name])
        y = soft(y * 10 ** ((LEVELS[name] - ear(y)) / 20))
        e = envelope(y)
        sub = np.abs(np.fft.rfft(y)) ** 2
        f = np.fft.rfftfreq(len(y), 1 / RATE)
        shares = [100 * sub[(f >= a) & (f < b)].sum() / sub.sum() for a, b in [(0, 200), (200, 1000), (1000, 4000), (4000, 20000)]]
        print("%-12s %5.1f s  %6.1f dB(A) for %6.1f  peak %.2f  moves %4.1f dB  bands %s" % (name, len(y) / RATE, ear(y), LEVELS[name], np.abs(y).max(), e.std(), " ".join("%3.0f" % s for s in shares)))
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "3", os.path.join(here, name + ".ogg")], input=y.astype("<f4").tobytes(), check=True)

if __name__ == "__main__": main()
