"""The films of the explosions (godot/assets/art/fx/fx_sim_<kind>_8x8.png), made by simulating them: blast_sim.cpp is a small
fluid solver with a volume renderer; this builds it, runs it and packs its 64 frames into a sheet. What each channel of the
sheet holds is written at the top of blast_sim.cpp; shaders/fx_blast.gdshader puts sun, fire and colour together again.

    python make_blast_films.py [kind ...] [--grid=128] [--cell=320]      (g++ with OpenMP, numpy, Pillow; ~4 minutes a kind on 4 cores)

A quick look at a change: --grid=80 --cell=160 takes half a minute.
"""
import os
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "godot", "assets", "art", "fx")
KINDS = {"he": 5, "he2": 23, "fuel": 5, "air": 5, "dust": 5, "column": 5}      # film: the seed of its chances (he2: the same charge again, another burst)

opts = dict(a[2:].split("=") for a in sys.argv[1:] if a.startswith("--"))
kinds = [a for a in sys.argv[1:] if not a.startswith("--")] or list(KINDS)
grid, cell = opts.get("grid", "128"), int(opts.get("cell", 320))
tmp = tempfile.mkdtemp()
exe = os.path.join(tmp, "blast_sim")
subprocess.check_call(["g++", "-O3", "-march=native", "-ffast-math", "-fopenmp", os.path.join(HERE, "blast_sim.cpp"), "-o", exe])
for kind in kinds:
    raw = os.path.join(tmp, kind)
    subprocess.check_call([exe, kind.rstrip("2"), grid, str(cell), raw, str(KINDS[kind])])
    a = np.fromfile(raw, np.uint8).reshape(8, 8, cell, cell, 4)
    Image.fromarray(a.transpose(0, 2, 1, 3, 4).reshape(8 * cell, 8 * cell, 4)).save(os.path.join(OUT, "fx_sim_%s_8x8.png" % kind), optimize=True)
    print("made", kind, flush=True)
