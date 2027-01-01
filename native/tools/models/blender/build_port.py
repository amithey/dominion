"""The Port, modelled in Blender.   blender -b -P build_port.py -- <out.glb>

A container quay: rubber fenders, bollards, three bays of corrugated containers stacked up to three high, two ship-to-shore
cranes on rails (one lifting a container over the water, trusses and all), a gabled warehouse with roller doors, a harbour
master's tower, mast lights and yard tractors. The water is on the +z side; the game turns the whole model to face it.
"""
import math
import os
import sys
import random

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, P, hexc
from bl_parts import container
from bl_harbour import quay, tower, mast_lights, tractor, beam, Q, CONC, CLAD, METAL, DARK, GLASS
from bl_dress import *
from bl_plant import gate_house, storage_tank, bullet, shed, air_unit, vent, pallets, ladder, rail, stockpile, bund, steel_tower

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "port.glb"
m = Model("port")
rng = random.Random(4)
TEAL = hexc("2f6f7e")
PAINTS = [hexc(h) for h in ("8a3a2e", "2f5a78", "56703a", "a8782a", "c8c8c0", "6a2f50")]


def quay_crane(x, lifting):
    lxs = (x - 1.7, x + 1.7)
    for lx in lxs:
        for lz in (6.0, 8.2):
            m.box("paint", (lx - 0.17, Q + 0.3, lz - 0.17), (lx + 0.17, 8.6, lz + 0.17), bevel=0.02, seg=1, tint=TEAL)
            m.box("dark", (lx - 0.3, Q, lz - 0.3), (lx + 0.3, Q + 0.4, lz + 0.3), bevel=0.03, seg=1)     # the bogie
        m.box("paint", (lx - 0.15, 8.45, 5.85), (lx + 0.15, 8.75, 8.35), bevel=0.02, seg=1, tint=TEAL)
        beam(m, (lx, 1.8, 6.0), (lx, 7.4, 8.2), 0.05, "paint", TEAL)
        beam(m, (lx, 1.8, 8.2), (lx, 7.4, 6.0), 0.05, "paint", TEAL)
        beam(m, (lx, 3.0, 6.0), (lx, 3.0, 8.2), 0.06, "paint", TEAL)
        # the boom: top and bottom chords, posts and diagonals, out over the water; and the back reach
        beam(m, (lx, 9.0, 3.0), (lx, 9.5, 13.6), 0.09, "paint", TEAL)
        beam(m, (lx, 8.2, 6.0), (lx, 8.55, 13.6), 0.07, "paint", TEAL)
        for k in range(6):
            z0, z1 = 6.0 + k * 1.3, 7.3 + k * 1.3
            yt0, yt1 = 9.0 + (z0 - 3.0) * 0.047, 9.0 + (z1 - 3.0) * 0.047
            beam(m, (lx, yt0 - 0.85, z0), (lx, yt0, z0), 0.035, "paint", TEAL)
            beam(m, (lx, yt0 - 0.85, z0), (lx, yt1, z1), 0.03, "paint", TEAL)
        beam(m, (lx, 9.0, 3.0), (lx, 8.6, 6.0), 0.07, "paint", TEAL)
        beam(m, (lx, 9.0, 3.0), (lx, 7.0, 3.2), 0.04, "paint", TEAL)
    for z in (6.0, 8.2, 13.6):
        beam(m, (lxs[0], 9.0 + (z - 3.0) * 0.047, z), (lxs[1], 9.0 + (z - 3.0) * 0.047, z), 0.07, "paint", TEAL)
    m.box("paint", (x - 1.3, 9.1, 3.3), (x + 1.3, 10.4, 5.5), bevel=0.03, seg=1, tint=hexc("c3c7c2"))    # the machinery house
    m.hull("paint", [(x + a, y, 4.4 + b) for a in (-1.42, 1.42) for y, b in ((10.4, -1.22), (10.4, 1.22), (10.75, 0.0))], tint=hexc("8d9694"))
    for k in range(3):
        m.box("dark", (x - 0.95 + k * 0.7, 9.7, 5.5), (x - 0.5 + k * 0.7, 10.1, 5.52))
        m.box(GLASS, (x - 0.92 + k * 0.7, 9.73, 5.51), (x - 0.53 + k * 0.7, 10.07, 5.535))
    rail(m, [(x - 1.75, 3.0), (x - 1.75, 5.9), (x + 1.75, 5.9), (x + 1.75, 3.0)], 9.05, 0.8, 0.02, 1.0)
    for s_ in (-1, 1):                                                                                   # the apex frame and the stays that hold the boom
        beam(m, (x + s_ * 1.7, 8.7, 6.0), (x + s_ * 0.4, 12.4, 6.6), 0.1, "paint", TEAL)
        beam(m, (x + s_ * 1.7, 8.7, 8.2), (x + s_ * 0.4, 12.4, 6.6), 0.08, "paint", TEAL)
        beam(m, (x + s_ * 0.4, 12.4, 6.6), (x + s_ * 1.7, 9.45, 12.6), 0.035, "paint", TEAL)
        beam(m, (x + s_ * 0.4, 12.4, 6.6), (x + s_ * 1.7, 9.3, 10.0), 0.03, "paint", TEAL)
        beam(m, (x + s_ * 0.4, 12.4, 6.6), (x + s_ * 1.7, 9.0, 3.0), 0.04, "paint", TEAL)
    beam(m, (x - 0.4, 12.4, 6.6), (x + 0.4, 12.4, 6.6), 0.1, "paint", TEAL)
    ladder(m, x - 1.7, 6.0 - 0.17, Q, 8.6, math.pi)
    with m.moving("slide", (x, 7.7, 11.1), (0, 0, 1), speed=0.32 if lifting else 0.25, reach=-1.9):        # the trolley travels between ship and quay
        m.box(DARK, (x - 1.2, 7.7, 10.5), (x + 1.2, 8.2, 11.7), bevel=0.03, seg=1)                          # the trolley
        m.box("paint", (x - 2.9, 6.7, 10.7), (x - 2.2, 7.6, 11.5), bevel=0.03, seg=1, tint=hexc("3a4a54"))   # the driver's cab
        m.box(GLASS, (x - 2.88, 6.9, 11.48), (x - 2.22, 7.5, 11.54))
        drop = 2.8 if lifting else 6.2
        for cx in (-0.7, 0.7):
            m.pipe(DARK, (x + cx, 7.6, 11.1), (x + cx, drop + 0.3, 11.1), 0.02, 4)
        m.box(DARK, (x - 0.9, drop, 10.75), (x + 0.9, drop + 0.3, 11.45), bevel=0.02, seg=1)               # the spreader
        if lifting:
            container(m, x, 11.0, 0.0, PAINTS[3], 2.6, 1.1, 1.25, y0=drop - 1.25)
    m.cyl("glow_red", (x, 9.6, 13.6), 0.08, 0.3, 8)
    for lz in (6.0, 8.2):
        m.box(METAL, (-8.0, Q, lz - 0.05), (8.0, Q + 0.06, lz + 0.05))                                   # the crane rail
        for k in range(17):
            m.box(CONC, (-8.0 + k * 1.0 - 0.1, Q, lz - 0.2), (-8.0 + k * 1.0 + 0.1, Q + 0.03, lz + 0.2))


