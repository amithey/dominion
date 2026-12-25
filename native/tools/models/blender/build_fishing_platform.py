"""The Fishing Platform, modelled in Blender.   blender -b -P build_fishing_platform.py -- <out.glb>

A working deck on braced piles over a shoal (sea level is y 0, the deck at y 2.4): a sorting shed with an ice machine, a jib crane, a
net drum and a rack of drying nets, fish boxes, a landing stage with a skiff, rails, a mast with lights. No drilling gear: at a
glance it must not be taken for the offshore rig.
"""
import math
import os
import sys
import random

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, hexc
from bl_dress import *
from bl_plant import shed

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "fishing_platform.glb"
m = Model("offshore_rig")                                       # (the name that keeps its true size)
rng = random.Random(31)
Y = 2.4
OLD, YEL = (0.62, 0.56, 0.48), hexc("b98a3a")

# ------------------------------------------------------------------ piles, braces, the deck of planks
for x in (-2.4, 0.0, 2.4):
    for z in (-2.0, 2.0):
        m.pipe(METAL, (x * 1.05, -4.0, z * 1.05), (x, Y - 0.2, z), 0.17, 10, tint=(0.62, 0.56, 0.50))
        m.tube("dark", (x * 1.02, -0.3, z * 1.02), 0.21, 0.16, 0.75, 10, tint=(0.8, 0.9, 0.7))              # weed at the waterline
for z in (-2.0, 2.0):
    for a, b in ((-2.4, 0.0), (0.0, 2.4)):
        m.pipe(METAL, (a, 0.2, z), (b, Y - 0.35, z), 0.05, 6, tint=(0.62, 0.56, 0.50))
        m.pipe(METAL, (b, 0.2, z), (a, Y - 0.35, z), 0.05, 6, tint=(0.62, 0.56, 0.50))
for x in (-2.4, 0.0, 2.4):
    m.pipe(METAL, (x, 0.2, -2.0), (x, Y - 0.35, 2.0), 0.05, 6, tint=(0.62, 0.56, 0.50))
    m.box(DARK, (x - 0.1, Y - 0.32, -2.7), (x + 0.1, Y - 0.1, 2.7))
for z in (-2.5, 0.0, 2.5):
    m.box(DARK, (-3.1, Y - 0.2, z - 0.08), (3.1, Y - 0.08, z + 0.08))
for k in range(26):
    t = rng.uniform(0.75, 1.08)
    m.box("wood", (-3.1 + k * 0.2385, Y - 0.08, -2.7), (-3.1 + k * 0.2385 + 0.215, Y, 2.7), tint=tuple(c * t for c in OLD))
rail(m, [(1.0, 2.62), (3.02, 2.62), (3.02, -2.62), (-3.02, -2.62), (-3.02, 2.62), (-0.6, 2.62)], Y, 0.85, 0.022, 0.85)

# ------------------------------------------------------------------ the sorting shed, the ice machine
with m.frame((0, Y - 0.1, 0)):
    shed(m, -2.7, 0.1, -2.4, -0.4, 1.9, wall=hexc("a3aeb0"), roof=hexc("8a5a44"), rise=0.6, door=-1.3)
    air_unit(m, 0.75, 0.1, -1.9, 0.9, 0.7, 0.8)
m.cyl("cladding", (2.25, Y, -1.75), 0.55, 1.5, 16, tint=hexc("b9c0c0"))
m.cyl("cladding", (2.25, Y + 1.5, -1.75), 0.58, 0.35, 16, r2=0.12, tint=hexc("9aa2a2"))
for q in (0.35, 0.9):
    m.tube(METAL, (2.25, Y + q, -1.75), 0.575, 0.54, 0.05, 16)
sign(m, -2.2, -0.4, Y + 1.62, Y + 1.95, -0.33, (0.2, 0.3, 0.36), "FISH")

# ------------------------------------------------------------------ the jib crane, net drum, drying nets, boxes
m.cyl(PAINT, (2.3, Y, 1.7), 0.16, 1.5, 10, tint=YEL)
m.box(PAINT, (2.05, Y + 1.3, 1.45), (2.55, Y + 1.85, 1.95), bevel=0.04, seg=1, tint=YEL)
for s in (-0.12, 0.12):
    m.pipe(PAINT, (2.3 + s, Y + 1.7, 1.75), (1.3 + s * 0.4, Y + 3.3, 3.4), 0.045, 6, tint=YEL)
for k in range(5):
    t = k / 5
    m.pipe(PAINT, (2.18 - t * 0.95, Y + 1.7 + t * 1.6, 1.75 + t * 1.65), (2.42 - (t + 0.2) * 1.05, Y + 1.7 + (t + 0.2) * 1.6, 1.75 + (t + 0.2) * 1.65), 0.02, 4, tint=YEL)
