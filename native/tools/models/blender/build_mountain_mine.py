"""The Mountain Mine, modelled in Blender.   blender -b -P build_mountain_mine.py -- <out.glb>

An adit driven into a rock face: a jagged massif at the back with a timbered portal and a dark gallery, a narrow-gauge track with
ore carts running out over sleepers, a loading hopper on legs above a truck, a timber shed with a corrugated roof, ore stockpiles,
a ventilation shaft with a fan on the ridge, a water tank, barrels, lamps and warning signs. Front is +z.
"""
import math
import os
import sys
import random

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, P, hexc
from bl_civic import ground, lamp, tree
from bl_parts import truck
from bl_dress import *
from bl_plant import gallery, stockpile, shed, headframe, steel_tower, vent, air_unit, pallets, ladder

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "mountain_mine.glb"
m = Model("mountain_mine")
rng = random.Random(55)
ground(m, lawns=False, pave=hexc("8a8478"))
HEX = [(math.cos(math.radians(30 + 60 * k)) * 11.4, math.sin(math.radians(30 + 60 * k)) * 11.4) for k in range(6)]
m.polygon("earth", HEX, 0.13, 0.03, tint=(0.78, 0.7, 0.6))

# ------------------------------------------------------------------ the massif
def massif(x, z):
    """A ridge with two peaks, split by gullies, cut back to a quarried face over the portal."""
    edge = 1.0 - max(0.0, (abs(x + 0.4) / 10.2) ** 3.2)
    back = min(1.0, max(0.0, (z + 10.4) / 2.0)) ** 0.7
    front = min(1.0, max(0.0, (-2.6 - z + 0.9 * fbm(x * 0.5, 1.0, 5.0)) / 2.3)) ** 0.62
    peaks = 4.6 * math.exp(-((x + 3.6) / 4.8) ** 2 - ((z + 7.2) / 4.4) ** 2) + 3.2 * math.exp(-((x - 5.2) / 4.0) ** 2 - ((z + 6.8) / 4.0) ** 2) + 2.6 * math.exp(-(x / 9.0) ** 4)
    y = peaks * edge * back * front * (0.92 + 0.30 * fbm(x * 0.42, z * 0.42, 2.0)) + 0.55 * fbm(x * 0.8, z * 0.8, 9.0) * front * edge * back
    ledge = 0.95 + 0.0 * x                                                       # beds of harder rock, a little tilted, stand out as ledges
    q = y / ledge + 0.10 * x + 0.35 * fbm(x * 0.5, z * 0.5, 4.0)
    y += (min(1.0, (q - math.floor(q)) * 2.2) - (q - math.floor(q))) * ledge * 0.75
    if abs(x) < 2.0 and z > -4.6:
        return -1.0
    return y if edge * back * front > 0.02 else -1.0
rock(m, -10.4, 10.4, -10.4, -2.2, massif, 56, 26, "stone", (0.40, 0.42, 0.45), 0.0, 4.0)
m.box(CONC if "CONC" in globals() else "wall_concrete", (-2.5, 0.0, -5.4), (-1.6, 4.4, -3.7), bevel=0.05, seg=1, tint=(0.92, 0.9, 0.86))     # the portal's concrete collar, tied into the face
m.box("wall_concrete", (1.6, 0.0, -5.4), (2.5, 4.4, -3.7), bevel=0.05, seg=1, tint=(0.92, 0.9, 0.86))
m.box("wall_concrete", (-2.5, 3.7, -5.4), (2.5, 4.7, -3.6), bevel=0.06, seg=1, tint=(0.95, 0.93, 0.89))
for i, (sx, sz, r) in enumerate(((-7.6, -2.0, 0.8), (7.9, -1.9, 0.7), (-4.6, -2.3, 0.5), (4.3, -2.4, 0.55), (-9.0, -0.4, 0.55), (3.4, -2.9, 0.35), (-5.6, -1.7, 0.3), (9.4, 0.2, 0.45))):
    boulder(m, sx, sz, r, i * 3.1)
