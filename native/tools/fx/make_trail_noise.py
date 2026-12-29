"""The noise that shapes a missile's trail (godot/assets/art/fx/fx_trail_noise.png): two billowing noises, R and G, that
repeat without a seam.    python make_trail_noise.py      (numpy, Pillow)"""
import os
import numpy as np
from PIL import Image

N = 256
rng = np.random.default_rng(4)


def lattice(cells):
    g = rng.random((cells, cells)) * 2 * np.pi
    p = np.arange(N) * cells / N
    i = p.astype(int)
    f = p - i
    s = f * f * f * (f * (f * 6 - 15) + 10)
    out = 0
    for dy in (0, 1):
        for dx in (0, 1):
            a = g[np.ix_((i + dy) % cells, (i + dx) % cells)]
            d = np.cos(a) * (f[None, :] - dx) + np.sin(a) * (f[:, None] - dy)
            out = out + d * (s if dx else 1 - s)[None, :] * (s if dy else 1 - s)[:, None]
    return out


def billow():
    v = sum((1 - 2 * np.abs(lattice(4 * 2 ** o))) * 0.55 ** o for o in range(5))
    lo, hi = np.percentile(v, [1, 99])
    return np.clip((v - lo) / (hi - lo), 0, 1)


img = np.stack([billow(), billow(), np.zeros((N, N))], -1)
Image.fromarray((img * 255).astype(np.uint8)).save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "godot", "assets", "art", "fx", "fx_trail_noise.png"))
