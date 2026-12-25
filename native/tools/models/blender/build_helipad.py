"""The Helipad, modelled in Blender.   blender -b -P build_helipad.py -- <out.glb>

A hex apron whose top is at y 0.18 (the game stands helicopters at y 0.18 on the two pads at x = -3.5 and +3.5, z = 0): two
marked and lit pads, an arched hangar with its doors open and lit, an office annex, a control cabin with glass cab and
radar, a fuel point on saddles in a bund, a crash tender, a windsock, floodlights and a front fence. Front is +z.
"""
import math
import os
import sys
import random

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, P, hexc
from bl_parts import lattice, truck, fan, hazard_ring
from bl_dress import *
from bl_plant import gate_house, storage_tank, bullet, shed, air_unit, vent, pallets, ladder, rail
import random
from bl_plant import bund
from bl_parts import container

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "helipad.glb"
m = Model("helipad")
CONC, CLAD, METAL, DARK, GLASS = "wall_concrete", "cladding", "metal", "steel_dark", "glass"
rng = random.Random(41)
TOP = 0.18
WHITE = (1.7, 1.7, 1.6)

slab = [(math.cos(math.radians(30 + 60 * k)) * 12.3, math.sin(math.radians(30 + 60 * k)) * 12.3) for k in range(6)]
m.polygon(CONC, slab, -1.6, 1.6 + TOP)
m.box("pavers", (-8.2, TOP, -4.2), (8.2, TOP + 0.02, 6.4))
m.box("asphalt", (-8.2, TOP, -10.0), (8.2, TOP + 0.02, -4.2))

# ------------------------------------------------------------------ the two pads
for px in (-3.5, 3.5):
    c = (px, TOP, 0.0)
    m.cyl(CONC, c, 2.9, 0.08, 36, tint=(1.15, 1.15, 1.15))
    m.tube("paint", (px, TOP + 0.08, 0.0), 2.6, 2.45, 0.025, 36, tint=hexc("f0eee4"))
    hazard_ring(m, c, 2.1, 2.3, 0.08, 0.095, 20)
    for sx in (-0.65, 0.65):                                                           # the H
        m.box("paint", (px + sx - 0.14, TOP + 0.08, -0.95), (px + sx + 0.14, TOP + 0.105, 0.95), tint=hexc("f0eee4"))
    m.box("paint", (px - 0.5, TOP + 0.08, -0.14), (px + 0.5, TOP + 0.105, 0.14), tint=hexc("f0eee4"))
    for k in range(16):                                                                # edge lights
        a = math.tau * k / 16.0
        m.cyl("glow_warm", (px + math.cos(a) * 2.78, TOP, math.sin(a) * 2.78), 0.07, 0.1, 8)
    for k in range(4):                                                                 # tie-down rings
        a = math.tau * k / 4.0 + math.pi / 4
        m.tube(METAL, (px + math.cos(a) * 1.5, TOP + 0.08, math.sin(a) * 1.5), 0.1, 0.07, 0.02, 10)
    m.box(CONC, (px - 0.05, TOP + 0.02, -4.2), (px + 0.05, TOP + 0.03, -2.9), tint=(1.0, 0.9, 0.3))   # the taxi line to the hangar

# ------------------------------------------------------------------ the hangar: arched, doors open and lit
HZ0, HZ1, HW = -10.8, -3.2, 4.2
m.cut_box(CLAD, (-HW, TOP, HZ0), (HW, 3.73, HZ1), [[(-3.0, TOP - 0.1, HZ1 + 0.2), (3.0, TOP - 0.1, HZ1 + 0.2), (-3.0, 3.4, HZ1 + 0.2), (3.0, 3.4, HZ1 + 0.2),
                                                       (-3.0, TOP - 0.1, HZ1 - 0.5), (3.0, TOP - 0.1, HZ1 - 0.5), (-3.0, 3.4, HZ1 - 0.5), (3.0, 3.4, HZ1 - 0.5)]], bevel=0.03, seg=1)
seam_vault(m, 0.0, HZ0 - 0.2, HZ1 + 0.2, HW + 0.1, 3.73, 1.75, 0.55, tint=(0.92, 0.95, 0.92))
vault_end(m, 0.0, HZ1 - 0.1, HW, 3.73, 1.68)
vault_end(m, 0.0, HZ0 + 0.1, HW, 3.73, 1.68)
for k in range(5):
    for sx in (-1, 1):
        z = HZ0 + 0.9 + k * 1.45
        m.box("dark", (sx * HW - 0.02, 1.4, z - 0.45), (sx * HW + 0.02, 2.5, z + 0.45))
        m.box(GLASS, (sx * HW - 0.035, 1.45, z - 0.41), (sx * HW + 0.035, 2.45, z + 0.41))
        m.hull(CONC, [(sx * (HW + d), y, z + 0.72 + w) for w in (-0.13, 0.13) for d, y in ((0, 0.0), (0.5, 0.0), (0, 3.6), (0.12, 3.6))])