for i, (sx, sz) in enumerate(((-6.8, -2.9), (6.4, -2.7), (-9.4, -3.4))):         # scree fans at the foot of the gullies
    stockpile(m, sx, sz, 1.7, 0.75, (0.72, 0.68, 0.62), "gravel", 0.8, i * 2.0)
# ------------------------------------------------------------------ the portal and the gallery
m.box("dark", (-1.5, 0.1, -5.4), (1.5, 3.2, -4.0))
for sx in (-1, 1):
    m.box("wood", (sx * 1.7 - 0.22, 0.1, -4.55), (sx * 1.7 + 0.22, 3.5, -3.95), bevel=0.02, seg=1, tint=(0.8, 0.7, 0.6))
    m.pipe("wood", (sx * 1.7, 0.6, -3.9), (sx * 1.2, 3.1, -3.9), 0.1, 6, tint=(0.8, 0.7, 0.6))
m.box("wood", (-1.95, 3.2, -4.55), (1.95, 3.6, -3.95), bevel=0.02, seg=1, tint=(0.85, 0.74, 0.62))
m.box("wood", (-2.1, 3.6, -4.7), (2.1, 3.8, -3.85), bevel=0.02, seg=1, tint=(0.7, 0.6, 0.5))
for k in range(5):                                                                                             # timber sets inside
    m.box("wood", (-1.45, 0.1, -4.4 - k * 0.2), (-1.25, 3.0, -4.3 - k * 0.2), tint=(0.5, 0.42, 0.34))
m.box("hazard", (-0.9, 4.0, -3.6), (0.9, 4.42, -3.55))
m.box("dark", (-0.8, 4.06, -3.56), (0.8, 4.36, -3.535))
m.box("glow_warm", (-0.12, 2.9, -4.1), (0.12, 3.1, -3.95))

# ------------------------------------------------------------------ the track and the carts
for sx in (-0.42, 0.42):
    m.pipe("metal", (sx, 0.2, -4.0), (sx, 0.2, 7.6), 0.05, 6)
for k in range(21):
    m.box("wood", (-0.75, 0.13, -3.8 + k * 0.56), (0.75, 0.2, -3.6 + k * 0.56), tint=(0.7, 0.6, 0.5))
for (cz, load) in ((-1.4, True), (0.4, True), (2.2, False)):
    m.box("metal", (-0.62, 0.55, cz - 0.7), (0.62, 1.35, cz + 0.7), bevel=0.05, seg=1, tint=(1.0, 0.75, 0.6))
    if load:
        rock(m, -0.55, 0.55, cz - 0.62, cz + 0.62, lambda x, z, cz=cz: 0.42 * max(0.0, 1 - (x / 0.62) ** 2 - ((z - cz) / 0.7) ** 2) + 0.06 * fbm(x * 5, z * 5, cz), 7, 7, "gravel", (0.62, 0.52, 0.46), 1.28)
    for sx in (-0.45, 0.45):
        for dz in (-0.45, 0.45):
            m.cyl("dark", (sx, 0.28, cz + dz), 0.17, 0.12, 10)
m.box("metal", (-0.12, 0.8, 7.0), (0.12, 1.1, 7.4), bevel=0.02, seg=1)                                         # the buffer stop

# ------------------------------------------------------------------ the loading hopper over a truck
m.box("wall_concrete", (4.3, 0.0, 1.0), (7.6, 0.25, 4.2), bevel=0.03, seg=1)                                       # the ore bin on its steel, fed by a conveyor
steel_tower(m, 5.95, 2.6, 3.4, 2.5, 2.5, hexc("8f979b"), leg=0.11)
m.hull("paint", [(4.6 + a, 5.0, 1.3 + b) for a in (0, 2.7) for b in (0, 2.6)] + [(5.4 + a, 3.4, 2.0 + b) for a in (0, 1.1) for b in (0, 1.2)], tint=hexc("a86a3c"))
m.box("paint", (4.6, 5.0, 1.3), (7.3, 6.3, 3.9), bevel=0.03, seg=1, tint=hexc("a86a3c"))
for k in range(5):
    for z in (1.27, 3.9):
        m.box("steel_dark", (4.7 + k * 0.6, 5.0, z), (4.78 + k * 0.6, 6.3, z + 0.04))
