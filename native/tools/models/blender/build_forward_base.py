"""The Forward Air Base, modelled in Blender.   python build_forward_base.py -- <out.glb>

A field strip thrown down near the front. Layout fixed by the game (air_operations.gd): the strip runs along z at x = -3.6, four
metres wide, of aluminium planking laid on graded earth; three planked pads at x = 3.4, z = -6 / 0 / 6, joined to it by a short
taxi track; the surface is at y 0.16. Around them: fuel bladders in a sandbagged berm with a pump and hoses, ammunition under
camouflage netting, tents, a container command post with aerials, a mobile tower, a windsock, portable lights, an earth-filled
basket wall. Front is +z.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, hexc
from bl_parts import container, crate, drum
from bl_dress import *
from bl_plant import pallets

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "forwardBase.glb"
m = Model("forwardBase")
rng = random.Random(77)
METAL, DARK = "metal", "steel_dark"
RX = -3.6
LINE, YEL = hexc("f0eee4"), hexc("e8c020")
OLIVE, SAND = hexc("59633f"), hexc("9a8a66")

slab = [(math.cos(math.radians(30 + 60 * k)) * 12.3, math.sin(math.radians(30 + 60 * k)) * 12.3) for k in range(6)]
m.polygon("earth", slab, -1.6, 1.68, tint=(0.94, 0.88, 0.78))


def planking(x0, x1, z0, z1):
    """Interlocking aluminium planks, each a shade apart, laid like brickwork."""
    m.box(METAL, (x0, 0.08, z0), (x1, 0.15, z1), tint=(0.62, 0.60, 0.55))
    row, z = 0, z0
    while z < z1 - 0.05:
        x = x0 - (0.6 if row % 2 else 0.0)
        while x < x1:
            a, b = max(x, x0), min(x + 1.2, x1)
            t = rng.uniform(0.60, 0.78)
            if b - a > 0.05:
                m.box(METAL, (a + 0.012, 0.15, z + 0.012), (b - 0.012, 0.162, min(z + 0.6, z1) - 0.012), tint=(t, t * 0.97, t * 0.9))
            x += 1.2
        z += 0.6
        row += 1


def paint(x0, z0, x1, z1, tint=LINE):
    m.box("paint", (x0, 0.162, z0), (x1, 0.172, z1), tint=tint)


# ------------------------------------------------------------------ the strip
planking(RX - 1.9, RX + 1.9, -9.6, 9.6)
for side in (-1, 1):
    paint(RX + side * 1.72 - 0.04, -9.3, RX + side * 1.72 + 0.04, 9.3)
    for i in range(9):                                                         # battery lights along the edge
        role = "glow_green" if i == 0 else ("glow_red" if i == 8 else "glow_warm")
        m.cyl(DARK, (RX + side * 2.15, 0.08, -9.2 + i * 2.3), 0.09, 0.08, 8)
        m.cyl(role, (RX + side * 2.15, 0.16, -9.2 + i * 2.3), 0.06, 0.08, 8)
for end in (-1, 1):
    for k in range(4):
        paint(RX - 1.35 + k * 0.75, end * 8.9 - 0.45, RX - 0.95 + k * 0.75, end * 8.9 + 0.45)
for z in range(-7, 7, 2):
    paint(RX - 0.05, z + 0.3, RX + 0.05, z + 1.1)

# ------------------------------------------------------------------ taxi track and pads
planking(RX + 1.9, 1.4, -0.9, 0.9)
planking(1.4, 5.4, -8.0, 8.0)
for z in (-6.0, 0.0, 6.0):
    m.tube("paint", (3.4, 0.162, z), 1.62, 1.5, 0.012, 32, tint=LINE)
    for sx in (-0.4, 0.4):
        paint(3.4 + sx - 0.08, z - 0.6, 3.4 + sx + 0.08, z + 0.6)
    paint(3.0, z - 0.08, 3.8, z + 0.08)
    for a in range(4):
        w = math.tau * a / 4 + math.pi / 4
        m.cyl("glow_warm", (3.4 + math.cos(w) * 1.85, 0.16, z + math.sin(w) * 1.85), 0.05, 0.07, 8)
paint(RX + 1.9, -0.04, 1.6, 0.04, tint=YEL)
paint(1.56, -6.0, 1.64, 6.0, tint=YEL)

# ------------------------------------------------------------------ fuel: two bladders in a berm, a pump, hoses to the pads
for x0, z0, n, yaw in ((6.1, -5.0, 4, 0.0), (6.1, -1.3, 4, 0.0), (6.3, -4.7, 4, -math.pi / 2), (9.6, -4.7, 4, -math.pi / 2)):
    with m.frame((x0, 0.05, z0), yaw=yaw):
        for k in range(n):
            t = rng.uniform(0.9, 1.05)
            m.box("sandbag", (k * 0.88, 0.0, -0.2), (k * 0.88 + 0.86, 0.42, 0.2), bevel=0.08, seg=2, tint=(0.66 * t, 0.64 * t, 0.58 * t))
for z in (-3.95, -2.35):
    m.box("paint", (6.75, 0.08, z - 0.62), (9.2, 0.62, z + 0.62), bevel=0.24, seg=4, tint=hexc("6d6a4c"))
    m.cyl(DARK, (7.0, 0.62, z), 0.09, 0.08, 8)
m.box("paint", (5.7, 0.08, -0.7), (6.7, 0.95, -0.05), bevel=0.05, seg=1, tint=OLIVE)
m.box(DARK, (5.75, 0.55, -0.04), (6.65, 0.85, 0.0))
m.wire("dark", [(7.0, 0.66, -2.35), (6.5, 0.4, -1.6), (6.3, 0.5, -0.7)], 0.04, 6)
for z in (-6.0, 0.0, 6.0):
    m.wire("dark", [(5.8, 0.4, -0.3), (5.6, 0.2, z * 0.5 - 0.2), (5.2, 0.2, z + 0.5), (4.9, 0.2, z + 0.3)], 0.035, 6)

# ------------------------------------------------------------------ ammunition under netting
netting(m, 6.4, 9.2, 1.4, 4.4, 1.9, seed=3.0)
for i in range(3):
    for j in range(3):
        crate(m, 6.9 + i * 0.85, 0.08, 1.9 + j * 0.85, 0.7, 0.42, 0.5, tint=OLIVE, yaw=rng.uniform(-0.1, 0.1))
        if (i + j) % 2 == 0:
            crate(m, 6.9 + i * 0.85, 0.5, 1.9 + j * 0.85, 0.66, 0.38, 0.46, tint=hexc("6b6240"), yaw=rng.uniform(-0.2, 0.2))
pallets(m, 6.2, 5.6, rng, 2)

# ------------------------------------------------------------------ the command post and tents behind the strip
container(m, -7.8, -1.4, math.pi / 2, OLIVE, 2.8, 1.3, 1.6, 0.08)
container(m, -7.8, 2.2, math.pi / 2, hexc("78704f"), 2.8, 1.3, 1.6, 0.08)
for dx, dz, h in ((0.2, -2.2, 5.2), (-0.3, 1.4, 4.2)):
    m.pipe(METAL, (-7.8 + dx, 1.6, dz), (-7.8 + dx, h, dz), 0.03, 6)
    m.pipe(METAL, (-7.8 + dx - 0.4, h - 0.5, dz), (-7.8 + dx + 0.4, h - 0.5, dz), 0.015, 5)
for z0 in (4.4,):
    prof = [(-1.25, 0.05), (-1.25, 0.85), (0.0, 1.75), (1.25, 0.85), (1.25, 0.05)]
    m.hull("paint", [(-7.7 + a, y, z) for z in (z0, z0 + 3.0) for a, y in prof], tint=SAND)
    m.box("dark", (-8.0, 0.08, z0 + 3.0), (-7.4, 1.2, z0 + 3.02))
    m.box("glow_warm", (-7.95, 0.9, z0 + 3.02), (-7.45, 1.0, z0 + 3.03))
prof = [(-1.1, 0.05), (-1.1, 0.8), (0.0, 1.6), (1.1, 0.8), (1.1, 0.05)]
m.hull("paint", [(-7.6 + a, y, z) for z in (-6.6, -4.0) for a, y in prof], tint=hexc("6f7350"))
m.box("dark", (-7.9, 0.08, -4.0), (-7.3, 1.1, -3.98))

# ------------------------------------------------------------------ a mobile tower: a glass cab on a trailer mast
m.box("paint", (0.0, 0.3, -9.4), (1.7, 0.6, -8.3), bevel=0.04, seg=1, tint=OLIVE)
for sx in (0.3, 1.4):
    m.pipe("dark", (sx, 0.32, -9.5), (sx, 0.32, -9.3), 0.24, 12)
    m.pipe("dark", (sx, 0.32, -8.4), (sx, 0.32, -8.2), 0.24, 12)
for sx in (0.35, 1.35):
    for sz in (-9.2, -8.5):
        m.pipe(METAL, (sx, 0.6, sz), (sx, 2.9, sz), 0.035, 6)
    m.pipe(METAL, (sx, 0.6, -9.2), (sx, 2.9, -8.5), 0.02, 5)
m.box("paint", (0.1, 2.9, -9.45), (1.6, 3.35, -8.25), bevel=0.04, seg=1, tint=OLIVE)
m.box("glass", (0.16, 3.35, -9.39), (1.54, 4.0, -8.31), bevel=0.03, seg=1)
m.box("paint", (0.02, 4.0, -9.53), (1.68, 4.14, -8.17), bevel=0.04, seg=1, tint=OLIVE)
m.pipe(METAL, (0.85, 4.14, -8.85), (0.85, 5.5, -8.85), 0.02, 5)
m.cyl("glow_red", (0.85, 5.5, -8.85), 0.05, 0.08, 6)

# ------------------------------------------------------------------ windsock, drums, a generator, the wall
m.pipe(METAL, (0.4, 0.05, 8.8), (0.4, 3.6, 8.8), 0.04, 8)
for k in range(4):
    m.pipe("paint", (0.4 + k * 0.42, 3.6 - k * 0.04, 8.8), (0.4 + (k + 1) * 0.42, 3.56 - k * 0.06, 8.8), 0.24 - k * 0.04, 12,
           tint=hexc("f08030") if k % 2 == 0 else LINE, r2=0.24 - (k + 1) * 0.04)
for p in ((6.0, 7.2), (6.5, 7.5), (6.1, 7.9)):
    drum(m, p[0], p[1])
m.box("paint", (-6.2, 0.08, -8.4), (-5.0 - 0.9, 0.9, -7.2), bevel=0.05, seg=1, tint=OLIVE)
hesco(m, 6.6, -7.6, 3, yaw=0.6, rows=1, rng=rng)
hesco(m, 7.4, 7.2, 3, yaw=-0.6, rows=1, rng=rng)
hesco(m, -9.9, -3.0, 6, yaw=-math.pi / 2, rows=1, rng=rng)
m.finish(out)