m.wire(METAL, [(1.3, Y + 3.3, 3.4), (1.3, Y + 0.9, 3.4)], 0.014, 4)
m.grid("net", 0.95, 1.65, 3.05, 3.75, lambda x, z: 0.55 * ((x - 1.3) ** 2 + (z - 3.4) ** 2) / 0.12 * 0.5, 8, 8, base=Y + 0.35, tint=(0.55, 0.75, 0.72))
m.pipe("net", (-2.6, Y + 0.55, 1.9), (-1.5, Y + 0.55, 1.9), 0.42, 14, tint=(0.5, 0.75, 0.7))
for x in (-2.65, -1.45):
    m.pipe(DARK, (x - 0.03, Y + 0.55, 1.9), (x + 0.03, Y + 0.55, 1.9), 0.52, 14)
    m.box(DARK, (x - 0.05, Y, 1.7), (x + 0.05, Y + 0.55, 2.1))
for x in (-2.7, -1.2, 0.3):
    m.pipe("wood", (x, Y, 0.7), (x, Y + 1.7, 0.7), 0.045, 5, tint=OLD)
m.pipe("wood", (-2.8, Y + 1.66, 0.7), (0.4, Y + 1.66, 0.7), 0.035, 5, tint=OLD)
m.grid("net", -2.65, 0.25, 0.46, 0.94, lambda x, z: 1.7 - abs(z - 0.7) * 4.6 + 0.12 * fbm(x * 2.2, z * 5, 1.0), 16, 8, base=Y, tint=(0.55, 0.75, 0.72))
for k in range(9):
    with m.frame((1.0 + (k % 3) * 0.5, Y + (k // 3 % 2) * 0.21, 0.2 + (k // 6) * 0.4), yaw=rng.uniform(-0.15, 0.15)):
        m.box(PAINT, (-0.22, 0, -0.16), (0.22, 0.19, 0.16), bevel=0.015, seg=1, tint=(hexc("4f7486"), hexc("b8b4a6"), hexc("8a5a4a"))[k % 3])
for k in range(5):
    m.dome(PAINT, (-0.4 + k * 0.22, Y, 2.35 - (k % 2) * 0.18), 0.12, 0.2, 8, 3, tint=(hexc("a5553a"), hexc("bdb6a2"))[k % 2])   # floats

# ------------------------------------------------------------------ the landing stage, its ladder, a skiff; the mast
m.box("wood", (-1.0, 0.35, 2.7), (1.4, 0.45, 3.5), tint=OLD)
for x in (-0.9, 1.3):
    m.pipe(METAL, (x, -3.0, 3.4), (x, 1.0, 3.4), 0.07, 7)
for x in (0.0, 0.4):
    m.pipe(METAL, (x, 0.4, 2.8), (x, Y + 0.7, 2.75), 0.025, 5)
for k in range(8):
    m.pipe(METAL, (0.0, 0.65 + k * 0.25, 2.79), (0.4, 0.65 + k * 0.25, 2.79), 0.018, 4)
hull = []
for k in range(9):
    s = k / 8
    w = max(0.03, 0.42 * min(1.0, 0.75 + s) * (1 - max(0.0, (s - 0.55) / 0.45) ** 2))
    hull.append([(-1.2 + s * 2.6, 0.34 + 0.12 * s * s - math.sin(math.pi * q / 6) * 0.42, 4.0 + math.cos(math.pi * q / 6) * w) for q in range(7)])
m.loft(PAINT, hull, outward_from=(0.0, 0.3, 4.0), tint=hexc("6e4038"))
m.loft("wood", [[(p[0][0], p[0][1] - 0.12, p[0][2] * 1.0), (p[6][0], p[6][1] - 0.12, p[6][2])] for p in hull], outward_from=(0, -3, 4.0), tint=OLD)
m.pipe(METAL, (-2.85, Y, -2.45), (-2.85, Y + 4.4, -2.45), 0.05, 7)
m.box(DARK, (-3.2, Y + 4.0, -2.5), (-2.5, Y + 4.06, -2.4))
for x in (-3.1, -2.6):
    m.box("glow_warm", (x - 0.1, Y + 3.92, -2.52), (x + 0.1, Y + 4.0, -2.38))
m.cyl("glow_red", (-2.85, Y + 4.4, -2.45), 0.06, 0.14, 8)
m.pipe(METAL, (2.95, Y, -0.4), (2.95, Y + 2.6, -0.4), 0.035, 6)
m.box("banner", (2.96, Y + 1.7, -0.4), (2.98, Y + 2.5, 0.7))
m.finish(out)
