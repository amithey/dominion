"""The explosions as bodies (godot/assets/art/fx/fx_vol_<kind>.png): the simulation of make_blast_films.py kept in three
dimensions, 32 moments of 64x64x64 cells, for shaders/fx_volume.gdshader to look through from any side. Each picture is the
64 heights of one 3D texture (8 across, 8 down), and each height holds the 32 moments (8 across, 4 down). What the channels
hold is written at body() in blast_sim.cpp. fx_way_<kind>.png is how far everything has come since the
moment before (32 cells a side, 32 heights, 8 across and 4 down): with it the smoke flows between the moments. The box each
moment fills, and its longest way, go to fx_vol_boxes.json.

    python make_blast_volumes.py [kind ...] [--grid=128]      (g++ with OpenMP, numpy, Pillow; about two minutes a kind)
"""
import json
import os
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "godot", "assets", "art", "fx")
KINDS = {"he": 5, "he2": 23, "shell": 5, "missile": 5, "bomb": 5, "grenade": 5, "fuel": 5, "air": 5, "dust": 5, "column": 5}
R = 64
F = 32

opts = dict(a[2:].split("=") for a in sys.argv[1:] if a.startswith("--"))
kinds = [a for a in sys.argv[1:] if not a.startswith("--")] or list(KINDS)
tmp = tempfile.mkdtemp()
exe = os.path.join(tmp, "blast_sim")
subprocess.check_call(["g++", "-O3", "-march=native", "-ffast-math", "-fopenmp", os.path.join(HERE, "blast_sim.cpp"), "-o", exe])
path = os.path.join(OUT, "fx_vol_boxes.json")
boxes = json.load(open(path)) if os.path.exists(path) else {}
for kind in kinds:
    raw = os.path.join(tmp, kind)
    text = subprocess.check_output([exe, kind.rstrip("2"), opts.get("grid", "128"), str(R), raw, str(KINDS[kind]), "volume"], text=True)
    boxes[kind] = [float(x) for x in text.split()]
    a = np.fromfile(raw, np.uint8).reshape(4, 8, R, R, R, 4)             # moment (down, across), height, depth, width
    a = a.transpose(2, 0, 3, 1, 4, 5).reshape(R, 4 * R, 8 * R, 4)         # one height: all the moments side by side
    a = a.reshape(8, 8, 4 * R, 8 * R, 4).transpose(0, 2, 1, 3, 4).reshape(32 * R, 64 * R, 4)
    Image.fromarray(a).save(os.path.join(OUT, "fx_vol_%s.png" % kind), optimize=True)
    a = np.fromfile(raw + ".way", np.uint8).reshape(4, 8, F, F, F, 4).transpose(2, 0, 3, 1, 4, 5).reshape(F, 4 * F, 8 * F, 4)
    a = a.reshape(4, 8, 4 * F, 8 * F, 4).transpose(0, 2, 1, 3, 4).reshape(16 * F, 64 * F, 4)[..., :3]
    Image.fromarray(a).save(os.path.join(OUT, "fx_way_%s.png" % kind), optimize=True)
    boxes = {**(json.load(open(path)) if os.path.exists(path) else {}), kind: boxes[kind]}      # (another run may have written meanwhile)
    json.dump(boxes, open(path, "w"))
    print("made", kind, flush=True)
