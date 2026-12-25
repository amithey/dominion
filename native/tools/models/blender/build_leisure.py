"""Leisure districts, modelled in Blender.   blender -b -P build_leisure.py -- <out.glb> <variant>

Variants (each fills a hex): stadium, park, wharf (fishing wharf). Front is +z. The wharf has its water on +z (the game turns it).
"""
import math
import os
import sys
import random

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, P, hexc
from bl_parts import truck, fan
from bl_civic import lamp, flagpole, tree, bench, gable_roof, ground
from bl_dress import *
from bl_plant import gate_house, storage_tank, bullet, shed, air_unit, vent, pallets, ladder, rail, stockpile, bund, steel_tower

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out = args[0] if args else "leisure.glb"
VAR = args[1] if len(args) > 1 else "stadium"
m = Model("leisure_" + VAR)
rng = random.Random(abs(hash(VAR)) % 1000 + 3)
CONC, CLAD, METAL, DARK, GLASS = "wall_concrete", "cladding", "metal", "steel_dark", "glass"
SEATS = [hexc("c0392b"), hexc("2f6f9e"), hexc("e0b020")]
slab = [(math.cos(math.radians(30 + 60 * k)) * 12.3, math.sin(math.radians(30 + 60 * k)) * 12.3) for k in range(6)]
m.polygon(CONC, slab, -1.6, 1.7)


def ring(role, rx, rz, y0, y1, n=40, tint=(1, 1, 1), skip=None):
    """An elliptical wall ring from y0 to y1 (thin quads)."""
    for k in range(n):
        a0, a1 = math.tau * k / n, math.tau * (k + 1) / n
        if skip and skip(a0):
            continue
        p0 = (math.cos(a0) * rx, math.sin(a0) * rz)
        p1 = (math.cos(a1) * rx, math.sin(a1) * rz)
        m.hull(role, [(p0[0], y0, p0[1]), (p1[0], y0, p1[1]), (p0[0] * 0.97, y0, p0[1] * 0.97), (p1[0] * 0.97, y0, p1[1] * 0.97),
                      (p0[0], y1, p0[1]), (p1[0], y1, p1[1]), (p0[0] * 0.97, y1, p0[1] * 0.97), (p1[0] * 0.97, y1, p1[1] * 0.97)], tint)