m.box("dark", (4.75, 6.25, 1.45), (7.15, 6.32, 3.75))
m.box("metal", (5.6, 2.8, 2.3), (6.3, 3.4, 2.9), bevel=0.02, seg=1)
gallery(m, (1.6, 1.1, -2.8), (5.6, 6.5, 2.0), 0.85, 0.85, legs=2)
ladder(m, 7.32, 2.6, 0.1, 6.2, math.pi / 2)
rail(m, [(4.6, 1.3), (7.3, 1.3), (7.3, 3.9), (4.6, 3.9), (4.6, 1.3)], 6.3, 0.8, 0.02)
stockpile(m, 5.95, 2.6, 1.0, 0.7, (0.55, 0.45, 0.4), "gravel")
# ------------------------------------------------------------------ the shed, the stockpiles, the tank, the ventilation shaft
shed(m, -9.2, -5.2, -1.4, 1.6, 3.0, wall=hexc("8d9a93"), roof=hexc("8a5a44"), rise=0.9, door=-7.9)                 # the workshop
m.cyl("metal", (-6.0, 3.4, -0.4), 0.18, 1.3, 8)
split_ac(m, -5.6, 1.5, 1.6)
m.marker("Smoke_Industry_0", (-6.0, 4.9, -0.4))
stockpile(m, -6.6, 4.6, 2.3, 1.9, (0.60, 0.49, 0.43), "gravel", 1.0, 1.0)                                         # ore as it was tipped
stockpile(m, -3.4, 5.8, 1.5, 1.2, (0.48, 0.42, 0.40), "gravel", 1.0, 2.0)
stockpile(m, -8.6, 6.0, 1.2, 0.8, (0.66, 0.58, 0.52), "gravel", 1.0, 3.0)
pallets(m, 6.4, 6.2, rng, 3)
hesco(m, 2.4, 7.4, 3, 0.1, rng=rng)
air_unit(m, -4.0, 0.15, -1.2, 1.5, 1.0, 1.1)
m.pipe("metal", (-3.3, 0.9, -1.4), (-2.6, 0.9, -3.9), 0.22, 10)                                                   # the ventilation trunk into the mountain
for sx in (-1, 1):                                                                                               # a water tank on legs
    m.pipe("metal", (8.0 + sx * 0.6, 0.13, -2.4), (8.0 + sx * 0.6, 2.2, -2.4), 0.07, 6)
m.cyl("metal", (8.0, 2.2, -2.4), 0.9, 1.4, 14, tint=(1.0, 0.9, 0.8))
m.dome("metal", (8.0, 3.6, -2.4), 0.9, 0.35, 12, 3)
# ------------------------------------------------------------------ barrels, lamps and a few tough trees
for (bx, bz) in ((2.6, -3.2), (3.3, -3.4), (3.0, -2.6)):
    m.cyl("paint", (bx, 0.13, bz), 0.28, 0.8, 10, tint=hexc("4f6b7d") if bx < 3.0 else hexc("7d3f34"))
lamp(m, -2.4, -3.4, 4.0)
lamp(m, 2.4, -3.4, 4.0)
lamp(m, 2.8, 5.8, 3.6)
for p in ((9.2, 1.0), (-9.8, 3.0), (-2.0, 8.8), (8.6, 4.8)):
    tree(m, p[0], p[1], 1.6, 0.8)
m.finish(out)
