"""National projects beyond the six great works (native/godot/scripts/national_projects.gd), modelled in Blender.
python build_national_projects.py -- <out.glb> <dam|nuclear|energy|solar|port|airport|industry|farm|road|homes|mine>

  dam       an arched gravity dam between rock shoulders: a lake behind, three spillways running, the powerhouse below
  nuclear   two reactor buildings, a turbine hall and a cooling tower
  energy    a gas terminal: domed tanks, a process train, a flare, a pipeline leaving the yard
  solar     rows of panels, two wind turbines, a battery yard
  port      a deep-water berth: a container ship at the quay, two gantry cranes, stacks
  airport   a terminal under one sweeping roof, its piers, two airliners, a control tower
  industry  a chip or factory campus: long clean halls, a glazed link, scrubbers, a chimney line
  farm      a canal with a sluice, fields in strips, circles of pivot irrigation, silos
  road      a cable-stayed bridge over a river, with traffic
  homes     a new quarter: terraces and towers round a green, one still going up
  mine      an open pit in benches, a haul road with trucks, a headframe, the concentrator
Front is +z; metres; the yard is at y 0.1 and everything stays within 9.6 m of the middle.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, hexc
from bl_parts import container, truck
import bl_plant as pl
from bl_civic import tree, lamp, flagpole, bench
from bl_dress import curtain, deck, floodlight, rock, boulder, hedge

args = sys.argv[sys.argv.index("--") + 1:]
out, kind = args[0], args[1]
m = Model("work_" + kind)
rng = random.Random(77)
CONC, CLAD, METAL, DARK, GLASS, PAINT = "wall_concrete", "cladding", "metal", "steel_dark", "glass", "paint"
WHITE, PALE, GREY, STEEL = hexc("eceeea"), hexc("d4d8d6"), hexc("9aa2a6"), hexc("aeb6ba")
BLUE, RED, SAND = hexc("2f62a8"), hexc("b8372c"), hexc("cdbb93")
WATER = (0.5, 1.4, 1.8)


def ring(cx, y, cz, r, n, turn=0.0):
    return [(cx + math.cos(turn + math.tau * k / n) * r, y, cz + math.sin(turn + math.tau * k / n) * r) for k in range(n)]


def arc(cx, cz, r, a0, a1, y, n=24):
    return [(cx + math.sin(a0 + (a1 - a0) * k / n) * r, y, cz + math.cos(a0 + (a1 - a0) * k / n) * r) for k in range(n + 1)]


def block(x0, x1, z0, z1, h, tint=WHITE, storey=1.5, units=1, glass=True, y0=0.1):
    """A block on a plinth, glazed on three sides, with its machinery on a flat roof."""
    m.box(CONC, (x0 - 0.1, y0, z0 - 0.1), (x1 + 0.1, y0 + 0.5, z1 + 0.1), bevel=0.03, seg=1)
    m.box(CLAD, (x0, y0 + 0.5, z0), (x1, h, z1), bevel=0.03, seg=1, tint=tint)
    if glass:
        for yaw, at, span in ((0.0, ((x0 + x1) / 2, 0, z1), x1 - x0), (math.pi / 2, (x1, 0, (z0 + z1) / 2), z1 - z0), (-math.pi / 2, (x0, 0, (z0 + z1) / 2), z1 - z0)):
            with m.frame(at, yaw=yaw):
                curtain(m, span - 0.5, y0 + 0.8, h - 0.3, storey, 1.0, (0.9, 1.05, 1.15), WHITE, rng)
    deck(m, x0, x1, z0, z1, h, rng, units=units, vents=2, duct=False)


def car(x, y, z, yaw, tint):
    with m.frame((x, y, z), yaw=yaw):
        m.box(PAINT, (-0.5, 0.1, -0.22), (0.5, 0.32, 0.22), bevel=0.05, seg=1, tint=tint)
        m.box("dark", (-0.28, 0.32, -0.19), (0.25, 0.48, 0.19), bevel=0.05, seg=1)


# ---------------------------------------------------------------- the dam
def dam():
    """The wall is an arc bowed toward the lake (-z); the river leaves at the front."""
    cz, r0, half, top = 6.4, 9.0, 0.74, 7.2
    n = 28
    back = [(0.0, 1.0), (0.0, 0.0)]
    crest_in, crest_out = arc(0, cz, -r0 - 0.35, -half, half, top, n), arc(0, cz, -r0 + 0.45, -half, half, top, n)
    foot_in, foot_out = arc(0, cz, -r0 - 0.5, -half, half, 0.05, n), arc(0, cz, -r0 + 3.1, -half, half, 0.05, n)
    mid_out = arc(0, cz, -r0 + 1.0, -half, half, 4.9, n)
    for k in range(n):                                              # monoliths with a joint between them
        shade = (1.08, 1.07, 1.03) if k % 2 else (1.0, 0.99, 0.96)
        m.hull(CONC, [p[j] for p in (crest_in, crest_out, foot_in, foot_out, mid_out) for j in (k, k + 1)], tint=shade)
    for row, up in ((crest_out, 0.0), (crest_in, 0.0)):             # parapets and lamps along the road on the crest
        for a, b in zip(row, row[1:]):
            m.hull(CONC, [(a[0], top, a[2]), (b[0], top, b[2]), (a[0], top + 0.32, a[2]), (b[0], top + 0.32, b[2]), (a[0], top, a[2] + 0.08), (b[0], top, b[2] + 0.08), (a[0], top + 0.32, a[2] + 0.08), (b[0], top + 0.32, b[2] + 0.08)])
    for k in range(2, n, 5):
        x, _, z = crest_out[k]
        m.pipe(METAL, (x, top, z), (x, top + 1.3, z), 0.035, 6)
        m.box("glow_warm", (x - 0.12, top + 1.26, z - 0.06), (x + 0.12, top + 1.34, z + 0.06))
    # the lake
    shore = [(p[0], 6.0, -8.1 - 0.9 * math.cos(p[0] / 6.4 * 1.5)) for p in crest_in]
    m.loft(GLASS, [[(x, 6.0, z) for x, _, z in crest_in], shore], outward_from=(0, -20, -6), tint=WATER)
    # rock shoulders that hold the wall and the lake
    for s in (-1, 1):
        for x, z, r, h in ((7.0, -1.2, 2.3, 8.2), (6.9, -4.2, 2.4, 7.4), (4.6, -7.3, 1.9, 6.7), (7.6, 1.8, 1.7, 4.4), (7.9, 4.0, 1.2, 2.0)):
            pts = []
            for q, k in ((1.0, 0.0), (0.9, 0.45), (0.62, 0.82), (0.3, 1.0)):
                for a in range(9):
                    t = math.tau * a / 9 + q
                    w = 1.0 + 0.14 * math.sin(a * 2.3 + x + q * 5)
                    pts.append((s * x + math.cos(t) * r * q * w, 0.05 + h * k, z + math.sin(t) * r * q * w))
            m.hull("stone", pts, tint=(0.62, 0.57, 0.50))
        for x, z, y in ((7.0, -1.2, 8.1), (6.9, -4.0, 7.3), (7.7, 1.9, 4.3)):
            with m.frame((s * x, y, z)):
                tree(m, 0, 0, 1.5, 0.7)
    for x in (-2.6, 0.0, 2.6):                                        # rear shore closes the lake
        boulder(m, x, -8.6, 1.0, seed=x)
    m.hull("stone", [(-5.0, 0.05, -9.2), (5.0, 0.05, -9.2), (-5.4, 0.05, -7.9), (5.4, 0.05, -7.9), (-4.4, 6.3, -9.0), (4.4, 6.3, -9.0), (-4.6, 6.1, -8.3), (4.6, 6.1, -8.3)], tint=(0.62, 0.57, 0.50))
    # three spillways: gates, piers, white water
    for i in (-1, 0, 1):
        x = i * 1.55
        zc = cz - math.sqrt(r0 ** 2 - x ** 2)
        for s in (-1, 1):
            m.box(CONC, (x + s * 0.62 - 0.1, 4.4, zc - 0.6), (x + s * 0.62 + 0.1, top + 0.9, zc + 1.5), tint=(1.1, 1.1, 1.06))
        m.box(PAINT, (x - 0.52, top - 0.1, zc + 0.5), (x + 0.52, top + 0.85, zc + 0.64), tint=RED)
        m.box(DARK, (x - 0.75, top + 0.9, zc - 0.1), (x + 0.75, top + 1.15, zc + 0.9), bevel=0.02, seg=1)
        fall = [(6.3, 0.62), (5.6, 1.05), (4.2, 1.6), (2.4, 2.5), (1.0, 3.5), (0.35, 4.6)]
        m.loft(PAINT, [[(x + u, y, zc + d) for u in (-0.5, -0.25, 0.0, 0.25, 0.5)] for y, d in fall], outward_from=(x, 0, zc - 3), tint=(1.05, 1.12, 1.16))
        for q in range(7):
            m.geodome(PAINT, (x + rng.uniform(-0.6, 0.6), 0.2, zc + 4.4 + rng.uniform(-0.3, 0.7)), rng.uniform(0.18, 0.34), 0.25, tint=WHITE)
    # the river and the powerhouse beside it
    m.hull(GLASS, [(-2.6, 0.1, 1.0), (2.6, 0.1, 1.0), (-1.9, 0.1, 8.6), (1.9, 0.1, 8.6), (-2.6, 0.24, 1.0), (2.6, 0.24, 1.0), (-1.9, 0.24, 8.6), (1.9, 0.24, 8.6)], tint=WATER)
    for s in (-1, 1):
        m.hull(CONC, [(s * 2.6, 0.05, 1.0), (s * 1.9, 0.05, 8.7), (s * 2.95, 0.05, 1.0), (s * 2.25, 0.05, 8.7), (s * 2.6, 0.7, 1.0), (s * 1.9, 0.55, 8.7), (s * 2.95, 0.7, 1.0), (s * 2.25, 0.55, 8.7)])
    block(3.3, 6.6, 1.3, 5.6, 2.7, units=2)
    for k in range(3):
        m.pipe(PAINT, (3.9 + k * 0.95, 3.4 - k * 0.2, -1.2), (3.9 + k * 0.95, 0.9, 1.4), 0.3, 14, tint=WHITE)
    for k in range(3):                                                # the switchyard on the other bank
        pl.steel_tower(m, -4.2 - k * 1.3, 4.6, 4.0, 0.6, 0.2, tint=PALE, bays=4, leg=0.04)
        m.box(METAL, (-4.7 - k * 1.3, 0.1, 2.4), (-3.8 - k * 1.3, 1.3, 3.3), bevel=0.04, seg=1)
    for y in (3.3, 3.8):
        m.wire(METAL, [(-7.2, y, 4.6), (-3.6, y, 4.6)], 0.02)
    lamp(m, 3.0, 7.0, 3.0)


# ---------------------------------------------------------------- the nuclear power station
def nuclear():
    for x in (-5.0, 0.6):                                             # two units: containment, fuel building, stack
        z = -4.0
        m.cyl(CONC, (x, 0.05, z), 2.45, 5.6, 40, tint=(1.12, 1.11, 1.07))
        m.dome(CONC, (x, 5.65, z), 2.45, 1.9, 40, 8, tint=(1.12, 1.11, 1.07))
        for y in (1.6, 3.3, 5.3):
            m.tube(CONC, (x, y, z), 2.53, 2.3, 0.16, 40, tint=(0.95, 0.95, 0.92))
        for k in range(10):
            a = math.tau * k / 10
            m.box(CONC, (x + math.cos(a) * 2.45 - 0.09, 0.1, z + math.sin(a) * 2.45 - 0.09), (x + math.cos(a) * 2.45 + 0.09, 5.6, z + math.sin(a) * 2.45 + 0.09))
        block(x - 1.9, x + 1.9, -1.4, 0.4, 3.4, glass=False, units=2)
        m.pipe(PAINT, (x + 2.2, 0.1, -1.9), (x + 2.2, 9.6, -1.9), 0.26, 14, tint=WHITE, r2=0.2)
        for y in (8.0, 8.9):
            m.tube(PAINT, (x + 2.2, y, -1.9), 0.27, 0.15, 0.45, 14, tint=RED)
    # the turbine hall across the front
    m.box(CONC, (-8.0, 0.1, 1.2), (3.2, 0.7, 4.9), bevel=0.03, seg=1)
    pl.shed(m, -7.9, 3.1, 1.3, 4.8, 3.9, wall=hexc("b9c6cc"), roof=PALE, rise=0.7)
    for k in range(9):
        m.box("glow_window", (-7.4 + k * 1.2, 2.5, 4.81), (-6.7 + k * 1.2, 3.1, 4.85))
    m.box(PAINT, (-7.9, 1.2, 4.8), (3.1, 1.5, 4.86), tint=BLUE)
    # the cooling tower: a hyperboloid on slanted legs
    cx, cz = 6.1, -1.6
    prof = [(3.05, 0.9), (2.55, 3.0), (2.15, 5.4), (1.95, 7.6), (2.0, 9.2), (2.2, 10.6)]
    m.lathe(CONC, (cx, 0, cz), prof, 44, tint=(1.15, 1.14, 1.1))
    m.lathe(CONC, (cx, 0, cz), [(r - 0.16, y) for r, y in reversed(prof)], 44, tint=(0.7, 0.7, 0.68))
    m.tube(CONC, (cx, 10.5, cz), 2.28, 2.0, 0.2, 44)
    for k in range(22):
        a, b = math.tau * k / 22, math.tau * (k + 0.5) / 22
        for t in (b, 2 * a - b):
            m.pipe(CONC, (cx + math.cos(a) * 3.3, 0.05, cz + math.sin(a) * 3.3), (cx + math.cos(t) * 3.02, 1.0, cz + math.sin(t) * 3.02), 0.07, 6)
    m.cyl(GLASS, (cx, 0.1, cz), 3.25, 0.12, 40, tint=WATER)
    m.cyl(PAINT, (cx, 9.7, cz), 1.9, 0.1, 30, tint=WHITE)
    for z, t in ((2.6, WHITE), (3.3, WHITE)):
        m.pipe(PAINT, (3.1, 0.6, z), (6.0, 0.6, z), 0.22, 12, tint=t)
    for k in range(3):
        m.box(METAL, (4.2 + k * 1.35, 0.1, 4.6), (5.2 + k * 1.35, 1.4, 5.7), bevel=0.05, seg=1)
        for q in (-0.25, 0.25):
            m.cyl(CONC, (4.7 + k * 1.35 + q, 1.4, 5.15), 0.07, 0.5, 8, tint=hexc("7a4a36"))
    block(-6.6, -2.6, 6.0, 7.6, 2.0)
    flagpole(m, -0.6, 6.8, 6.0)
    for x in (1.2, 3.4):
        tree(m, x, 7.2, 1.8, 0.8)


# ---------------------------------------------------------------- gas and oil
def energy():
    for x, z, r, h in ((-5.0, -4.2, 3.1, 4.0), (1.7, -5.7, 2.7, 3.6)):   # full-containment gas tanks under domes
        m.cyl(CONC, (x, 0.05, z), r, h, 44, tint=(1.12, 1.12, 1.08))
        m.dome(CONC, (x, h + 0.05, z), r, r * 0.34, 44, 6, tint=(1.15, 1.15, 1.12))
        m.tube(CONC, (x, h - 0.2, z), r + 0.1, r - 0.2, 0.32, 44)
        m.tube(PAINT, (x, h * 0.55, z), r + 0.03, r - 0.2, 0.5, 44, tint=BLUE)
        m.box(METAL, (x - 0.7, h + r * 0.3, z - 0.5), (x + 0.7, h + r * 0.3 + 0.12, z + 0.5))
        m.pipe(PAINT, (x, h + r * 0.3, z), (x, h + r * 0.3 + 0.8, z), 0.12, 8, tint=WHITE)
        m.pipe(PAINT, (x, h + r * 0.3 + 0.8, z), (x, h + r * 0.3 + 0.8, z + r + 0.4), 0.12, 8, tint=WHITE)
        m.pipe(PAINT, (x, h + r * 0.3 + 0.8, z + r + 0.4), (x, 1.6, z + r + 0.4), 0.12, 8, tint=WHITE)
    # the process train: columns, exchangers, compressors, a rack through the middle
    pl.pipe_rack(m, (-7.6, 0.7), (6.8, 0.7))
    for x, r, h in ((-6.6, 0.5, 6.4), (-4.9, 0.38, 8.0), (-3.4, 0.55, 5.2)):
        pl.column(m, x, 2.9, r, h, decks=3)
    for k in range(3):
        pl.bullet(m, 0.4 + k * 1.7, 3.4, 2.7, 0.52, yaw=math.pi / 2, tint=WHITE)
    m.box(DARK, (-1.6, 0.1, 2.0), (-0.9, 3.4, 4.8))
    for k in range(4):                                                # air coolers over the rack
        m.box(METAL, (-1.2 + k * 1.5, 4.2, 0.0), (0.1 + k * 1.5, 4.5, 1.4))
        m.cyl("dark", (-0.55 + k * 1.5, 4.5, 0.7), 0.48, 0.14, 18)
        m.tube(PAINT, (-0.55 + k * 1.5, 4.5, 0.7), 0.56, 0.48, 0.3, 18, tint=WHITE)
    # the flare
    fx, fz = 7.0, -3.4
    pl.steel_tower(m, fx, fz, 11.0, 1.4, 0.35, tint=RED, bays=9, leg=0.06)
    m.pipe(METAL, (fx, 0.1, fz), (fx, 12.0, fz), 0.13, 10)
    m.lathe("glow_warm", (fx, 12.0, fz), [(0, 0), (0.2, 0.1), (0.36, 0.55), (0.24, 1.2), (0.08, 1.8), (0, 2.0)], 12)
    # the trunk line leaves by the front corner, past the control room
    for z, t in ((6.3, WHITE), (7.0, SAND)):
        m.pipe(PAINT, (-6.0 + (z - 6.3) * 2, 0.75, z), (5.4 - (z - 6.3) * 2, 0.75, z), 0.3, 16, tint=t)
        for k in range(6):
            m.box(CONC, (-4.8 + k * 1.85, 0.1, z - 0.24), (-4.6 + k * 1.85, 0.55, z + 0.24))
    for x in (-3.0, 2.6):
        m.cyl(PAINT, (x, 0.95, 6.3), 0.2, 0.5, 10, tint=RED)
        m.tube(PAINT, (x, 1.5, 6.3), 0.4, 0.31, 0.07, 18, tint=RED)
    block(5.4, 7.8, 1.9, 4.6, 2.2)


# ---------------------------------------------------------------- sun and wind
def turbine(x, z, h, yaw, turn):
    m.pipe(PAINT, (x, 0.1, z), (x, h, z), 0.26, 18, tint=WHITE, r2=0.15)
    m.cyl(CONC, (x, 0.05, z), 0.65, 0.25, 20)
    with m.frame((x, h, z), yaw=yaw):
        m.box(PAINT, (-0.26, -0.08, -0.85), (0.26, 0.45, 0.45), bevel=0.1, seg=2, tint=WHITE)
        m.dome(PAINT, (0, 0.18, 0.5), 0.2, 0.2, 14, 4, tint=WHITE)
        with m.moving("wheel", (0, 0.18, 0.55), (0, 0, 1), speed=-1.5 - 0.35 * turn):
            for k in range(3):
                a = turn + math.tau * k / 3
                tip = 4.3
                rows = []
                for f, w in ((0.03, 0.1), (0.15, 0.26), (0.4, 0.2), (0.75, 0.12), (1.0, 0.03)):
                    c, s = math.cos(a), math.sin(a)
                    rows.append([(c * tip * f - s * w * q, 0.18 + s * tip * f + c * w * q, 0.55 + d) for q, d in ((-1, 0), (0.2, 0.05), (1, 0), (0.2, -0.05), (-1, 0))])
                m.loft(PAINT, rows, outward_from=(math.cos(a) * 2, 0.18 + math.sin(a) * 2, 0.55), tint=WHITE)


def solar():
    for j in range(6):                                                # panels in rows, tilted to the sun
        z = -5.6 + j * 1.95
        half = min(8.0, math.sqrt(max(0.0, 8.9 ** 2 - (abs(z) + 0.8) ** 2)))
        x0, x1 = -half, (half if j < 4 else 1.6)
        count = int((x1 - x0) / 1.62)
        for k in range(count):
            x = x0 + 0.06 + k * 1.62
            if j in (0, 1) and abs(x + 0.8 + 4.6) < 1.5 and j == 0:
                continue
            lo, hi = (0.75, z + 0.62), (1.62, z - 0.55)
            m.hull(METAL, [(x + u, y + d, zz) for u in (0, 1.52) for (y, zz) in (lo, hi) for d in (0, -0.06)], tint=hexc("5d666c"))
            m.hull(GLASS, [(x + 0.04 + u, y + d, zz) for u in (0, 1.44) for (y, zz) in ((lo[0] + 0.03, lo[1] - 0.05), (hi[0] - 0.01, hi[1] + 0.05)) for d in (0.045, 0.0)], tint=(0.35, 0.65, 1.6))
            for u in (0.5, 1.0):
                m.wire(METAL, [(x + u, lo[0] + 0.05, lo[1] - 0.05), (x + u, hi[0] + 0.05, hi[1] + 0.05)], 0.014, tint=(1.3, 1.3, 1.35))
            m.pipe(METAL, (x + 0.76, 0.05, z), (x + 0.76, 1.15, z), 0.05, 6)
    turbine(-5.0, -7.2, 9.6, 0.35, 0.4)
    turbine(5.0, -7.2, 8.6, 0.35, 1.3)
    for k in range(4):                                                # batteries and the transformer
        m.box(PAINT, (2.6 + k * 1.15, 0.1, 2.2), (3.5 + k * 1.15, 1.7, 4.4), bevel=0.04, seg=1, tint=WHITE)
        m.box(PAINT, (2.6 + k * 1.15, 1.2, 4.4), (3.5 + k * 1.15, 1.45, 4.43), tint=hexc("4a9a5a"))
        for q in range(3):
            m.box("dark", (2.75 + k * 1.15, 0.35 + q * 0.26, 4.4), (3.35 + k * 1.15, 0.5 + q * 0.26, 4.42))
    block(2.8, 6.2, 5.6, 7.2, 2.0)
    pl.steel_tower(m, -1.0, 7.4, 6.2, 0.9, 0.3, tint=PALE, bays=6, leg=0.045)
    for y in (4.9, 5.7):
        m.box(METAL, (-2.1, y, 7.35), (0.1, y + 0.08, 7.45))


# ---------------------------------------------------------------- the port
def gantry(x, z, tint):
    for sx in (-1.0, 1.0):
        for dz in (0.0, 2.2):
            m.box(PAINT, (x + sx - 0.13, 0.55, z + dz - 0.13), (x + sx + 0.13, 6.6, z + dz + 0.13), tint=tint)
        m.pipe(PAINT, (x + sx, 1.2, z), (x + sx, 6.2, z + 2.2), 0.08, 6, tint=tint)
        m.box(PAINT, (x + sx * 0.55 - 0.11, 6.5, z - 5.0), (x + sx * 0.55 + 0.11, 6.95, z + 3.6), tint=tint)
        m.pipe(PAINT, (x + sx * 0.55, 6.9, z - 4.6), (x + sx * 0.3, 9.4, z + 0.4), 0.05, 6, tint=tint)
        m.pipe(PAINT, (x + sx * 0.55, 6.9, z + 3.4), (x + sx * 0.3, 9.4, z + 0.4), 0.05, 6, tint=tint)
        m.pipe(PAINT, (x + sx, 6.6, z), (x + sx * 0.3, 9.4, z + 0.4), 0.09, 6, tint=tint)
    for y in (2.2, 6.4):
        for dz in (0.0, 2.2):
            m.box(PAINT, (x - 1.0, y, z + dz - 0.1), (x + 1.0, y + 0.28, z + dz + 0.1), tint=tint)
    m.box(PAINT, (x - 0.8, 6.95, z + 1.7), (x + 0.8, 7.9, z + 3.3), bevel=0.04, seg=1, tint=WHITE)
    m.box(GLASS, (x - 0.35, 5.7, z - 2.6), (x + 0.35, 6.3, z - 1.9))
    for q in (-0.4, 0.4):
        m.wire(METAL, [(x + q, 6.5, z - 3.2), (x + q, 4.9, z - 3.2)], 0.02)
    m.box("hazard", (x - 0.55, 4.8, z - 3.45), (x + 0.55, 4.92, z - 2.95))


def port():
    tints = [hexc(c) for c in ("b8372c", "2f62a8", "3c7a4a", "c58a2c", "d9dbd6", "6a4a8a")]
    m.polygon(GLASS, [(-8.8, -1.6), (8.8, -1.6), (6.9, -5.4), (3.4, -8.2), (-3.4, -8.2), (-6.9, -5.4)], 0.2, 0.08, tint=WATER)
    m.box(CONC, (-9.0, 0.05, -1.7), (9.0, 0.55, 1.6), bevel=0.04, seg=1)
    for k in range(9):
        m.box("dark", (-8.2 + k * 2.0, 0.1, -1.86), (-7.8 + k * 2.0, 0.5, -1.68))
        m.cyl(DARK, (-7.2 + k * 1.9, 0.55, -1.35), 0.12, 0.26, 10)
    # the ship, bow to the right
    zc, w = -4.1, 1.45
    dk = 1.9
    plan = [(-7.0, 0.86), (-6.2, 1.0), (3.6, 1.0), (5.4, 0.74), (6.7, 0.34), (7.5, 0.03)]
    rows = [[(x, y, zc + s * w * q * (0.82 if y < 1.0 else 1.0)) for y, s in ((dk, -1), (1.0, -1), (0.2, -1), (0.2, 1), (1.0, 1), (dk, 1))] for x, q in plan]
    m.loft(PAINT, rows, outward_from=(0, 1.0, zc), tint=hexc("27405c"))
    m.hull(PAINT, rows[0], tint=hexc("27405c"))
    m.hull(PAINT, [(x, dk - 0.06, zc + s * w * q) for x, q in plan for s in (-1, 1)] + [(x, dk + 0.04, zc + s * w * q) for x, q in plan for s in (-1, 1)], tint=hexc("8a4a3a"))
    for x in [(-3.9 + 1.42 * k) for k in range(6)]:
        for r in range(4):
            for h in range(rng.choice((2, 3, 3))):
                zz = zc - 1.08 + r * 0.72
                m.box(PAINT, (x, dk + 0.05 + h * 0.62, zz - 0.32), (x + 1.32, dk + 0.63 + h * 0.62, zz + 0.32), bevel=0.02, seg=1, tint=rng.choice(tints))
    m.box(PAINT, (-6.4, dk, zc - 1.2), (-4.9, dk + 3.0, zc + 1.2), bevel=0.05, seg=1, tint=WHITE)
    m.box(PAINT, (-6.2, dk + 3.0, zc - 1.6), (-5.1, dk + 3.6, zc + 1.6), bevel=0.05, seg=1, tint=WHITE)
    m.box(GLASS, (-5.12, dk + 3.12, zc - 1.5), (-5.05, dk + 3.45, zc + 1.5))
    m.box(PAINT, (-6.9, dk, zc - 0.5), (-6.45, dk + 3.4, zc + 0.5), bevel=0.05, seg=1, tint=hexc("c58a2c"))
    gantry(-1.9, -0.9, BLUE)
    gantry(3.6, -0.9, BLUE)
    # the yard
    for x in range(5):
        for z in range(2):
            for h in range(rng.choice((1, 2, 2, 3))):
                m.box(PAINT, (-6.8 + x * 1.75, 0.1 + h * 0.72, 2.9 + z * 0.95), (-5.2 + x * 1.75, 0.8 + h * 0.72, 3.7 + z * 0.95), bevel=0.02, seg=1, tint=rng.choice(tints))
    pl.shed(m, -5.6, 1.0, 5.6, 8.0, 2.3, wall=hexc("a9b8c0"), roof=PALE, rise=0.5)
    block(3.2, 5.9, 4.0, 6.6, 3.2)
    truck(m, 2.0, 2.4, math.pi / 2, canvas=False)
    floodlight(m, 6.9, 2.4, 6.0)
    floodlight(m, -7.6, 2.4, 6.0)


# ---------------------------------------------------------------- the airport
def airliner(x, z, yaw, tail):
    with m.frame((x, 0.1, z), yaw=yaw):                             # nose toward +z
        prof = [(0.05, -3.1, 1.25), (0.26, -2.5, 1.12), (0.42, -1.6, 1.0), (0.44, 1.7, 1.0), (0.36, 2.35, 0.97), (0.2, 2.75, 0.9), (0.04, 2.95, 0.85)]
        m.loft(PAINT, [[(math.cos(math.tau * k / 16) * r, y + math.sin(math.tau * k / 16) * r, zz) for k in range(17)] for r, zz, y in prof], outward_from=(0, 1.0, 0), tint=WHITE)
        for s in (-1, 1):
            m.hull(PAINT, [(s * 0.3, 0.8, 0.8), (s * 0.3, 0.8, -0.5), (s * 3.0, 1.1, -0.9), (s * 3.0, 1.1, -1.25), (s * 0.3, 0.92, 0.7), (s * 0.3, 0.92, -0.45), (s * 3.0, 1.14, -0.95)], tint=PALE)
            m.hull(PAINT, [(s * 0.1, 1.2, -2.3), (s * 0.1, 1.2, -2.9), (s * 1.1, 1.3, -2.85), (s * 1.1, 1.3, -3.1), (s * 0.1, 1.27, -2.4), (s * 1.1, 1.34, -2.95)], tint=PALE)
            m.pipe(PAINT, (s * 1.1, 0.62, -0.15), (s * 1.1, 0.62, 0.75), 0.2, 14, tint=tail)
            m.cyl("dark", (s * 0.35, 0.0, -0.4), 0.13, 0.3, 10)
            for k in range(11):
                m.box("dark", (s * 0.43 - 0.02, 1.06, -1.4 + k * 0.3), (s * 0.43 + 0.02, 1.16, -1.3 + k * 0.3))
        m.hull(PAINT, [(-0.04, 1.3, -2.0), (0.04, 1.3, -2.0), (-0.04, 1.3, -2.95), (0.04, 1.3, -2.95), (-0.03, 2.5, -2.9), (0.03, 2.5, -2.9), (-0.03, 2.5, -3.25), (0.03, 2.5, -3.25)], tint=tail)
        m.box("dark", (-0.2, 1.08, 2.42), (0.2, 1.2, 2.62))
        m.cyl("dark", (0, 0.0, 2.0), 0.1, 0.55, 8)


def airport():
    m.box("asphalt", (-7.6, 0.08, -7.0), (7.6, 0.13, 0.4))
    for k in range(9):
        m.box(PAINT, (-6.8 + k * 1.6, 0.13, -6.15), (-5.8 + k * 1.6, 0.14, -6.0), tint=WHITE)
    for x in (-4.6, 0.0, 4.6):
        m.box("hazard", (x - 0.04, 0.13, -4.8), (x + 0.04, 0.14, -0.4))
    airliner(-4.6, -3.0, 0.0, BLUE)
    airliner(0.2, -3.0, 0.0, RED)
    # the terminal: a glass hall under one long roof that rises to the front
    m.box(CONC, (-8.0, 0.1, 1.0), (4.6, 0.5, 5.4), bevel=0.03, seg=1)
    m.box(GLASS, (-7.6, 0.5, 1.4), (4.2, 3.0, 5.0), tint=(1.2, 1.5, 1.7))
    m.box("glow_window", (-7.4, 0.8, 4.99), (4.0, 1.7, 5.03))
    for k in range(13):
        x = -7.6 + k * 11.8 / 12
        m.box(PAINT, (x - 0.05, 0.5, 4.98), (x + 0.05, 3.0, 5.12), tint=WHITE)
        m.box(PAINT, (x - 0.05, 0.5, 1.28), (x + 0.05, 3.0, 1.42), tint=WHITE)
    prof = [(0.4, 3.0), (1.6, 3.7), (3.0, 4.0), (4.4, 4.1), (5.8, 4.7), (6.7, 5.4)]
    wing = lambda x: 1.0 - 0.10 * ((x + 1.7) / 6.6) ** 2
    skin = [[(x, y * wing(x), z) for z, y in prof] for x in [-8.3 + k * 13.2 / 16 for k in range(17)]]
    m.loft(CLAD, skin, outward_from=(-1.7, -20, 3), tint=WHITE)
    m.loft(CLAD, [[(x, y - 0.2, z) for x, y, z in row] for row in skin], outward_from=(-1.7, 30, 3), tint=PALE)
    m.loft(CLAD, [[row[-1] for row in skin], [(row[-1][0], row[-1][1] - 0.2, row[-1][2]) for row in skin]], outward_from=(-1.7, 4, -9), tint=PALE)
    for x in (-6.6, -3.4, 0.0, 3.2):
        for s in (-0.7, 0.7):
            m.pipe(PAINT, (x, 0.1, 6.0), (x + s, 4.6, 6.0), 0.07, 8, tint=WHITE)
    for x in (-3.3, 1.5):                                             # bridges to the aircraft
        m.box(CLAD, (x - 0.3, 1.0, -1.3), (x + 0.3, 1.8, 1.4), tint=PALE)
        m.box(METAL, (x - 0.12, 0.1, -1.1), (x + 0.12, 1.0, -0.9))
    # the tower
    m.lathe(CONC, (6.6, 0.1, 2.4), [(0, 0), (1.0, 0), (0.62, 1.0), (0.5, 7.4), (0.9, 8.2), (0, 8.2)], 24, tint=(1.15, 1.15, 1.12))
    m.lathe(GLASS, (6.6, 8.3, 2.4), [(0, 0), (0.95, 0), (1.3, 1.0), (0, 1.0)], 16, tint=(1.0, 1.4, 1.6))
    m.cyl(PAINT, (6.6, 9.3, 2.4), 1.42, 0.2, 24, tint=WHITE)
    m.pipe(METAL, (6.6, 9.5, 2.4), (6.6, 11.0, 2.4), 0.05, 6)
    m.cyl("glow_red", (6.6, 11.0, 2.4), 0.08, 0.14, 8)
    for k, t in enumerate((WHITE, hexc("c58a2c"), RED, hexc("2a2f33"), WHITE)):
        car(-5.4 + k * 1.9, 0.0, 7.6, 0.0, t)
    for x in (-2.0, 2.4):
        lamp(m, x, 8.2, 3.0)


# ---------------------------------------------------------------- industry
def industry():
    # two clean halls, long and low, with a band of light, joined by a glass bridge
    for z0, z1, h, x0, x1 in ((-7.0, -3.0, 4.4, -5.0, 5.0), (-1.4, 2.8, 3.7, -8.0, 4.0)):
        m.box(CONC, (x0 - 0.1, 0.1, z0 - 0.1), (x1 + 0.1, 0.7, z1 + 0.1), bevel=0.03, seg=1)
        m.box(CLAD, (x0, 0.7, z0), (x1, h, z1), bevel=0.05, seg=1, tint=WHITE)
        for k in range(int((x1 - x0) / 0.5)):
            m.box(CLAD, (x0 + 0.2 + k * 0.5, 2.3, z1), (x0 + 0.26 + k * 0.5, h - 0.15, z1 + 0.05), tint=PALE)
        m.box("glow_window", (x0 + 0.3, 1.2, z1 - 0.01), (x1 - 0.3, 1.9, z1 + 0.04))
        m.box(PAINT, (x0, 2.0, z1), (x1, 2.2, z1 + 0.05), tint=BLUE)
        m.box(PAINT, (x1, 2.0, z0), (x1 + 0.05, 2.2, z1), tint=BLUE)
        pl.parapet(m, x0, x1, z0, z1, h)
        n = int((x1 - x0) / 1.7)
        for k in range(n):                                            # air handling over the clean rooms
            x = x0 + 0.5 + k * 1.7
            pl.air_unit(m, x + 0.6, h, z0 + 1.0, 1.25, 1.1, 0.95, fans=1)
            m.box(METAL, (x + 0.35, h + 0.2, z0 + 1.6), (x + 0.85, h + 0.6, z1 - 0.7), tint=(1.2, 1.2, 1.25))
    m.box(GLASS, (-1.2, 2.4, -3.0), (0.2, 3.5, -1.4), tint=(1.1, 1.5, 1.7))
    for y in (2.3, 3.5):
        m.box(PAINT, (-1.3, y, -3.0), (0.3, y + 0.1, -1.4), tint=WHITE)
    for k in range(4):                                                # scrubbers and their stacks
        x = 5.4 + (k % 2) * 1.5
        z = -1.0 + (k // 2) * 1.9
        m.cyl(PAINT, (x, 0.1, z), 0.55, 3.4, 20, tint=PALE)
        m.pipe(PAINT, (x, 3.5, z), (x, 7.6, z), 0.24, 14, tint=WHITE)
        m.tube(PAINT, (x, 6.9, z), 0.26, 0.15, 0.4, 14, tint=RED)
    pl.storage_tank(m, 6.6, -3.6, 1.05, 2.8, band=BLUE)
    for k in range(3):
        pl.bullet(m, -6.9 + k * 0.0, -3.0 - k * 1.25, 2.2, 0.42, tint=WHITE)
    block(-6.8, 0.0, 4.6, 7.0, 3.0, units=2)
    m.box("banner", (-7.0, 1.2, 7.02), (-6.3, 2.6, 7.08))
    truck(m, 3.4, 4.5, math.pi / 2)
    for x in (1.6, 3.4, 5.2):
        tree(m, x, 7.0, 1.7, 0.8)


# ---------------------------------------------------------------- water for the land
def farm():
    greens = [hexc(c) for c in ("6f9a3c", "8bab45", "b9a94a", "5c8a3a", "a3b552")]
    # the canal from the back to the front, with banks and a sluice across it
    m.hull(GLASS, [(-1.5, 0.1, -8.9), (1.5, 0.1, -8.9), (-1.5, 0.1, 8.9), (1.5, 0.1, 8.9), (-1.5, 0.3, -8.9), (1.5, 0.3, -8.9), (-1.5, 0.3, 8.9), (1.5, 0.3, 8.9)], tint=WATER)
    for s in (-1, 1):
        m.hull(CONC, [(s * 1.45, 0.05, -8.9), (s * 1.45, 0.05, 8.9), (s * 2.3, 0.05, -8.9), (s * 2.3, 0.05, 8.9), (s * 1.75, 0.75, -8.9), (s * 1.75, 0.75, 8.9), (s * 2.05, 0.75, -8.9), (s * 2.05, 0.75, 8.9)], tint=(1.15, 1.12, 1.02))
    for x in (-1.75, -0.6, 0.6, 1.75):
        m.box(CONC, (x - 0.16, 0.1, -0.7), (x + 0.16, 2.5, 0.7), bevel=0.03, seg=1)
    for x in (-1.17, 0.0, 1.17):
        m.box(PAINT, (x - 0.42, 0.7, -0.06), (x + 0.42, 1.9, 0.06), tint=BLUE)
        m.pipe(METAL, (x, 1.9, 0), (x, 3.3, 0), 0.05, 8)
        m.tube(PAINT, (x, 3.2, 0), 0.24, 0.18, 0.06, 14, tint=RED)
    m.box(CONC, (-2.4, 2.5, -0.8), (2.4, 2.72, 0.8), bevel=0.02, seg=1)
    pl.rail(m, [(-2.3, 0.75), (2.3, 0.75)], 2.72, 0.7, 0.02, 0.9)
    # strips of crops on the left
    for k in range(8):
        z = -5.6 + k * 1.42
        w = math.sqrt(max(0.0, 8.9 ** 2 - (abs(z) + 0.7) ** 2))
        g = greens[k % 5]
        m.box("earth", (-w, 0.06, z - 0.66), (-2.7, 0.16, z + 0.66))
        for r in range(5):
            m.box("turf", (-w + 0.1, 0.14, z - 0.55 + r * 0.25), (-2.8, 0.34 + 0.1 * (k % 3), z - 0.41 + r * 0.25), tint=g)
        m.box(GLASS, (-w, 0.12, z + 0.68), (-2.3, 0.18, z + 0.74), tint=WATER)
    # two pivot circles on the right
    for cx, cz, r, g, a in ((5.3, -3.0, 2.8, greens[3], 0.7), (5.2, 2.9, 2.7, greens[1], 2.2)):
        m.cyl("earth", (cx, 0.05, cz), r, 0.1, 48)
        for q in range(7):
            m.tube("turf", (cx, 0.13, cz), r - 0.08 - q * 0.38, r - 0.33 - q * 0.38, 0.2, 48, tint=g)
        c, s = math.cos(a), math.sin(a)
        m.pipe(METAL, (cx, 0.1, cz), (cx, 1.7, cz), 0.07, 8)
        m.pipe(METAL, (cx, 1.6, cz), (cx + c * r, 1.45, cz + s * r), 0.05, 8, tint=(1.4, 1.4, 1.45))
        for f in (0.5, 1.0):
            for d in (-0.35, 0.35):
                m.pipe(METAL, (cx + c * r * f, 1.45, cz + s * r * f), (cx + c * r * f - s * d, 0.2, cz + s * r * f + c * d), 0.035, 6)
        for f in range(1, 9):
            m.wire(METAL, [(cx + c * r * f / 9, 1.5, cz + s * r * f / 9), (cx + c * r * f / 9, 0.75, cz + s * r * f / 9)], 0.012)
    for x, z in ((4.0, 7.0), (5.5, 6.7)):                             # silos and the pump house
        m.cyl(METAL, (x, 0.1, z), 0.68, 3.4, 24, tint=(1.25, 1.25, 1.3))
        m.lathe(METAL, (x, 3.5, z), [(0.72, 0), (0.1, 0.55), (0, 0.6)], 24, tint=(1.3, 1.3, 1.35))
        for y in (0.9, 1.7, 2.5):
            m.tube(METAL, (x, y, z), 0.71, 0.6, 0.05, 24)
    pl.shed(m, 2.7, 4.2, -7.6, -6.0, 1.8, wall=hexc("c9b48a"), roof=hexc("a4533c"), rise=0.5)
    for x, z in ((2.7, 5.4), (-2.7, 6.9), (2.7, -0.2)):
        tree(m, x, z, 1.8, 0.8)


# ---------------------------------------------------------------- the bridge
def road():
    m.polygon(GLASS, [(-4.3, -7.8), (0.0, -8.8), (4.3, -7.8), (4.3, 7.8), (0.0, 8.8), (-4.3, 7.8)], 0.16, 0.08, tint=WATER)
    for s in (-1, 1):
        for k in range(9):
            boulder(m, s * (4.6 + rng.uniform(-0.15, 0.3)), -7.6 + k * 1.95, rng.uniform(0.35, 0.6), seed=k + s)
    y, half = 2.9, 1.25
    m.box(CONC, (-9.2, y - 0.35, -half), (9.2, y, half), bevel=0.04, seg=1, tint=(1.1, 1.1, 1.07))
    m.box("asphalt", (-9.2, y, -half + 0.15), (9.2, y + 0.04, half - 0.15))
    for k in range(13):
        m.box(PAINT, (-8.8 + k * 1.42, y + 0.04, -0.03), (-8.1 + k * 1.42, y + 0.05, 0.03), tint=WHITE)
    for s in (-1, 1):
        m.box(METAL, (-9.2, y + 0.32, s * (half - 0.06) - 0.03), (9.2, y + 0.4, s * (half - 0.06) + 0.03))
        for k in range(19):
            m.box(METAL, (-9.1 + k * 1.01, y, s * (half - 0.06) - 0.03), (-9.05 + k * 1.01, y + 0.35, s * (half - 0.06) + 0.03))
    for s in (-1, 1):                                                 # approaches on the banks
        m.hull(CONC, [(s * 9.3, 0.05, -1.6), (s * 9.3, 0.05, 1.6), (s * 7.4, 0.05, -1.7), (s * 7.4, 0.05, 1.7), (s * 9.3, y - 0.35, -1.25), (s * 9.3, y - 0.35, 1.25), (s * 7.7, y - 0.35, -1.25), (s * 7.7, y - 0.35, 1.25)])
        m.box("asphalt", (s * 7.0 - 0.8, 0.08, 1.9), (s * 7.0 + 0.8, 0.13, 6.0))
    # two A-shaped pylons and their fans of cables
    for px in (-3.5, 3.5):
        m.cyl(CONC, (px, 0.05, 0), 1.7, 0.75, 28)
        for s in (-1, 1):
            legs = [(0.5, 1.5, 0.42), (y - 0.2, 1.62, 0.36), (7.6, 0.45, 0.3), (12.6, 0.28, 0.24)]
            for (ya, za, ra), (yb, zb, rb) in zip(legs, legs[1:]):
                m.hull(PAINT, [(px + u * ra, ya, s * za + v * ra * 0.7) for u in (-1, 1) for v in (-1, 1)] + [(px + u * rb, yb, s * zb + v * rb * 0.7) for u in (-1, 1) for v in (-1, 1)], tint=WHITE)
        m.box(PAINT, (px - 0.3, y - 0.75, -1.7), (px + 0.3, y - 0.35, 1.7), tint=WHITE)
        m.box(PAINT, (px - 0.26, 7.5, -0.6), (px + 0.26, 7.95, 0.6), tint=WHITE)
        m.cyl("glow_red", (px, 12.6, 0), 0.09, 0.2, 8)
        for k in range(1, 8):
            for d in (-1, 1):
                x = px + d * k * 0.78
                if abs(x) > 9.1 or (d * px < 0 and k * 0.78 > 3.45):
                    continue
                for s in (-1, 1):
                    m.pipe(METAL, (px, 8.2 + k * 0.58, s * 0.3), (x, y + 0.05, s * (half - 0.05)), 0.028, 5, tint=(1.5, 1.5, 1.55))
    for x, z, yaw, t in ((-7.0, 0.55, 0, RED), (-1.3, 0.55, 0, WHITE), (1.6, -0.55, math.pi, BLUE), (6.4, -0.55, math.pi, hexc("c58a2c"))):
        car(x, y - 0.03, z, yaw, t)
    with m.frame((4.3, y - 0.05, 0.55)):
        m.box(PAINT, (-0.9, 0.2, -0.27), (0.5, 0.95, 0.27), bevel=0.03, seg=1, tint=WHITE)
        m.box(PAINT, (0.55, 0.12, -0.25), (0.95, 0.75, 0.25), bevel=0.06, seg=1, tint=BLUE)
    # a boat below, the toll house, trees
    m.hull(PAINT, [(-0.6, 0.22, 4.0), (0.6, 0.22, 4.0), (0, 0.24, 7.0), (-0.75, 0.75, 3.9), (0.75, 0.75, 3.9), (0, 0.85, 7.3)], tint=hexc("27405c"))
    m.box(PAINT, (-0.42, 0.75, 4.2), (0.42, 1.35, 5.3), bevel=0.04, seg=1, tint=WHITE)
    for s in (-1, 1):
        for z in (-4.4, 4.4):
            tree(m, s * 6.4 if z < 0 else s * 5.7, z, 2.0, 0.9)
    block(5.8, 7.6, -3.9, -2.5, 1.7)


# ---------------------------------------------------------------- homes
def tower(x, z, w, d, floors, tint, unfinished=0):
    h = 0.6
    m.box(CONC, (x - w / 2 - 0.1, 0.1, z - d / 2 - 0.1), (x + w / 2 + 0.1, h, z + d / 2 + 0.1), bevel=0.03, seg=1)
    for f in range(floors):
        y = h + f * 0.82
        if f < floors - unfinished:
            m.box("plaster", (x - w / 2, y, z - d / 2), (x + w / 2, y + 0.74, z + d / 2), tint=tint)
            for s, zz in ((1, z + d / 2), (-1, z - d / 2)):
                for k in range(int(w / 0.8)):
                    xx = x - w / 2 + 0.42 + k * (w - 0.84) / max(1, int(w / 0.8) - 1)
                    m.box("glow_window" if rng.random() < 0.3 else GLASS, (xx - 0.17, y + 0.2, zz - 0.02), (xx + 0.17, y + 0.6, zz + 0.02), tint=(1, 1, 1))
            for s in (-1, 1):
                for k in range(int(d / 0.9)):
                    zz = z - d / 2 + 0.45 + k * (d - 0.9) / max(1, int(d / 0.9) - 1)
                    m.box(GLASS, (x + s * w / 2 - 0.02, y + 0.2, zz - 0.17), (x + s * w / 2 + 0.02, y + 0.6, zz + 0.17))
            if f % 1 == 0 and f > 0:                                      # balconies
                m.box(CONC, (x - w * 0.28, y, z + d / 2), (x + w * 0.28, y + 0.06, z + d / 2 + 0.42))
                m.box(GLASS, (x - w * 0.28, y + 0.06, z + d / 2 + 0.39), (x + w * 0.28, y + 0.32, z + d / 2 + 0.42), tint=(1.4, 1.7, 1.8))
        else:
            for u in (-1, 0, 1):
                for v in (-1, 1):
                    m.box(CONC, (x + u * (w / 2 - 0.12) - 0.1, y, z + v * (d / 2 - 0.12) - 0.1), (x + u * (w / 2 - 0.12) + 0.1, y + 0.74, z + v * (d / 2 - 0.12) + 0.1))
        m.box(CONC, (x - w / 2 - 0.05, y + 0.74, z - d / 2 - 0.05), (x + w / 2 + 0.05, y + 0.82, z + d / 2 + 0.05))
    top = h + floors * 0.82
    if not unfinished:
        pl.parapet(m, x - w / 2, x + w / 2, z - d / 2, z + d / 2, top, 0.3)
        m.box(CONC, (x - 0.5, top, z - 0.4), (x + 0.5, top + 0.7, z + 0.4))
        for k in range(3):
            m.hull(GLASS, [(x - w / 2 + 0.3 + k * 0.5 + u, top + yy, z + d / 2 - zz) for u in (0, 0.42) for yy, zz in ((0.1, 0.3), (0.14, 0.3), (0.42, 0.8), (0.46, 0.8))], tint=(0.35, 0.65, 1.6))
    return top


def homes():
    tower(-5.2, -4.4, 2.8, 2.4, 9, hexc("e6d9c2"))
    tower(-0.6, -5.8, 3.0, 2.3, 11, hexc("d9c4a8"))
    top = tower(4.8, -4.6, 2.8, 2.5, 8, hexc("dcd8cc"), unfinished=3)
    # the crane over the one still going up
    cx, cz = 7.3, -3.2
    pl.steel_tower(m, cx, cz, 11.0, 0.55, 0.55, tint=hexc("d8a52c"), bays=12, leg=0.045)
    m.box(PAINT, (cx - 5.2, 11.1, cz - 0.16), (cx + 1.8, 11.35, cz + 0.16), tint=hexc("d8a52c"))
    m.box(CONC, (cx + 1.1, 10.5, cz - 0.3), (cx + 1.8, 11.1, cz + 0.3))
    for x in (cx - 4.8, cx + 1.5):
        m.pipe(METAL, (x, 11.35, cz), (cx, 12.7, cz), 0.03, 5)
    m.pipe(PAINT, (cx, 11.0, cz), (cx, 12.7, cz), 0.09, 6, tint=hexc("d8a52c"))
    m.wire(METAL, [(cx - 3.6, 11.1, cz), (cx - 3.6, 8.4, cz)], 0.02)
    m.box(CONC, (cx - 4.3, 8.2, cz - 0.25), (cx - 2.9, 8.35, cz + 0.25))
    # terraces round a green
    for x0, z0, n, yaw in ((-8.0, 0.2, 4, 0.0), (3.2, 0.2, 3, 0.0)):
        for k in range(n):
            x = x0 + k * 1.55
            t = hexc(("e2c9a0", "cfd6cf", "d9a98a", "e8dfca")[k % 4])
            m.box("plaster", (x, 0.1, z0), (x + 1.5, 2.1, z0 + 2.0), tint=t)
            m.hull("roof_tile", [(x - 0.05, 2.1, z0 - 0.12), (x + 1.55, 2.1, z0 - 0.12), (x - 0.05, 2.1, z0 + 2.12), (x + 1.55, 2.1, z0 + 2.12), (x - 0.05, 2.95, z0 + 1.0), (x + 1.55, 2.95, z0 + 1.0)])
            m.box("wood", (x + 0.2, 0.1, z0 + 1.98), (x + 0.55, 0.95, z0 + 2.04), tint=hexc(("4a6a8a", "8a3a2c", "3c6a4a")[k % 3], 1.4))
            for xx, yy in ((1.0, 0.45), (0.38, 1.3), (1.0, 1.3)):
                m.box("glow_window" if rng.random() < 0.4 else GLASS, (x + xx - 0.18, yy, z0 + 1.98), (x + xx + 0.18, yy + 0.5, z0 + 2.03))
    m.box("turf", (-4.6, 0.06, 4.2), (4.6, 0.16, 7.6), tint=hexc("7fa050"))
    m.box("pavers", (-0.5, 0.08, 2.6), (0.5, 0.18, 8.2))
    for x, z in ((-3.8, 5.0), (-2.2, 6.7), (2.4, 5.1), (3.9, 6.6), (-1.6, 4.9)):
        tree(m, x, z, 2.0, 0.85)
    m.box("wood", (2.0, 0.16, 6.4), (2.1, 1.3, 6.5)); m.box("wood", (3.2, 0.16, 6.4), (3.3, 1.3, 6.5))
    m.box(PAINT, (1.95, 1.3, 6.4), (3.35, 1.4, 6.5), tint=RED)
    for x in (2.35, 2.85):
        m.wire(METAL, [(x, 1.3, 6.45), (x, 0.55, 6.45)], 0.015)
        m.box(PAINT, (x - 0.13, 0.5, 6.36), (x + 0.13, 0.55, 6.54), tint=BLUE)
    for x in (-1.0, 1.0):
        bench(m, x, 7.2)
        lamp(m, x * 1.1, 3.6, 2.8)
    for k, t in enumerate((RED, WHITE, BLUE)):
        car(-6.6 + k * 1.4, 0.0, 3.2, 0.0, t)


# ---------------------------------------------------------------- the mine
def mine():
    """The yard is flat ground, so the pit stands in a low hill that has been cut open: benches going down inside it."""
    cx, cz = -2.6, -2.2
    soils = [hexc("a88a62"), hexc("9a7650"), hexc("8a5f42"), hexc("7a4d38"), hexc("6a4338")]
    levels = [(6.3, 0.05), (5.5, 2.3)]
    wob = lambda a, k: 1.0 + 0.045 * math.sin(3 * a + k) + 0.03 * math.sin(7 * a + 2 * k)
    n = 56
    loop = lambda r, y, k: [(cx + math.cos(math.tau * q / n) * r * wob(math.tau * q / n, k), y, cz + math.sin(math.tau * q / n) * r * wob(math.tau * q / n, k)) for q in range(n + 1)]
    m.loft("earth", [loop(6.3, 0.05, 1), loop(5.75, 1.2, 1), loop(5.2, 2.5, 1)], outward_from=(cx, 1.0, cz), tint=(1.5, 1.35, 1.1))
    r, y, prev = 5.2, 2.5, loop(5.2, 2.5, 1)
    for k in range(4):                                                # berm, then face, going down
        berm = loop(r - 0.62, y, 1 + k * 0.3)
        m.loft("earth", [prev, berm], outward_from=(cx, -30, cz), tint=[c * 1.5 for c in soils[k]])
        face = loop(r - 0.86, y - 0.58, 1 + k * 0.3)
        m.loft("stone", [berm, face], outward_from=(cx, y, cz), inward=True, tint=soils[k + 1])
        prev, r, y = face, r - 0.86, y - 0.58
    m.hull("stone", [(x, y - 0.02, z) for x, _, z in prev] + [(x, y + 0.01, z) for x, _, z in prev], tint=soils[4])
    m.cyl(GLASS, (cx + 0.4, y, cz + 0.3), 0.7, 0.04, 20, tint=(0.4, 1.6, 1.5))
    # yellow haul trucks on the benches and a shovel at the bottom
    def hauler(x, yy, z, yaw, load=True):
        with m.frame((x, yy, z), yaw=yaw):
            m.hull(PAINT, [(-0.6, 0.35, -0.32), (-0.6, 0.35, 0.32), (0.35, 0.42, -0.32), (0.35, 0.42, 0.32), (-0.72, 0.8, -0.38), (-0.72, 0.8, 0.38), (0.45, 0.92, -0.38), (0.45, 0.92, 0.38)], tint=hexc("d8a52c"))
            m.box(PAINT, (0.35, 0.25, -0.3), (0.72, 0.7, 0.3), bevel=0.03, seg=1, tint=hexc("d8a52c"))
            if load:
                m.dome("stone", (-0.12, 0.84, 0), 0.4, 0.2, 10, 3, tint=soils[3])
            for a in (-0.4, 0.5):
                for s in (-1, 1):
                    m.pipe("dark", (a, 0.2, s * 0.24), (a, 0.2, s * 0.42), 0.2, 12)
    hauler(cx - 4.9, 2.5, cz + 0.4, 1.5)
    hauler(cx + 0.3, 1.92, cz + 3.95, 0.15)
    hauler(cx + 1.2, y, cz - 0.7, 0.8, False)
    m.box(PAINT, (cx - 1.4, y + 0.25, cz - 0.9), (cx - 0.5, y + 0.9, cz - 0.1), bevel=0.04, seg=1, tint=hexc("d8a52c"))
    m.box("dark", (cx - 1.5, y, cz - 0.9), (cx - 0.4, y + 0.25, cz - 0.1), bevel=0.05, seg=1)
    m.pipe(PAINT, (cx - 0.6, y + 0.7, cz - 0.5), (cx + 0.2, y + 1.7, cz - 0.5), 0.07, 6, tint=hexc("d8a52c"))
    m.pipe(PAINT, (cx + 0.2, y + 1.7, cz - 0.5), (cx + 0.6, y + 0.8, cz - 0.5), 0.06, 6, tint=hexc("d8a52c"))
    # the concentrator: crusher, conveyor, thickeners, the ore pile
    pl.gallery(m, (3.0, 1.0, 1.2), (6.0, 5.2, -4.4))
    pl.shed(m, 4.9, 8.0, -5.6, -2.6, 4.8, wall=hexc("8fa0a8"), roof=PALE, rise=0.7)
    pl.thickener(m, 6.2, 0.4, 1.5)
    pl.thickener(m, 5.6, 3.7, 1.25)
    pl.stockpile(m, 2.2, 5.2, 1.7, 1.7, hexc("a86a42"))
    m.box(DARK, (2.4, 0.1, 0.6), (3.6, 1.6, 1.9), bevel=0.04, seg=1)
    block(-5.4, -2.0, 5.6, 7.4, 2.0)
    truck(m, 0.4, 7.4, math.pi / 2, canvas=False)
    floodlight(m, 4.0, 6.6, 5.2)


{"dam": dam, "nuclear": nuclear, "energy": energy, "solar": solar, "port": port, "airport": airport, "industry": industry, "farm": farm, "road": road, "homes": homes, "mine": mine}[kind]()
m.finish(out)