quay(m, True)
for bay in range(3):                                                                          # container stacks
    for col in range(2):
        for row in range(2):
            cx = -7.2 + bay * 2.9
            cz = -7.4 + col * 2.4 + row * 1.15
            for layer in range(1 + (bay + col + row) % 3):
                container(m, cx + 1.3, cz + 0.55, 0.0, PAINTS[rng.randrange(len(PAINTS))], 2.6, 1.1, 1.25, y0=Q + layer * 1.25)
quay_crane(-3.2, True)
quay_crane(3.4, False)

# the warehouse: corrugated cladding, a gable roof with seams, roller doors and vents
with m.frame((0, Q - 0.1, 0)):
    shed(m, 2.4, 7.8, -8.0, -2.2, 4.0, wall=hexc("9aa39c"), roof=hexc("8a5a44"), rise=1.3, door=5.1)
    for dx in (3.3, 6.9):
        m.box(DARK, (dx - 0.4, 0.1, -2.2), (dx + 0.4, 2.1, -2.12))
    m.box(CLAD, (2.2, 2.95, -2.2), (8.0, 3.05, -1.0), tint=hexc("7c857e"))                       # a loading canopy
    for px in (2.4, 5.1, 7.8):
        m.pipe(METAL, (px, 3.0, -1.1), (px, 3.7, -2.2), 0.03, 4)
    pallets(m, 2.8, -0.3, rng, 4)
tower(m, -6.8, 2.6)
mast_lights(m, [(-7.4, -1.0), (0.0, 2.6), (7.4, 2.6)])
tractor(m, -0.8, 4.4, math.pi / 2)
tractor(m, 5.4, 5.4, math.pi / 2)
m.finish(out)
