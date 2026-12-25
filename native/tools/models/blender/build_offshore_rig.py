"""The Offshore Rig, modelled in Blender.   blender -b -P build_offshore_rig.py -- <out.glb>

A fixed steel jacket platform standing in the sea (sea level is y 0, the deck at y 4.2): four braced legs with cross-bracing and
boat landings, a main deck with a drilling derrick and drill floor, a crane, an accommodation block with a helideck on top, a
flare boom with a burning flame, pipe racks, tanks, lifeboats, railings and lights. About 7.5 m square like the old one.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, P, hexc
from bl_parts import fan
import random
from bl_dress import *
from bl_plant import gate_house, storage_tank, bullet, shed, air_unit, vent, pallets, ladder, rail, stockpile, bund, steel_tower
from bl_parts import container

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "offshore_rig.glb"
m = Model("offshore_rig")
CONC, CLAD, METAL, DARK, GLASS = "wall_concrete", "cladding", "metal", "steel_dark", "glass"
rng = random.Random(77)
ORANGE = hexc("c96a2b")
STEEL = hexc("8a949a")
DECK_Y = 4.2


def beam(a, b, r=0.05, tint=STEEL):
    m.pipe("paint", a, b, r, 6, tint=tint)


# ------------------------------------------------------------------ the jacket: four legs, braced, with a boat landing
LEGS = [(-2.6, -2.6), (2.6, -2.6), (-2.6, 2.6), (2.6, 2.6)]
for lx, lz in LEGS:
    m.pipe("paint", (lx * 1.12, -4.0, lz * 1.12), (lx, DECK_Y, lz), 0.4, 14, tint=hexc("5d6166"))
    m.tube("paint", (lx * 1.12, -0.35, lz * 1.12), 0.46, 0.38, 0.5, 14, tint=hexc("c0392b"))       # a splash-zone band
for (a, b) in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
    for (y0, y1) in ((-3.2, 0.6), (0.6, 3.6)):
        sc0, sc1 = 1.12 - (y0 + 4.0) / 8.2 * 0.12, 1.12 - (y1 + 4.0) / 8.2 * 0.12
        beam((a[0] * 2.6 * sc0, y0, a[1] * 2.6 * sc0), (b[0] * 2.6 * sc1, y1, b[1] * 2.6 * sc1), 0.07)
        beam((b[0] * 2.6 * sc0, y0, b[1] * 2.6 * sc0), (a[0] * 2.6 * sc1, y1, a[1] * 2.6 * sc1), 0.07)
    m.pipe("paint", (a[0] * 2.6 * 1.06, 0.6, a[1] * 2.6 * 1.06), (b[0] * 2.6 * 1.06, 0.6, b[1] * 2.6 * 1.06), 0.1, 8, tint=STEEL)
m.box("wood", (-2.0, 1.0, 2.9), (2.0, 1.08, 3.6), bevel=0.01, seg=1, tint=hexc("a08060"))                 # the boat landing
for k in range(3):
    m.pipe(METAL, (-1.6 + k * 1.6, 1.0, 3.3), (-1.6 + k * 1.6, -0.6, 3.3), 0.04, 6)
for y in range(1, 4):                                                                                      # a ladder up to the deck
    m.pipe(METAL, (-2.8, 0.2 + y * 1.0, -2.9), (-2.4, 0.2 + y * 1.0, -2.9), 0.02, 4)
for sx in (-2.8, -2.4):
    m.pipe(METAL, (sx, 0.2, -2.9), (sx, DECK_Y, -2.9), 0.025, 5)

# ------------------------------------------------------------------ the main deck: plating, rails, the drill floor, pipe racks
m.box(DARK, (-3.9, DECK_Y - 0.2, -3.9), (3.9, DECK_Y + 0.4, 3.9), bevel=0.04, seg=1, tint=hexc("8c8f86"))
m.box("metal", (-3.8, DECK_Y + 0.4, -3.8), (3.8, DECK_Y + 0.43, 3.8), tint=(0.9, 0.9, 0.9))
for k in range(8):
    m.box("dark", (-3.8, DECK_Y + 0.43, -3.5 + k * 1.0), (3.8, DECK_Y + 0.44, -3.46 + k * 1.0))
RY = DECK_Y + 0.43
rail(m, [(-3.8, -3.8), (3.8, -3.8), (3.8, 3.8), (-3.8, 3.8), (-3.8, -3.8)], RY, 0.95, 0.022, 0.63)
# the derrick: a four-legged lattice mast over the drill floor
DX, DZ = 1.6, -1.2
m.box(DARK, (DX - 1.0, RY, DZ - 1.0), (DX + 1.0, RY + 0.5, DZ + 1.0), bevel=0.03, seg=1)
for sx in (-1, 1):
    for sz in (-1, 1):
        beam((DX + sx * 1.0, RY + 0.5, DZ + sz * 1.0), (DX + sx * 0.25, RY + 9.0, DZ + sz * 0.25), 0.09, ORANGE)
for y in (2.0, 4.0, 6.0, 8.0):
    t = 1.0 - (y - 0.5) / 8.5 * 0.75
    pts = [(DX + sx * t, RY + y, DZ + sz * t) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1), (-1, -1))]
    for a_, b_ in zip(pts, pts[1:]):
        beam(a_, b_, 0.03, ORANGE)
    for a_, b_ in zip(pts, pts[1:]):
        beam((a_[0], RY + y, a_[2]), (b_[0], RY + y + 2.0, b_[2]), 0.025, ORANGE)
m.box(DARK, (DX - 0.4, RY + 9.0, DZ - 0.4), (DX + 0.4, RY + 9.5, DZ + 0.4), bevel=0.03, seg=1)                # the crown block
m.pipe(METAL, (DX, RY + 9.0, DZ), (DX, RY + 0.5, DZ), 0.06, 6)                                           # the drill string
m.cyl("glow_red", (DX, RY + 9.5, DZ), 0.08, 0.2, 8)
# pipe racks, tanks, a generator package, a mud pump
for k in range(4):
    m.pipe("paint", (-3.4, RY + 0.35 + (k % 2) * 0.3, 0.4 + k * 0.0 - 0.0 + k * 0.28), (0.0, RY + 0.35 + (k % 2) * 0.3, 0.4 + k * 0.28), 0.12, 10, tint=hexc("c9972a") if k % 2 == 0 else hexc("8e999e"))
for k in range(2):
    bullet(m, 0.5, 2.5 + k * 0.95, 1.7, 0.36, 0.0, y=RY + 0.62, y0=RY)
container(m, 2.8, 1.6, 0.0, hexc("6d8089"), 1.6, 1.0, 1.15, y0=RY)
container(m, 2.8, 0.4, 0.0, hexc("8a4a38"), 1.6, 0.9, 1.05, y0=RY)
air_unit(m, 2.8, RY + 1.2, 1.6, 0.9, 0.7, 0.55)
for k in range(5):                                                                                          # the wellhead manifold, risers down to the sea bed
    m.pipe("paint", (0.2 + k * 0.32, -4.0, -0.9 + k * 0.1), (0.2 + k * 0.32, DECK_Y - 0.1, -0.9 + k * 0.1), 0.07, 8, tint=hexc("a8402f") if k % 2 else hexc("8a949a"))
m.box(METAL, (-3.6, DECK_Y - 1.5, -3.4), (3.6, DECK_Y - 1.42, 3.4))                                        # the cellar deck under the main one
rail(m, [(-3.6, -3.4), (3.6, -3.4), (3.6, 3.4), (-3.6, 3.4), (-3.6, -3.4)], DECK_Y - 1.42, 0.75, 0.02, 1.2)
for x, z, w in ((-2.0, 1.4, 1.6), (1.8, 1.8, 1.3), (2.0, -1.8, 1.5), (-1.6, -2.0, 1.2)):
    m.box("paint", (x - w / 2, DECK_Y - 1.42, z - 0.6), (x + w / 2, DECK_Y - 0.5, z + 0.6), bevel=0.04, seg=1, tint=hexc("76828a"))
m.box("glow_green", (3.5, RY + 0.7, 2.2), (3.54, RY + 0.9, 2.4))
# ------------------------------------------------------------------ the accommodation block with a helideck on top
AX, AZ = -2.0, 1.6
for lv in range(3):                                                                                       # cabins stacked in modules, a gallery round each
    y = RY + lv * 1.13
    m.box(CLAD, (AX - 1.5, y, AZ - 1.3), (AX + 1.5, y + 1.07, AZ + 1.3), bevel=0.03, seg=1, tint=(hexc("c9bf9c"), hexc("bdb491"), hexc("c9bf9c"))[lv])
    m.box(DARK, (AX - 1.55, y + 1.07, AZ - 1.35), (AX + 1.55, y + 1.13, AZ + 1.35))
    for k in range(5):
        for z, s in ((AZ + 1.3, 1), (AZ - 1.3, -1)):
            x = AX - 1.2 + k * 0.6
            m.box("dark", (x - 0.17, y + 0.4, z - 0.02), (x + 0.17, y + 0.82, z + 0.02))
            m.box(GLASS, (x - 0.14, y + 0.43, z - 0.035), (x + 0.14, y + 0.79, z + 0.035))
    if lv:
        m.box(METAL, (AX + 1.5, y - 0.06, AZ - 1.3), (AX + 1.95, y, AZ + 1.3))
        rail(m, [(AX + 1.95, AZ - 1.3), (AX + 1.95, AZ + 1.3)], y, 0.75, 0.018, 0.7)
air_unit(m, AX - 1.0, RY + 3.39, AZ - 1.0, 0.7, 0.5, 0.5)
HD = (AX, RY + 3.4, AZ)
for sx in (-1, 1):                                                                                          # helideck on legs
    for sz in (-1, 1):
        m.pipe(METAL, (AX + sx * 1.3, RY + 3.4, AZ + sz * 1.2), (AX + sx * 1.9, RY + 3.4, AZ + sz * 1.7), 0.05, 5)
m.cyl("paint", (AX, RY + 3.4, AZ), 2.1, 0.12, 24, tint=hexc("3a4a40"))
m.tube("paint", (AX, RY + 3.52, AZ), 1.9, 1.8, 0.02, 24, tint=hexc("f0eee4"))
for sx in (-0.4, 0.4):
    m.box("paint", (AX + sx - 0.07, RY + 3.52, AZ - 0.55), (AX + sx + 0.07, RY + 3.54, AZ + 0.55), tint=hexc("f0eee4"))
m.box("paint", (AX - 0.4, RY + 3.52, AZ - 0.07), (AX + 0.4, RY + 3.54, AZ + 0.07), tint=hexc("f0eee4"))
for k in range(16):
    a = math.tau * k / 16
    m.cyl("glow_green", (AX + math.cos(a) * 2.1, RY + 3.5, AZ + math.sin(a) * 2.1), 0.05, 0.1, 6)
m.pipe(METAL, (AX + 1.4, RY + 3.4, AZ - 1.2), (AX + 1.4, RY + 5.0, AZ - 1.2), 0.03, 5)                  # a radio mast
m.cyl("glow_red", (AX + 1.4, RY + 5.0, AZ - 1.2), 0.06, 0.12, 8)
for k in range(2):                                                                                          # lifeboats
    m.hull("paint", [(-3.7, RY + 0.4, -3.2 + k * 1.2), (-3.7, RY + 0.4, -2.4 + k * 1.2), (-4.3, RY + 0.4, -3.2 + k * 1.2), (-4.3, RY + 0.4, -2.4 + k * 1.2),
                     (-3.7, RY + 1.0, -3.0 + k * 1.2), (-4.3, RY + 1.0, -3.0 + k * 1.2)], tint=hexc("e0701a"))

# ------------------------------------------------------------------ the crane and the flare boom
CX, CZ = 3.2, 3.2
m.cyl(DARK, (CX, RY, CZ), 0.4, 1.4, 12)
m.box("paint", (CX - 0.3, RY + 1.4, CZ - 0.3), (CX + 0.3, RY + 2.0, CZ + 0.3), bevel=0.03, seg=1, tint=hexc("e0b020"))
YEL = hexc("c79a2e")
for s in (-0.2, 0.2):                                                                                      # a lattice jib
    beam((CX, RY + 1.9, CZ + s), (CX - 3.4, RY + 5.0, CZ - 1.2 + s * 0.3), 0.045, YEL)
beam((CX, RY + 2.5, CZ), (CX - 3.4, RY + 5.2, CZ - 1.2), 0.04, YEL)
for k in range(8):
    t0, t1 = k / 8, (k + 1) / 8
    p = lambda t, s, up: (CX - 3.4 * t, RY + 1.9 + 3.1 * t + up * (0.6 - 0.4 * t), CZ - 1.2 * t + s * (1 - 0.7 * t))
    beam(p(t0, -0.2, 0), p(t1, 0, 1), 0.022, YEL)
    beam(p(t0, 0.2, 0), p(t1, 0, 1), 0.022, YEL)
    beam(p(t0, -0.2, 0), p(t1, 0.2, 0), 0.018, YEL)
beam((CX + 0.2, RY + 2.0, CZ), (CX + 0.5, RY + 3.4, CZ + 0.2), 0.05, YEL)
m.wire(METAL, [(CX + 0.5, RY + 3.4, CZ + 0.2), (CX - 3.4, RY + 5.1, CZ - 1.2)], 0.014, 4)
m.wire(METAL, [(CX - 3.4, RY + 5.0, CZ - 1.2), (CX - 3.4, RY + 2.4, CZ - 1.2)], 0.015, 4)
m.box(DARK, (CX - 3.55, RY + 2.1, CZ - 1.35), (CX - 3.25, RY + 2.4, CZ - 1.05), bevel=0.02, seg=1)
beam((-2.5, RY + 0.3, -3.6), (-2.6, RY + 3.4, -6.3), 0.1, STEEL)                                           # the flare boom
beam((-2.2, RY + 0.3, -3.6), (-2.6, RY + 3.4, -6.3), 0.05, STEEL)
beam((-2.8, RY + 0.3, -3.6), (-2.6, RY + 3.4, -6.3), 0.05, STEEL)
m.cyl("glow_warm", (-2.6, RY + 3.4, -6.3), 0.4, 1.1, 10, r2=0.05, tint=(1.0, 0.7, 0.3))
m.cyl("glow_red", (-2.6, RY + 3.4, -6.3), 0.2, 0.5, 8, r2=0.02, tint=(1.0, 0.4, 0.2))
m.marker("Smoke_Industry_0", (-2.6, RY + 4.8, -6.3))
for p in ((-3.6, 3.6), (3.6, -3.6), (3.6, 3.6), (-3.6, -3.6)):
    m.pipe(METAL, (p[0], RY, p[1]), (p[0], RY + 2.2, p[1]), 0.03, 5)
    m.box("glow_warm", (p[0] - 0.15, RY + 2.2, p[1] - 0.1), (p[0] + 0.15, RY + 2.3, p[1] + 0.1))
m.finish(out)