m.box(CONC, (-HW - 0.06, TOP, HZ1 - 0.02), (HW + 0.06, 0.75, HZ1 + 0.07), bevel=0.03, seg=1)
for sx in (-1, 1):                                                                     # the sliding doors stacked either side
    m.box(DARK, (sx * 3.0 - (0.0 if sx > 0 else 1.2), TOP + 0.05, HZ1 + 0.02), (sx * 3.0 + (1.2 if sx > 0 else 0.0), 3.4, HZ1 + 0.12), bevel=0.02, seg=1)
    for k in range(5):
        m.box(METAL, (sx * 3.0 + (0.1 + k * 0.22 if sx > 0 else -1.1 + k * 0.22), TOP + 0.1, HZ1 + 0.12), (sx * 3.0 + (0.16 + k * 0.22 if sx > 0 else -1.04 + k * 0.22), 3.35, HZ1 + 0.14))
m.box("hazard", (-3.1, 3.4, HZ1), (3.1, 3.55, HZ1 + 0.2))
m.box("dark", (-3.0, TOP, HZ1 - 0.5), (3.0, 3.4, HZ1 - 0.45))
m.box("glow_warm", (-2.7, 3.2, HZ1 - 0.6), (2.7, 3.28, HZ1 - 0.1))
for k in range(3):
    m.box("glow_warm", (-2.0 + k * 2.0, 2.2, HZ1 + 0.0), (-1.6 + k * 2.0, 2.3, HZ1 + 0.04))
for k in range(3):
    vent(m, 0.0, 5.42, -9.2 + k * 2.2, 0.35, 0.18)
m.box(CLAD, (HW, TOP, -8.4), (HW + 2.2, 2.7, -5.4), bevel=0.03, seg=1)                  # the office annex
deck(m, HW + 0.05, HW + 2.25, -8.45, -5.35, 2.7, rng, units=1, vents=1, hatch=False, par=0.3)
split_ac(m, HW + 2.2, 1.6, -7.4, math.pi / 2)
for k in range(2):
    m.box(GLASS, (HW + 0.2 + k * 1.0, 1.0, -5.42), (HW + 1.0 + k * 1.0, 2.1, -5.36))
m.pipe(METAL, (-HW + 0.8, TOP, HZ1 + 0.4), (-HW + 0.8, 6.0, HZ1 + 0.4), 0.04, 6)         # the flag
m.box("banner", (-HW + 0.82, 4.9, HZ1 + 0.4), (-HW + 0.84, 5.9, HZ1 + 1.4))

# ------------------------------------------------------------------ the control cabin
control_cab(m, 7.4, -3.4, 5.0, 1.0, 0.66, TOP)
# ------------------------------------------------------------------ fuel point: a tank on saddles in a bund, a dispenser
m.box(CONC, (5.4, TOP, -0.9), (7.9, 0.55, 3.0), bevel=0.03, seg=1)                      # the bund
m.box("asphalt", (5.55, 0.5, -0.75), (7.75, 0.52, 2.85))
bullet(m, 6.7, 1.05, 2.4, 0.62, math.pi / 2, y0=0.5)
bund(m, 5.4, 7.9, -0.9, 3.0, 0.75)
m.box("paint", (8.0, TOP, 0.6), (8.5, 1.6, 1.1), bevel=0.04, seg=1, tint=hexc("c83a2e"))   # the dispenser
m.box("glow_green", (8.05, 1.2, 1.1), (8.45, 1.4, 1.14))
m.wire("dark", [(8.5, 1.1, 0.85), (8.9, 0.8, 0.85), (8.9, 0.35, 1.2), (8.5, 0.3, 1.4)], 0.025, 6)

# ------------------------------------------------------------------ a windsock, floodlights, a low fence, a hydrant
m.pipe(METAL, (-7.4, TOP, 3.6), (-7.4, 5.2, 3.6), 0.05, 8)
for k in range(4):
    m.pipe("paint", (-7.4 + k * 0.62, 5.2 - k * 0.05, 3.6), (-7.4 + (k + 1) * 0.62, 5.15 - k * 0.07 - 0.05, 3.6), 0.34 - k * 0.06, 12, tint=hexc("f08030") if k % 2 == 0 else hexc("f0eee4"), r2=0.34 - (k + 1) * 0.06)
for p, a in (((-8.0, 5.8), 2.4), ((8.0, 5.8), -2.4), ((-8.0, -5.6), 0.7)):
    floodlight(m, p[0], p[1], 5.2, a)
pallets(m, -7.4, -6.8, rng, 2)
container(m, -6.6, -8.6, 0.0, hexc("5d6a4a"), 2.6, 1.3, 1.8, TOP)
for i in range(14):
    fx = -8.1 + i * 1.25
    m.pipe(METAL, (fx, TOP, 6.2), (fx, 1.3, 6.2), 0.03, 6)
for y in (0.5, 1.0):
    m.pipe(DARK, (-8.1, y, 6.2), (8.1, y, 6.2), 0.025, 5)
m.cyl("paint", (3.0, TOP, 3.4), 0.12, 0.6, 8, tint=hexc("c83a2e"))
m.cyl("paint", (3.0, TOP + 0.6, 3.4), 0.16, 0.1, 8, tint=hexc("c83a2e"))
m.finish(out)