if VAR == "stadium":
    m.polygon("turf", [(math.cos(math.radians(30 + 60 * k)) * 11.6, math.sin(math.radians(30 + 60 * k)) * 11.6) for k in range(6)], 0.1, 0.03, tint=hexc("a8a89a"))
    RX, RZ = 9.0, 7.0
    # the pitch with mown stripes, white lines, goals, a centre circle
    m.box("turf", (-4.6, 0.13, -2.9), (4.6, 0.16, 2.9), tint=hexc("4f8a3a"))
    for k in range(8):
        m.box("turf", (-4.6 + k * 1.15, 0.16, -2.9), (-4.6 + k * 1.15 + 0.575, 0.165, 2.9), tint=hexc("5a9a44"))
    for (a, b, c, d) in ((-4.6, -2.9, 4.6, -2.8), (-4.6, 2.8, 4.6, 2.9), (-4.6, -2.9, -4.5, 2.9), (4.5, -2.9, 4.6, 2.9), (-0.05, -2.9, 0.05, 2.9)):
        m.box("paint", (a, 0.165, b), (c, 0.17, d), tint=hexc("f0eee4"))
    m.tube("paint", (0.0, 0.165, 0.0), 0.8, 0.75, 0.005, 24, tint=hexc("f0eee4"))
    for sx in (-1, 1):
        for sz in (-0.5, 0.5):
            m.pipe(METAL, (sx * 4.6, 0.16, sz), (sx * 4.6, 1.0, sz), 0.03, 5)
        m.pipe(METAL, (sx * 4.6, 1.0, -0.5), (sx * 4.6, 1.0, 0.5), 0.03, 5)
        m.pipe(METAL, (sx * 4.6, 1.0, -0.5), (sx * 4.9, 0.16, -0.5), 0.015, 4)
        m.pipe(METAL, (sx * 4.6, 1.0, 0.5), (sx * 4.9, 0.16, 0.5), 0.015, 4)
    # the bowl: terraces of seats in blocks, cut by stairways, a barrier along the front, the odd group of supporters' colours
    BLUE, PALE, NAVY = (0.34, 0.44, 0.56), (0.66, 0.67, 0.66), (0.22, 0.28, 0.38)
    at = lambda a, r, y: (math.cos(a) * RX * r, y, math.sin(a) * RZ * r)
    def arc(role, a0, a1, r0, r1, y0, y1, tint, base=None):
        m.hull(role, [at(a, r, y) for a in (a0, a1) for r in (r0, r1) for y in ((y0 if base is None else base), y1)], tint=tint)
    ROWS, BLOCKS = 9, 20
    for row in range(ROWS):
        r0, r1 = 0.60 + row * 0.038, 0.60 + (row + 1) * 0.038
        y = 0.55 + row * 0.36
        for b in range(BLOCKS):
            a0, a1 = math.tau * b / BLOCKS, math.tau * (b + 1) / BLOCKS
            am = (a0 + a1) / 2
            arc(CONC, a0, a1, r0, r1, 0, y, (0.86, 0.86, 0.84), 0.13)
            for h in range(2):
                p, q = a0 + 0.028 + h * (a1 - a0 - 0.03) / 2, a0 + 0.018 + (h + 1) * (a1 - a0 - 0.03) / 2
                c = NAVY if row in (3, 4) and b % 5 == 0 else (PALE if (b % 10 in (4, 5)) and row > 5 else BLUE)
                t = rng.uniform(0.9, 1.08)
                arc("paint", p, q, r0 + 0.008, r0 + 0.026, y, y + 0.17, tuple(v * t for v in c))
                arc("paint", p, q, r0 + 0.026, r0 + 0.034, y, y + 0.32, tuple(v * t * 0.9 for v in c))
    ring(CONC, RX * 0.6, RZ * 0.6, 0.13, 0.95, 40, tint=(0.95, 0.95, 0.93))
    TOP = 0.55 + ROWS * 0.36
    # the outside: leaning ribs, a glazed concourse, railed decks between, open entrances below
    ring(CONC, RX * 0.945, RZ * 0.945, 0.13, TOP + 0.35, 40, tint=(0.8, 0.8, 0.79))
    N = 40
    for k in range(N):
        a, a1 = math.tau * k / N, math.tau * (k + 1) / N
        w = 0.013
        m.hull(CONC, [at(a + s * w, r, y) for s in (-1, 1) for r, y in ((0.95, 0.13), (1.02, 0.13), (0.95, TOP + 0.5), (1.10, TOP + 0.5), (1.03, 2.2))], tint=(1.05, 1.04, 1.0))
        arc("dark", a + 0.02, a1 - 0.02, 0.946, 0.95, 0.13, 1.75, (1, 1, 1))
        arc(CONC, a, a1, 0.94, 1.035, 1.85, 2.05, (0.98, 0.98, 0.95))
        t = rng.uniform(0.7, 1.05)
        arc(GLASS, a + 0.022, a1 - 0.022, 0.95, 0.956, 2.3, 3.3, (t, t, t))
        arc(METAL, a, a1, 0.95, 0.962, 2.75, 2.8, (1, 1, 1))
        arc(CONC, a, a1, 0.94, 1.09, TOP + 0.3, TOP + 0.5, (0.98, 0.98, 0.95))
        m.pipe(METAL, at(a, 1.08, TOP + 1.1), at(a1, 1.08, TOP + 1.1), 0.025, 4)
        m.pipe(METAL, at(a, 1.08, TOP + 0.5), at(a, 1.08, TOP + 1.1), 0.025, 4)
    # a roof hung from trusses over the far half, open above the pitch
    for k in range(N // 2 + 1):
        a = math.pi + math.pi * k / (N // 2)
        out_, mid, tip = at(a, 1.09, TOP + 0.4), at(a, 0.98, TOP + 3.0), at(a, 0.62, TOP + 2.35)
        m.pipe(METAL, out_, mid, 0.06, 6)
        m.pipe(METAL, mid, tip, 0.05, 6)
        m.pipe(METAL, at(a, 1.0, TOP + 2.0), at(a, 0.8, TOP + 2.35), 0.035, 5)
        m.pipe(METAL, out_, at(a, 1.0, TOP + 2.0), 0.035, 5)
        for q in range(4):
            m.pipe(METAL, at(a, 0.98 - q * 0.09, TOP + 3.0 - q * 0.16), at(a, 0.935 - q * 0.09, TOP + 2.05 + q * 0.1), 0.02, 4)
        if k < N // 2:
            a1 = a + math.pi / (N // 2)
            t = 0.94 + 0.07 * (k % 3)
            for r0, r1, y0, y1 in ((1.03, 0.98, TOP + 3.02, TOP + 3.1), (0.98, 0.80, TOP + 3.08, TOP + 2.78), (0.80, 0.62, TOP + 2.78, TOP + 2.46)):
                m.hull(CLAD, [at(q, r, y + d) for q in (a, a1) for r, y in ((r0, y0), (r1, y1)) for d in (0, 0.06)], tint=(0.95 * t, 0.98 * t, t))
    # the scoreboard on the open side, light towers braced like cranes, turnstiles, a forecourt
    for x in (-1.7, 1.7):
        m.pipe(METAL, (x, 0.13, 6.75), (x, TOP + 2.6, 6.75), 0.09, 8)
    m.box(DARK, (-2.2, TOP + 0.9, 6.6), (2.2, TOP + 2.7, 6.9), bevel=0.03, seg=1)
    for k in range(3):
        m.box("glow_dim", (-1.9 + k * 1.3, TOP + 1.2, 6.57), (-0.9 + k * 1.3, TOP + 2.2, 6.6))
    sign(m, -2.1, 2.1, TOP + 1.0, TOP + 1.9, 6.9, (0.22, 0.28, 0.38), "STADIUM")
    for px, pz in ((-8.3, -6.4), (8.3, -6.4), (-8.3, 6.4), (8.3, 6.4)):
        steel_tower(m, px, pz, 9.4, 1.1, 0.55, hexc("8f979b"), leg=0.055)
        yaw = math.atan2(-px, -pz)
        with m.frame((px, 9.4, pz), yaw=yaw):
            m.box(DARK, (-1.0, 0.0, -0.1), (1.0, 1.5, 0.05))
            for q in range(5):
                for r_ in range(3):
                    m.box("glow_warm", (-0.88 + q * 0.37, 0.14 + r_ * 0.45, 0.05), (-0.62 + q * 0.37, 0.42 + r_ * 0.45, 0.09))
    canopy(m, -3.4, 3.4, 6.9, 8.4, 2.5)
    for k in range(5):                                                                                       # turnstiles under it
        m.box(METAL, (-2.9 + k * 1.4, 0.1, 7.3), (-2.6 + k * 1.4, 1.1, 8.1), bevel=0.02, seg=1)
        m.pipe(METAL, (-2.6 + k * 1.4, 0.85, 7.7), (-1.9 + k * 1.4, 0.85, 7.7), 0.025, 5)
    newsstand(m, 5.6, 8.0)
    newsstand(m, -5.6, 8.0, (0.34, 0.24, 0.2))
    flagpole(m, 7.4, 7.2, 7.5)
elif VAR == "park":
    ground(m, lawns=False, pave=hexc("b8b6a2"))
    m.polygon("turf", [(math.cos(math.radians(30 + 60 * k)) * 11.4, math.sin(math.radians(30 + 60 * k)) * 11.4) for k in range(6)], 0.13, 0.03, tint=hexc("6a9a50"))
    for k in range(6):                                                                                       # paths radiating from a fountain
        a = math.radians(30 + 60 * k + 30)
        for s in range(7):
            m.box("gravel", (math.cos(a) * (2.6 + s * 1.3) - 0.5, 0.15, math.sin(a) * (2.6 + s * 1.3) - 0.5), (math.cos(a) * (2.6 + s * 1.3) + 0.5, 0.17, math.sin(a) * (2.6 + s * 1.3) + 0.5), yaw=-a)
    m.cyl("stone", (0.0, 0.13, 0.0), 2.4, 0.5, 28)
    m.tube("stone", (0.0, 0.63, 0.0), 2.5, 2.2, 0.1, 28, tint=(1.1, 1.1, 1.1))
    m.cyl("glass", (0.0, 0.6, 0.0), 2.2, 0.03, 28, tint=(0.7, 1.1, 1.5))
    m.cyl("stone", (0.0, 0.64, 0.0), 0.5, 0.5, 12)
    m.cyl("stone", (0.0, 1.14, 0.0), 0.2, 1.3, 10)
    m.lathe("stone", (0.0, 2.4, 0.0), [(0.0, 0.0), (0.8, 0.0), (0.9, 0.12), (0.4, 0.26), (0.0, 0.26)], 16)
    for k in range(8):
        a = math.tau * k / 8
        m.pipe("glass", (math.cos(a) * 0.3, 2.65, math.sin(a) * 0.3), (math.cos(a) * 1.4, 0.7, math.sin(a) * 1.4), 0.015, 4)
    # a bandstand
    BX, BZ = 6.0, -5.0
    m.cyl("stone", (BX, 0.13, BZ), 2.2, 0.5, 8)
    for k in range(8):
        a = math.tau * k / 8
        m.pipe("wood", (BX + math.cos(a) * 1.9, 0.63, BZ + math.sin(a) * 1.9), (BX + math.cos(a) * 1.9, 3.1, BZ + math.sin(a) * 1.9), 0.07, 6)
    m.cyl("roof_slate", (BX, 3.1, BZ), 2.4, 1.3, 8, r2=0.0)
    m.pipe("gold", (BX, 4.4, BZ), (BX, 5.0, BZ), 0.04, 6, r2=0.012)
    m.tube("wood", (BX, 0.63, BZ), 1.95, 1.9, 0.9, 8, tint=(0.9, 0.85, 0.75))
    # a pond with a bridge and ducks
    m.cyl("glass", (-5.8, 0.13, 4.6), 2.8, 0.05, 28, tint=(0.7, 1.1, 1.5))
    m.tube("stone", (-5.8, 0.1, 4.6), 2.95, 2.75, 0.12, 28)
    for sx in (-1, 1):
        m.wire("wood", [(-7.9 + 0.0, 0.5, 4.6 + sx * 0.5), (-5.8, 1.1, 4.6 + sx * 0.5), (-3.7, 0.5, 4.6 + sx * 0.5)], 0.04, 6)
    m.box("wood", (-7.9, 0.45, 4.2), (-3.7, 0.52, 5.0), bevel=0.01, seg=1)
    for k in range(4):
        m.dome("paint", (-6.4 + k * 0.9, 0.18, 3.2 + (k % 2) * 1.4), 0.16, 0.1, 8, 2, tint=hexc("cfc9b8"))
        m.dome("paint", (-6.25 + k * 0.9, 0.24, 3.2 + (k % 2) * 1.4), 0.07, 0.12, 6, 2, tint=hexc("4a5a48"))
    for k in range(22):                                                                                      # reeds round the edge, stones in the bank
        a = math.tau * k / 22
        if abs(math.sin(a)) > 0.35:
            px, pz = -5.8 + math.cos(a) * 2.9, 4.6 + math.sin(a) * 2.9
            for q in range(4):
                m.pipe("leaf", (px + q * 0.09, 0.1, pz), (px + q * 0.13, rng.uniform(0.6, 1.1), pz + rng.uniform(-0.15, 0.15)), 0.018, 3, tint=(0.38, 0.42, 0.22))
        else:
            boulder(m, -5.8 + math.cos(a) * 3.0, 4.6 + math.sin(a) * 3.0, rng.uniform(0.22, 0.4), k)
    # a playground, benches, flower beds, trees and lamps
    m.box("sandbag", (2.8, 0.13, 5.0), (5.6, 0.28, 7.6), tint=hexc("e0d0a0"))
    for sx in (3.4, 5.0):
        m.pipe("paint", (sx, 0.13, 6.0), (sx, 2.4, 6.0), 0.05, 6, tint=hexc("c0392b"))
    m.pipe("paint", (3.4, 2.4, 6.0), (5.0, 2.4, 6.0), 0.04, 6, tint=hexc("c0392b"))
    for sx in (3.7, 4.7):
        m.wire("paint", [(sx, 2.4, 6.0), (sx, 0.7, 6.0)], 0.01, 4, tint=hexc("2f6f9e"))
        m.box("wood", (sx - 0.2, 0.6, 5.9), (sx + 0.2, 0.7, 6.1), tint=hexc("2f6f9e"))
    for fx, fz in ((-2.4, -6.4), (2.4, -7.4), (-7.4, -2.6), (7.4, 1.4)):                                     # planted beds
        bed(m, fx, fz, 2.4, 1.5, rng)
    hedge(m, (4.2, -7.6), (7.8, -7.4), 0.8, rng)
    hedge(m, (-7.6, -5.2), (-4.4, -7.8), 0.8, rng)
    hedge(m, (7.9, 3.4), (5.9, 7.0), 0.8, rng)
    newsstand(m, -2.6, 7.8)
    for k in range(6):
        a = math.radians(30 + 60 * k + 30)
        bench(m, math.cos(a) * 4.4, math.sin(a) * 4.4, -a + math.pi / 2)
    for i, (px, pz) in enumerate(((-7.0, -4.4), (8.0, -2.0), (7.2, 5.0), (-3.6, -7.4), (0.0, 8.2), (-8.2, 0.4), (3.6, -7.6), (-3.4, 7.2), (4.0, 7.6), (-4.2, -3.6), (3.6, 2.6))):
        tree(m, px, pz, 2.2 + (i * 7 % 5) * 0.28, 1.0 + (i * 3 % 4) * 0.14)
    for k in range(6):
        a = math.radians(30 + 60 * k)
        lamp(m, math.cos(a) * 9.8, math.sin(a) * 9.8)
else:   # wharf
    m.box("wood", (-1.6, 0.1, -2.0), (1.6, 0.4, 11.0), bevel=0.01, seg=1, tint=hexc("a08060"))
    for k in range(24):
        m.box("wood", (-1.6, 0.4, -1.9 + k * 0.55), (1.6, 0.43, -1.9 + k * 0.55 + 0.46), tint=hexc("8a6a48") if k % 2 else hexc("9a7a58"))
    for z in range(-1, 11, 2):
        for sx in (-1.5, 1.5):
            m.cyl("wood", (sx, -1.5, z), 0.15, 2.0, 8, tint=hexc("5a4232"))
            m.cyl("wood", (sx, 0.4, z), 0.19, 0.5, 8, tint=hexc("4a3222"))
    # the net store, tarred boards on a stone footing
    m.box("stone", (-8.1, 0.0, -8.1), (-2.5, 0.6, -2.9), bevel=0.03, seg=1)
    m.box("wood", (-8.0, 0.5, -8.0), (-2.6, 3.0, -3.0), tint=(0.42, 0.38, 0.35))
    for side, (fr, length) in zip("flrb", sides(m, -8.0, -2.6, -8.0, -3.0)):
        with fr:
            for k in range(int(length / 0.3)):
                t = rng.uniform(0.72, 1.12)
                m.box("wood", (-length / 2 + k * 0.3, 0.6, 0.0), (-length / 2 + k * 0.3 + 0.275, 3.0, 0.035), tint=(0.50 * t, 0.45 * t, 0.41 * t))
            if side in "lr":
                m.box("dark", (-0.5, 1.4, 0.03), (0.5, 2.4, 0.045))
                m.box(GLASS, (-0.45, 1.45, 0.045), (0.45, 2.35, 0.06))
                m.box(PAINT, (-0.6, 1.3, 0.03), (0.6, 1.4, 0.14), tint=hexc("d5d2c6"))
                m.box(PAINT, (-0.025, 1.4, 0.05), (0.025, 2.4, 0.08), tint=hexc("d5d2c6"))
    gable_roof(m, -8.0, -2.6, -8.0, -3.0, 3.0, 1.8, overhang=0.4, role="roof_slate")
    for sx in (-8.0, -2.6):                                                                                  # gable boards
        m.hull("wood", [(sx + d, y, z) for d in (-0.04, 0.04) for y, z in ((3.0, -7.9), (3.0, -3.1), (4.65, -5.5))], tint=(0.46, 0.42, 0.38))
    m.box("dark", (-6.4, 0.2, -2.98), (-4.2, 2.5, -2.95))
    for s, x0 in ((-1, -7.5), (1, -4.15)):                                                                   # sliding doors run back
        m.box("wood", (x0, 0.2, -2.95), (x0 + 1.05, 2.5, -2.86), tint=(0.34, 0.40, 0.42))
        m.pipe("wood", (x0 + 0.08, 0.3, -2.84), (x0 + 0.97, 2.4, -2.84), 0.04, 4, tint=(0.34, 0.40, 0.42))
    m.box(DARK, (-7.6, 2.52, -2.95), (-3.0, 2.6, -2.84))
    # the fish hall with its ice hoist and loading deck, a slipway crane, racks of drying nets, pots and boxes
    shed(m, 2.2, 7.6, -8.0, -4.2, 3.4, wall=hexc("a3aeb0"), roof=hexc("6f7a80"), rise=1.1, door=4.9)
    m.box(CONC, (2.0, 0.0, -4.2), (7.8, 0.45, -2.8), bevel=0.03, seg=1)
    canopy(m, 2.1, 7.7, -4.2, -2.7, 2.7)
    sign(m, 3.2, 6.6, 3.05, 3.6, -4.14, (0.2, 0.3, 0.36), "FISH MARKET")
    for k in range(9):
        with m.frame((2.5 + (k % 5) * 0.95, 0.45, -3.5), yaw=rng.uniform(-0.2, 0.2)):
            for q in range(1 + k % 3):
                m.box(PAINT, (-0.32, q * 0.22, -0.22), (0.32, q * 0.22 + 0.2, 0.22), bevel=0.02, seg=1, tint=(hexc("4f7486"), hexc("b8b4a6"), hexc("8a5a4a"))[k % 3])
    for k in range(3):                                                                                       # net racks
        z = -1.4 + k * 1.0
        for x in (-8.0, -5.4, -2.8):
            m.pipe("wood", (x, 0.0, z), (x, 1.9, z), 0.05, 5, tint=(0.6, 0.55, 0.5))
        m.pipe("wood", (-8.0, 1.85, z), (-2.8, 1.85, z), 0.04, 5, tint=(0.6, 0.55, 0.5))
        if k < 2:
            m.grid("net", -7.9, -2.9, z - 0.26, z + 0.26, lambda x, zz, z=z: 1.9 - abs(zz - z) * 4.6 + 0.12 * fbm(x * 2.0, zz * 5.0, z), 22, 8, tint=(0.55, 0.75, 0.72))
    for k in range(12):                                                                                      # lobster pots
        px, pz, py = 6.0 + (k % 4) * 0.72, -1.2 + (k // 4 % 2) * 0.62, 0.05 + (0.42 if k > 7 else 0.0)
        with m.frame((px, py, pz)):
            m.box(DARK, (-0.3, 0.0, -0.24), (0.3, 0.04, 0.24))
            for q in (-0.28, 0.0, 0.28):
                loop = [(q, 0.02 + math.sin(math.pi * j / 6) * 0.36, math.cos(math.pi * j / 6) * 0.23) for j in range(7)]
                for a, b in zip(loop, loop[1:]):
                    m.pipe("wood", a, b, 0.018, 4, tint=(0.7, 0.62, 0.5))
            for j in range(1, 6):
                m.pipe("net", (-0.28, 0.02 + math.sin(math.pi * j / 6) * 0.36, math.cos(math.pi * j / 6) * 0.23), (0.28, 0.02 + math.sin(math.pi * j / 6) * 0.36, math.cos(math.pi * j / 6) * 0.23), 0.012, 3)
    m.cyl(METAL, (1.1, 0.43, 2.2), 0.16, 2.6, 10)                                                             # a small jib crane on the pier
    m.pipe(PAINT, (1.1, 2.9, 2.2), (3.3, 3.7, 2.6), 0.07, 6, tint=hexc("b98a3a"))
    m.pipe(PAINT, (1.1, 1.8, 2.2), (2.2, 3.25, 2.4), 0.05, 6, tint=hexc("b98a3a"))
    m.pipe(METAL, (3.3, 3.65, 2.6), (3.3, 1.8, 2.6), 0.012, 4)
    m.cyl(DARK, (3.3, 1.6, 2.6), 0.1, 0.22, 8)
    # two trawlers alongside
    for bx, bz, bl, col in ((-2.9, 4.6, 6.4, "3f5f73"), (3.1, 6.6, 5.6, "7a3f36")):
        N = 18
        secs, deckl = [], []
        for i in range(N + 1):
            s = i / N
            hw = 0.98 * min(1.0, 0.72 + s * 0.9) * (1.0 - max(0.0, (s - 0.62) / 0.38) ** 2.2)
            hw = max(hw, 0.03)
            z = bz - bl / 2 + bl * s
            g = 0.95 + 0.75 * max(0.0, s - 0.45) ** 1.6 * 2.0
            secs.append([(bx - hw, g, z), (bx - hw * 0.94, 0.45, z), (bx - hw * 0.55, -0.25, z), (bx, -0.5, z), (bx + hw * 0.55, -0.25, z), (bx + hw * 0.94, 0.45, z), (bx + hw, g, z)])
            deckl.append([(bx - hw * 0.96, g - 0.22, z), (bx + hw * 0.96, g - 0.22, z)])
        m.loft(PAINT, secs, outward_from=(bx, 0.45, bz), tint=hexc(col))
        m.loft("wood", deckl, outward_from=(bx, -2.0, bz), tint=(0.66, 0.6, 0.52))
        for a, b in zip(secs, secs[1:]):
            for q in (0, 6):
                m.pipe("wood", a[q], b[q], 0.05, 4, tint=(0.8, 0.75, 0.66))
        cz = bz + bl * 0.12                                                                                   # wheelhouse forward, working deck aft
        m.box(PAINT, (bx - 0.6, 0.8, cz - 0.6), (bx + 0.6, 2.5, cz + 0.55), bevel=0.05, seg=1, tint=hexc("d6d2c4"))
        m.box(PAINT, (bx - 0.72, 2.5, cz - 0.72), (bx + 0.72, 2.6, cz + 0.72), bevel=0.03, seg=1, tint=hexc(col))
        for k in range(3):
            m.box("dark", (bx - 0.5 + k * 0.35, 1.8, cz + 0.55), (bx - 0.2 + k * 0.35, 2.25, cz + 0.57))
            for sx in (-1, 1):
                m.box(GLASS, (bx + sx * 0.6 - 0.012, 1.8, cz - 0.5 + k * 0.35), (bx + sx * 0.6 + 0.012, 2.25, cz - 0.2 + k * 0.35))
        m.pipe(METAL, (bx, 2.6, cz), (bx, 4.6, cz), 0.045, 6)
        m.box(METAL, (bx - 0.45, 3.7, cz - 0.03), (bx + 0.45, 3.76, cz + 0.03))
        az = bz - bl * 0.36                                                                                   # the stern gantry and net drum
        for sx in (-0.65, 0.65):
            m.pipe(PAINT, (bx + sx, 0.8, az), (bx + sx, 2.7, az), 0.055, 6, tint=hexc("b98a3a"))
        m.pipe(PAINT, (bx - 0.65, 2.7, az), (bx + 0.65, 2.7, az), 0.055, 6, tint=hexc("b98a3a"))
        m.pipe(METAL, (bx, 4.4, cz), (bx, 2.7, az), 0.015, 4)
        m.pipe("net", (bx - 0.45, 1.1, az + 0.6), (bx + 0.45, 1.1, az + 0.6), 0.32, 12, tint=(0.5, 0.75, 0.7))
        for k in range(4):
            m.tube("dark", (bx + (0.99 if bx < 0 else -0.99), 0.42, bz - 1.5 + k * 0.9), 0.2, 0.1, 0.1, 10)
    for k in range(4):
        m.pipe("wood", (-1.6, 0.4, 1.0 + k * 2.4), (-1.6, 1.9, 1.0 + k * 2.4), 0.05, 5)
        m.box("glow_warm", (-1.68, 1.9, 0.92 + k * 2.4), (-1.52, 2.02, 1.08 + k * 2.4))
    tree(m, 7.6, -8.0, 2.2, 1.0)
    flagpole(m, -8.6, -1.4, 7.0)
m.finish(out)
