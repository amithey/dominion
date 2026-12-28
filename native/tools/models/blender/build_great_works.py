"""The six great national works (native/godot/scripts/great_works.gd), modelled in Blender.
python build_great_works.py -- <out.glb> <rail|fusion|spaceport|shield|water|capital>

  rail       a high-speed terminal: a wave of white ribs over three tracks, two streamlined trains, a glazed concourse
  fusion     a fusion power plant: the tokamak hall, magnet power bays, a cryogenic plant, heat exchangers, a switchyard
  spaceport  a launch site: a rocket on its pad with a tower and swing arms, lightning masts, propellant spheres, an assembly hall
  shield     a national air-shield command: a faceted radar pyramid, a great radome, launch cells, dishes, a bunker
  water      a desalination works: intake basins, a membrane hall, racks of pressure vessels, a dome, a water tower
  capital    a new government quarter: a twisting tower, a domed hall, terraced ministries, a pool and gardens
Front is +z; metres; the yard is at y 0.1 and everything stays within 9.6 m of the middle.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, hexc
from bl_parts import dish, fan, slats
import bl_plant as pl
from bl_civic import tree, lamp, flagpole, bench
from bl_dress import curtain, deck, bed, floodlight, paved, hedge

args = sys.argv[sys.argv.index("--") + 1:]
out, kind = args[0], args[1]
m = Model("work_" + kind)
rng = random.Random(41)
CONC, CLAD, METAL, DARK, GLASS, PAINT = "wall_concrete", "cladding", "metal", "steel_dark", "glass", "paint"
WHITE, PALE, GREY, STEEL = hexc("eceeea"), hexc("d4d8d6"), hexc("9aa2a6"), hexc("aeb6ba")
SKY = (1.5, 1.8, 2.0)


def ring(cx, y, cz, r, n, turn=0.0, sx=1.0, sz=1.0):
    return [(cx + math.cos(turn + math.tau * k / n) * r * sx, y, cz + math.sin(turn + math.tau * k / n) * r * sz) for k in range(n)]


def closed(points):
    return points + points[:1]


def block(x0, x1, z0, z1, h, glass=True, role=CLAD, tint=WHITE, storey=1.5, units=1):
    """An office or laboratory block: a plinth, walls with a glazed front, a flat roof with its machinery."""
    m.box(CONC, (x0 - 0.1, 0.1, z0 - 0.1), (x1 + 0.1, 0.6, z1 + 0.1), bevel=0.03, seg=1)
    m.box(role, (x0, 0.6, z0), (x1, h, z1), bevel=0.03, seg=1, tint=tint)
    if glass:
        for yaw, at, span in ((0.0, ((x0 + x1) / 2, 0, z1), x1 - x0), (math.pi / 2, (x1, 0, (z0 + z1) / 2), z1 - z0), (-math.pi / 2, (x0, 0, (z0 + z1) / 2), z1 - z0)):
            with m.frame(at, yaw=yaw):
                curtain(m, span - 0.5, 0.9, h - 0.3, storey, 1.0, (0.9, 1.05, 1.15), WHITE, rng)
    deck(m, x0, x1, z0, z1, h, rng, units=units, vents=2, duct=False)


# ---------------------------------------------------------------- high-speed rail
def train(z, x0, cars, stripe):
    """A streamlined train along x with its long nose at the +x end."""
    y, w = 0.62, 0.72
    section = lambda x, s, top: [(x, y, z - w * s), (x, y + 0.9 * top, z - w * s), (x, y + 1.45 * top, z - w * 0.72 * s), (x, y + 1.62 * top, z),
                                 (x, y + 1.45 * top, z + w * 0.72 * s), (x, y + 0.9 * top, z + w * s), (x, y, z + w * s)]
    x = x0
    for c in range(cars):
        m.loft(PAINT, [section(x, 1, 1), section(x + 3.5, 1, 1)], outward_from=(x + 1.7, y + 0.7, z), tint=WHITE)
        for s in (-1, 1):
            m.box(GLASS, (x + 0.15, y + 0.72, z + s * w - 0.02), (x + 3.35, y + 1.05, z + s * w + 0.02), tint=(0.8, 0.95, 1.1))
            m.box(PAINT, (x, y + 0.28, z + s * w - 0.015), (x + 3.5, y + 0.44, z + s * w + 0.015), tint=stripe)
        m.box("dark", (x + 3.5, y + 0.1, z - w * 0.85), (x + 3.62, y + 1.4, z + w * 0.85))
        for bx in (0.6, 2.9):
            m.box("dark", (x + bx - 0.45, 0.42, z - 0.5), (x + bx + 0.45, 0.72, z + 0.5), bevel=0.04, seg=1)
        x += 3.62
    nose = [(0.0, 1.0, 1.0), (0.7, 0.98, 0.95), (1.4, 0.9, 0.78), (2.0, 0.74, 0.55), (2.5, 0.5, 0.36), (2.8, 0.2, 0.22)]
    m.loft(PAINT, [section(x + d, s, t) for d, s, t in nose], outward_from=(x, y + 0.4, z), tint=WHITE)
    m.hull(GLASS, [(x + 0.75, y + 1.5, z - 0.4), (x + 0.75, y + 1.5, z + 0.4), (x + 1.5, y + 1.2, z - 0.42), (x + 1.5, y + 1.2, z + 0.42), (x + 0.8, y + 1.1, z)], tint=(0.5, 0.6, 0.7))
    for s in (-1, 1):
        m.cyl("glow_warm", (x + 2.2, y + 0.32, z + s * 0.34), 0.07, 0.07, 8)


def rail():
    for z in (-6.6, -3.6, -0.6):
        m.box(CONC, (-9.2 + abs(z) * 0.18, 0.1, z - 0.95), (9.2 - abs(z) * 0.18, 0.36, z + 0.95), bevel=0.03, seg=1, tint=(0.92, 0.92, 0.9))
        for s in (-0.42, 0.42):
            m.box(METAL, (-9.1 + abs(z) * 0.18, 0.36, z + s - 0.05), (9.1 - abs(z) * 0.18, 0.5, z + s + 0.05), tint=(1.2, 1.2, 1.25))
    for z in (-5.1, -2.1):                                        # platforms with a yellow edge, benches and lamps
        m.box(CONC, (-7.8, 0.1, z - 0.5), (7.8, 0.85, z + 0.5), bevel=0.03, seg=1)
        for s in (-1, 1):
            m.box("hazard", (-7.8, 0.85, z + s * 0.42 - 0.05), (7.8, 0.865, z + s * 0.42 + 0.05))
        for k in range(5):
            m.pipe(METAL, (-6 + k * 3, 0.85, z), (-6 + k * 3, 2.7, z), 0.05, 6)
            m.box("glow_warm", (-6.5 + k * 3, 2.64, z - 0.08), (-5.5 + k * 3, 2.7, z + 0.08))
    train(-3.6, -6.4, 3, hexc("2f62a8"))
    train(-0.6, -8.0, 2, hexc("b8372c"))
    # the roof: white ribs in a wave along x, glass between them
    ribs = 15
    rows = []
    for k in range(ribs):
        x = -8.4 + 16.8 * k / (ribs - 1)
        swell = 1.0 + 0.16 * math.sin(k * 0.9)
        hw = 4.9 * math.sqrt(max(0.35, 1.0 - (x / 11.5) ** 2))
        arc = [(x, 0.5 + 5.6 * swell * math.sin(math.pi * q / 14) ** 0.8, -3.6 - hw * math.cos(math.pi * q / 14)) for q in range(15)]
        rows.append(arc)
        for a, b in zip(arc, arc[1:]):
            m.pipe(PAINT, a, b, 0.11, 6, tint=WHITE)
    glazing = [[(x, y - 0.06, z) for x, y, z in arc[3:12]] for arc in rows]
    for k in range(ribs - 1):
        if k % 2 == 0:
            m.loft(GLASS, glazing[k:k + 2], outward_from=(0, 0, -3.6), tint=(1.3, 1.6, 1.8))
        else:
            m.loft(PAINT, glazing[k:k + 2], outward_from=(0, 0, -3.6), tint=PALE)
    for q in (4, 7, 10):
        for k in range(ribs - 1):
            m.pipe(PAINT, rows[k][q], rows[k + 1][q], 0.06, 5, tint=WHITE)
    # the concourse in front: a long glazed hall under a floating roof, a clock mast
    m.box(CONC, (-7.0, 0.1, 2.0), (7.0, 0.5, 5.6), bevel=0.03, seg=1)
    m.box(GLASS, (-6.6, 0.5, 2.3), (6.6, 3.0, 5.2), tint=(1.2, 1.5, 1.7))
    for k in range(14):
        x = -6.6 + k * 13.2 / 13
        m.box(PAINT, (x - 0.05, 0.5, 5.18), (x + 0.05, 3.0, 5.3), tint=WHITE)
    m.box("glow_window", (-6.4, 0.7, 5.19), (6.4, 1.6, 5.22))
    m.hull(PAINT, [(-7.6, 3.0, 1.7), (7.6, 3.0, 1.7), (-7.6, 3.0, 6.4), (7.6, 3.0, 6.4), (-7.2, 3.35, 2.1), (7.2, 3.35, 2.1), (-7.2, 3.2, 6.0), (7.2, 3.2, 6.0)], tint=WHITE)
    for x in (-5.0, -1.7, 1.7, 5.0):
        m.pipe(PAINT, (x, 0.1, 6.1), (x, 3.0, 6.1), 0.09, 8, tint=WHITE)
    m.pipe(METAL, (7.4, 0.1, 5.2), (7.4, 7.4, 5.2), 0.12, 10)
    m.box(PAINT, (7.0, 6.2, 4.8), (7.8, 7.2, 5.6), bevel=0.04, seg=1, tint=hexc("20303c"))
    m.box("glow_dim", (7.08, 6.3, 5.6), (7.72, 7.1, 5.63))
    for x in (-3.4, 3.4):
        bed(m, x, 7.7, 2.6, 0.9, rng)
    flagpole(m, -7.2, 5.6, 6.4)
    for x in (-5.5, 0.0, 5.5):
        lamp(m, x, 6.9, 3.4)


# ---------------------------------------------------------------- fusion
def fusion():
    n = 12                                                          # the tokamak hall: a twelve-sided drum, buttresses, a banded dome
    cx, cz, R = -1.6, -2.2, 5.0
    m.hull(CONC, ring(cx, 0.05, cz, R + 0.35, n) + ring(cx, 0.9, cz, R + 0.35, n))
    m.hull(CLAD, ring(cx, 0.9, cz, R, n) + ring(cx, 7.4, cz, R, n), tint=WHITE)
    for k in range(n):
        a = math.tau * (k + 0.5) / n
        with m.frame((cx, 0, cz), yaw=-a):
            r = R * math.cos(math.pi / n)
            m.box("glow_dim", (r - 0.02, 2.0, -0.28), (r + 0.03, 6.3, 0.28))
            m.box(CLAD, (r - 0.02, 1.7, -0.95), (r + 0.05, 1.9, 0.95), tint=GREY)
        b = math.tau * k / n
        with m.frame((cx, 0, cz), yaw=-b):
            m.hull(CONC, [(R - 0.2, 0.1, s) for s in (-0.24, 0.24)] + [(R + 1.0, 0.1, s) for s in (-0.24, 0.24)] + [(R - 0.2, 6.9, s) for s in (-0.2, 0.2)] + [(R + 0.25, 6.9, s) for s in (-0.2, 0.2)], tint=(1.05, 1.05, 1.03))
    m.tube(CLAD, (cx, 7.4, cz), R + 0.2, R - 0.6, 0.35, 48, tint=GREY)
    m.lathe(PAINT, (cx, 7.5, cz), [(0, 0), (4.6, 0), (4.4, 0.7), (3.7, 1.5), (2.5, 2.2), (1.2, 2.55), (0, 2.65)], 36, tint=PALE)
    for k in range(18):                                             # the magnet coils, a ring of copper ribs over the dome
        a = math.tau * k / 18
        prof = [(4.55, 7.6), (4.45, 8.25), (3.8, 9.1), (2.6, 9.8), (1.5, 10.1)]
        pts = [(cx + math.cos(a) * r, y, cz + math.sin(a) * r) for r, y in prof]
        for p, q in zip(pts, pts[1:]):
            m.pipe(PAINT, p, q, 0.13, 6, tint=hexc("b4683a"))
    m.cyl(DARK, (cx, 9.95, cz), 1.5, 0.3, 24)
    m.cyl("glow_cyan", (cx, 10.2, cz), 0.95, 0.12, 24)
    m.pipe(METAL, (cx, 10.2, cz), (cx, 12.2, cz), 0.06, 6)
    m.cyl("glow_red", (cx, 12.2, cz), 0.09, 0.14, 8)
    # the magnet power building and the control block on the right
    block(4.6, 8.4, -6.0, -1.2, 4.6, glass=False, tint=PALE, units=2)
    for k in range(5):
        slats(m, 4.95 + k * 0.7, 5.45 + k * 0.7, 1.2, 3.6, -1.18)
    block(3.6, 7.8, 1.2, 4.6, 3.6, units=1)
    m.box(CLAD, (3.0, 1.6, -3.9), (4.7, 2.9, -2.7), bevel=0.04, seg=1, tint=GREY)       # the bus duct into the hall
    # the cryogenic plant: cold boxes, helium tanks
    for k, h in enumerate((5.6, 4.6)):
        m.box(PAINT, (-8.2 + k * 1.7, 0.1, 3.3), (-6.8 + k * 1.7, h, 4.7), bevel=0.05, seg=1, tint=WHITE)
        pl.ladder(m, -7.5 + k * 1.7, 4.7, 0.3, h - 0.2)
    pl.bullet(m, -3.0, 5.0, 3.4, 0.62)
    pl.bullet(m, -3.0, 6.8, 3.4, 0.62)
    pl.pipe_rack(m, (-6.8, 2.6), (3.4, 2.6), levels=(2.3,), w=1.1)
    for k in range(3):                                              # dry coolers instead of steam towers
        x = 1.2 + k * 1.6
        m.box(METAL, (x - 0.7, 0.8, 6.0), (x + 0.7, 1.9, 7.6), bevel=0.03, seg=1, tint=(1.1, 1.12, 1.14))
        for s in (-0.6, 0.6):
            m.box(DARK, (x + s - 0.05, 0.1, 6.1), (x + s + 0.05, 0.8, 7.5))
        fan(m, (x, 1.9, 6.8), 0.55)
    for x in (6.2, 7.4):                                            # transformers
        m.box(METAL, (x - 0.45, 0.1, 5.4), (x + 0.45, 1.5, 6.6), bevel=0.05, seg=1, tint=(0.8, 0.9, 0.85))
        for q in (-0.25, 0.0, 0.25):
            m.pipe(PAINT, (x + q, 1.5, 6.0), (x + q, 2.3, 6.0), 0.06, 8, tint=hexc("c8b890"))
    floodlight(m, -8.3, 0.8, 5.0)


# ---------------------------------------------------------------- spaceport
def spaceport():
    px, pz = 2.6, -1.6                                             # the pad, its flame trench and the rocket
    m.hull(CONC, ring(px, 0.05, pz, 4.9, 8, math.pi / 8) + ring(px, 1.1, pz, 4.1, 8, math.pi / 8))
    m.box("dark", (px - 0.9, 1.0, pz + 0.6), (px + 0.9, 1.13, pz + 4.0))
    m.hull("dark", [(px - 0.9, 0.1, pz + 4.6), (px + 0.9, 0.1, pz + 4.6), (px - 0.9, 1.12, pz + 3.6), (px + 0.9, 1.12, pz + 3.6), (px - 0.9, 0.1, pz + 3.6), (px + 0.9, 0.1, pz + 3.6)])
    m.tube(METAL, (px, 1.1, pz), 1.4, 0.9, 0.5, 24)
    y = 1.7
    m.cyl(PAINT, (px, y, pz), 0.92, 7.6, 32, tint=WHITE)
    m.cyl(PAINT, (px, y + 2.6, pz), 0.935, 0.5, 32, tint=hexc("20262a"))
    m.cyl(PAINT, (px, y + 5.4, pz), 0.935, 0.28, 32, tint=hexc("20262a"))
    m.box("banner", (px - 0.3, y + 3.5, pz + 0.9), (px + 0.3, y + 5.0, pz + 0.95))
    m.cyl(PAINT, (px, y + 7.6, pz), 0.92, 0.4, 32, r2=1.12, tint=WHITE)
    m.lathe(PAINT, (px, y + 8.0, pz), [(0, 0), (1.12, 0), (1.12, 1.7), (1.0, 2.5), (0.72, 3.2), (0.35, 3.7), (0, 3.9)], 32, tint=WHITE)
    for s in (-1, 1):                                              # strap-on boosters
        m.cyl(PAINT, (px + s * 1.42, y - 0.1, pz), 0.46, 4.9, 20, tint=PALE)
        m.cyl(PAINT, (px + s * 1.42, y + 4.8, pz), 0.46, 1.0, 20, r2=0.05, tint=PALE)
        m.cyl("dark", (px + s * 1.42, y - 0.55, pz), 0.38, 0.45, 16, r2=0.24)
    m.cyl("dark", (px, y - 0.55, pz), 0.62, 0.6, 20, r2=0.4)
    tx, tz = px + 0.2, pz - 3.0                                    # the service tower and its swing arms
    pl.steel_tower(m, tx, tz, 14.2, 2.0, 1.7, tint=hexc("a34a35"), y0=1.0, bays=9, leg=0.11)
    for yy in (4.4, 7.2, 10.2):
        m.box(METAL, (tx - 0.35, yy, tz + 0.8), (tx + 0.35, yy + 0.12, pz - 0.95))
        m.box(PAINT, (tx - 0.35, yy + 0.12, tz + 0.8), (tx - 0.3, yy + 0.8, pz - 1.0), tint=hexc("a34a35"))
        m.box(PAINT, (tx + 0.3, yy + 0.12, tz + 0.8), (tx + 0.35, yy + 0.8, pz - 1.0), tint=hexc("a34a35"))
    m.box(DARK, (tx - 1.05, 15.1, tz - 1.05), (tx + 1.05, 15.3, tz + 1.05))
    m.pipe(METAL, (tx, 15.3, tz), (tx, 18.4, tz), 0.09, 8, r2=0.03)
    m.cyl("glow_red", (tx, 18.4, tz), 0.09, 0.15, 8)
    for x, z in ((px + 4.6, pz + 2.6), (px - 4.2, pz + 3.6), (px + 4.3, pz - 3.6)):      # lightning masts
        pl.steel_tower(m, x, z, 11.5, 0.8, 0.25, tint=PALE, bays=8, leg=0.05)
        m.pipe(METAL, (x, 11.6, z), (x, 14.0, z), 0.04, 6, r2=0.015)
    # propellant: a white sphere for each and the lines to the pad
    for x, z, r in ((-7.2, 4.4, 1.35), (-4.0, 5.6, 1.1)):
        for q in range(6):
            a = math.tau * q / 6
            m.pipe(METAL, (x + math.cos(a) * r * 0.85, 0.1, z + math.sin(a) * r * 0.85), (x + math.cos(a) * r * 0.9, r + 0.75, z + math.sin(a) * r * 0.9), 0.07, 6)
        m.lathe(PAINT, (x, 0.75, z), [(math.sin(math.pi * k / 14) * r, (1 - math.cos(math.pi * k / 14)) * r) for k in range(15)], 28, tint=WHITE)
        m.pipe(METAL, (x, 2 * r + 0.75, z), (x, 2 * r + 1.4, z), 0.07, 6)
    m.pipe(PAINT, (-5.6, 0.5, 4.4), (px - 3.0, 0.5, 4.4), 0.11, 8, tint=WHITE)
    m.pipe(PAINT, (px - 3.0, 0.5, 4.4), (px - 3.0, 1.0, pz + 1.5), 0.11, 8, tint=WHITE)
    # the assembly hall with its tall doors
    m.box(CONC, (-8.4, 0.1, -6.2), (-3.4, 0.7, -0.8), bevel=0.03, seg=1)
    m.box(CLAD, (-8.3, 0.7, -6.1), (-3.5, 8.6, -0.9), bevel=0.04, seg=1, tint=WHITE)
    for k in range(9):
        m.box(CLAD, (-8.1 + k * 0.56, 0.8, -0.92), (-8.04 + k * 0.56, 8.4, -0.84), tint=GREY)
    m.box(DARK, (-7.0, 0.7, -0.9), (-4.8, 7.4, -0.8))
    for k in range(6):
        m.box(PAINT, (-6.9, 0.8 + k * 1.1, -0.82), (-4.9, 1.75 + k * 1.1, -0.74), bevel=0.02, seg=1, tint=PALE)
    m.box("banner", (-8.05, 5.4, -0.84), (-7.25, 7.6, -0.78))
    deck(m, -8.3, -3.5, -6.1, -0.9, 8.6, rng, units=2, vents=3)
    m.box("asphalt", (-6.8, 0.1, -0.8), (-5.0, 0.13, 2.6))
    m.box("asphalt", (-6.8, 0.1, 1.2), (0.0, 0.135, 2.6))
    dish(m, (1.0, 0.1, 6.6), 1.0, 0.6, 0.7)
    block(3.4, 6.6, 5.2, 7.4, 2.4)
    floodlight(m, 0.2, 4.6, 5.4)


# ---------------------------------------------------------------- the national shield
def shield():
    # a truncated pyramid with a phased array on three faces
    bx, bz = -3.2, -3.0
    base, top, h = 4.3, 2.3, 7.8
    lo = [(bx - base, 0.05, bz - base), (bx + base, 0.05, bz - base), (bx + base, 0.05, bz + base), (bx - base, 0.05, bz + base)]
    hi = [(bx - top, h, bz - top), (bx + top, h, bz - top), (bx + top, h, bz + top), (bx - top, h, bz + top)]
    m.hull(CONC, lo + hi, tint=(1.0, 1.0, 0.97))
    tilt = math.atan2(base - top, h)
    for yaw in (0.0, math.pi / 2, -math.pi / 2):
        with m.frame((bx, 0.05, bz), yaw=yaw):
            with m.frame((0, 0, base), pitch=-tilt):
                m.cyl(CONC, (0, 0, 0), 0.01, 0.01, 6)
                n = 8                                               # an eight-sided face of small square elements
                face = [(math.cos(math.tau * (k + 0.5) / n) * 1.95, 4.4 + math.sin(math.tau * (k + 0.5) / n) * 1.95) for k in range(n)]
                m.hull(DARK, [(x, y, 0.0) for x, y in face] + [(x, y, 0.16) for x, y in face])
                for i in range(-6, 7):
                    for j in range(-6, 7):
                        x, y = i * 0.27, j * 0.27
                        if max(abs(x), abs(y), (abs(x) + abs(y)) * 0.74) < 1.68:
                            m.box(PAINT, (x - 0.1, 4.4 + y - 0.1, 0.15), (x + 0.1, 4.4 + y + 0.1, 0.2), tint=hexc("6f8278"))
                m.box("dark", (-1.2, 0.5, -0.05), (1.2, 1.7, 0.06))
    m.box(DARK, (bx - 1.5, h, bz - 1.5), (bx + 1.5, h + 0.5, bz + 1.5), bevel=0.03, seg=1)
    pl.parapet(m, bx - top, bx + top, bz - top, bz + top, h)
    m.pipe(METAL, (bx + 1.0, h, bz - 1.0), (bx + 1.0, h + 3.6, bz - 1.0), 0.06, 6)
    m.cyl("glow_red", (bx + 1.0, h + 3.6, bz - 1.0), 0.09, 0.14, 8)
    # the great radome on its drum
    m.cyl(CONC, (5.2, 0.1, -4.2), 2.7, 2.0, 28)
    m.tube(METAL, (5.2, 2.1, -4.2), 2.95, 2.3, 0.14, 28)
    m.geodome(PAINT, (5.2, 2.6, -4.2), 2.75, 2.75, freq=3, tint=WHITE)
    m.tube(PAINT, (5.2, 1.9, -4.2), 2.72, 2.4, 0.8, 28, tint=WHITE)
    # vertical launch cells in an earth berm: sixteen hatches, two of them open
    m.hull("turf", [(1.4, 0.05, 1.0), (9.0, 0.05, 1.0), (1.4, 0.05, 6.4), (8.0, 0.05, 6.4), (2.2, 1.3, 1.8), (7.8, 1.3, 1.8), (2.2, 1.3, 5.6), (7.2, 1.3, 5.6)])
    m.box(CONC, (2.5, 1.0, 2.0), (7.3, 1.45, 5.4), bevel=0.04, seg=1)
    for i in range(4):
        for j in range(4):
            x, z = 3.1 + i * 1.18, 2.4 + j * 0.86
            m.box(METAL, (x - 0.42, 1.45, z - 0.32), (x + 0.42, 1.55, z + 0.32), bevel=0.02, seg=1, tint=hexc("65715f"))
            if (i, j) in ((1, 1), (2, 2)):
                m.box("dark", (x - 0.34, 1.54, z - 0.26), (x + 0.34, 1.57, z + 0.26))
                m.hull(METAL, [(x - 0.42, 1.55, z - 0.32), (x + 0.42, 1.55, z - 0.32), (x - 0.42, 1.55, z - 0.4), (x + 0.42, 1.55, z - 0.4), (x - 0.42, 2.25, z - 0.62), (x + 0.42, 2.25, z - 0.62), (x + 0.42, 2.25, z - 0.7), (x - 0.42, 2.25, z - 0.7)], tint=hexc("65715f"))
                m.cyl(PAINT, (x, 1.5, z), 0.16, 0.35, 12, r2=0.02, tint=WHITE)
    # the command bunker and its dishes
    m.box(CONC, (-7.4, 0.1, 3.4), (-1.6, 2.6, 7.0), bevel=0.12, seg=2)
    m.box(DARK, (-5.4, 0.1, 6.98), (-3.6, 1.9, 7.08), bevel=0.03, seg=1)
    m.box("hazard", (-5.6, 1.9, 7.0), (-3.4, 2.05, 7.1))
    m.box("banner", (-3.0, 0.9, 7.0), (-2.0, 2.2, 7.05))
    for x, r, yaw in ((-6.2, 1.05, -0.4), (-3.4, 0.85, 0.5)):
        dish(m, (x, 2.6, 5.0), r, yaw, 0.8)
    floodlight(m, 0.4, 5.6, 5.2)
    floodlight(m, 8.0, -0.2, 5.2)


# ---------------------------------------------------------------- water
def water():
    for x, z, r in ((-5.4, -4.6, 3.0), (0.9, -5.8, 2.4)):          # round clarifiers with a turning bridge
        m.tube(CONC, (x, 0.05, z), r, r - 0.25, 1.4, 40)
        m.cyl(GLASS, (x, 0.9, z), r - 0.2, 0.22, 40, tint=(0.5, 1.5, 1.9))
        m.cyl(CONC, (x, 0.9, z), 0.4, 1.0, 16)
        with m.frame((x, 0, z), yaw=0.5):
            m.box(METAL, (-0.05, 1.5, -0.25), (r, 1.62, 0.25))
            pl.rail(m, [(0.2, 0.24), (r, 0.24)], 1.62, 0.7, 0.018, 0.8)
    # the membrane hall: a long building under a wave of a roof, racks of pressure vessels seen through its glass front
    m.box(CONC, (-8.0, 0.1, 0.2), (3.0, 0.6, 5.0), bevel=0.03, seg=1)
    m.box(CLAD, (-7.8, 0.6, 0.4), (2.8, 3.4, 1.0), tint=WHITE)
    for x in (-7.8, 2.65):
        m.box(CLAD, (x, 0.6, 0.4), (x + 0.15, 3.4, 4.8), tint=WHITE)
    for i in range(6):
        x = -7.3 + i * 1.65
        for j in range(5):
            for q in range(4):
                m.pipe(PAINT, (x + q * 0.34, 0.85 + j * 0.42, 1.4), (x + q * 0.34, 0.85 + j * 0.42, 4.3), 0.14, 10, tint=WHITE)
                m.pipe(PAINT, (x + q * 0.34, 0.85 + j * 0.42, 4.3), (x + q * 0.34, 0.85 + j * 0.42, 4.38), 0.16, 10, tint=hexc("2f7fb0"))
    for k in range(12):
        x = -7.75 + k * 10.5 / 11
        m.box(PAINT, (x - 0.05, 0.6, 4.72), (x + 0.05, 3.5, 4.84), tint=GREY)
    wave = lambda x: 3.6 + 0.55 * math.sin((x + 8.2) * 1.12)
    n = 44
    skin = [[(-8.3 + 11.4 * k / n, wave(-8.3 + 11.4 * k / n) + up, z) for k in range(n + 1)] for z, up in ((0.1, 0.0), (5.5, 0.0))]
    m.loft(CLAD, skin, outward_from=(-2.5, -20, 2.8), tint=WHITE)
    m.loft(CLAD, [[(x, y - 0.18, z) for x, y, z in row] for row in skin], outward_from=(-2.5, 20, 2.8), tint=PALE)
    m.loft(CLAD, [[(x, y, 5.5) for x, y, _ in skin[1]], [(x, y - 0.18, 5.5) for x, y, _ in skin[1]]], outward_from=(-2.5, 3, -5), tint=hexc("2f7fb0"))
    # the digester dome, the product tanks and the water tower
    m.cyl(CONC, (6.2, 0.1, -4.4), 2.3, 1.7, 36)
    m.geodome(PAINT, (6.2, 1.8, -4.4), 2.3, 1.8, freq=3, tint=hexc("a9c4cf"))
    pl.storage_tank(m, 5.6, 0.6, 1.6, 3.2, band=hexc("2f7fb0"))
    tx, tz = 6.6, 5.0
    m.lathe(CONC, (tx, 0.1, tz), [(0, 0), (1.1, 0), (0.62, 1.2), (0.5, 4.0), (0.55, 8.4), (0, 8.4)], 24, tint=(1.1, 1.1, 1.08))
    m.lathe(PAINT, (tx, 8.0, tz), [(0, 0), (0.7, 0.1), (2.2, 1.5), (2.45, 2.2), (2.3, 2.7), (1.2, 3.1), (0, 3.2)], 32, tint=WHITE)
    m.tube(PAINT, (tx, 9.95, tz), 2.49, 2.2, 0.22, 32, tint=hexc("2f7fb0"))
    m.cyl("glow_red", (tx, 11.2, tz), 0.07, 0.16, 8)
    for z, tint in ((-1.4, WHITE), (-1.95, hexc("2f7fb0"))):       # the great intake mains
        m.pipe(PAINT, (-8.4, 0.75, z), (4.6, 0.75, z), 0.26, 14, tint=tint)
        for k in range(7):
            m.pipe(PAINT, (-8.0 + k * 2.0, 0.75, z), (-7.9 + k * 2.0, 0.75, z), 0.33, 14, tint=tint)
            m.box(CONC, (-8.05 + k * 2.0, 0.1, z - 0.2), (-7.85 + k * 2.0, 0.55, z + 0.2))
    for x in (-6.0, -2.5, 1.0):
        tree(m, x, 7.4, 1.7, 0.8)
    lamp(m, 3.6, 6.6, 3.2)


# ---------------------------------------------------------------- the new capital
def capital():
    paved(m, -5.2, 5.2, 3.2, 8.0, rng, size=1.3)
    # a twisting tower, eighteen floors
    tx, tz, floors, step = -3.9, -3.6, 18, 0.86
    prev = None
    for f in range(floors + 1):
        r = 2.75 - 0.95 * (f / floors) ** 1.4
        turn = math.radians(5.2) * f
        shape = ring(tx, 0.6 + f * step, tz, r, 20, turn, 1.0, 0.82)
        c, s = math.cos(turn), math.sin(turn)
        shape = [(tx + math.cos(math.tau * k / 20) * r * c - math.sin(math.tau * k / 20) * r * 0.78 * s, 0.6 + f * step, tz + math.cos(math.tau * k / 20) * r * s + math.sin(math.tau * k / 20) * r * 0.78 * c) for k in range(20)]
        if prev:
            m.hull(GLASS, prev + [(x, y - 0.12, z) for x, y, z in shape], tint=(1.1, 1.4, 1.6) if f % 2 else (0.95, 1.2, 1.4))
            m.loft("glow_window", [closed([(tx + (x - tx) * 1.006, y + 0.3, tz + (z - tz) * 1.006) for x, y, z in prev])[2:7], closed([(tx + (x - tx) * 1.006, y + 0.58, tz + (z - tz) * 1.006) for x, y, z in prev])[2:7]], outward_from=(tx, prev[0][1], tz))
        rim = [(tx + (x - tx) * 1.05, y, tz + (z - tz) * 1.05) for x, y, z in shape]
        m.hull(PAINT, [(x, y - 0.13, z) for x, y, z in rim] + rim, tint=WHITE)
        prev = shape
    crown_y = 0.6 + floors * step
    m.cyl(DARK, (tx, crown_y, tz), 1.1, 0.5, 16)
    m.pipe(METAL, (tx, crown_y + 0.5, tz), (tx, crown_y + 4.2, tz), 0.1, 8, r2=0.03)
    m.cyl("glow_red", (tx, crown_y + 4.2, tz), 0.09, 0.15, 8)
    m.cyl(CONC, (tx, 0.05, tz), 3.4, 0.55, 32)
    # the assembly: a colonnaded drum under a great dome
    ax, az = 4.2, -2.6
    m.cyl("stone", (ax, 0.05, az), 4.3, 0.5, 40)
    m.cyl("stone", (ax, 0.5, az), 3.9, 0.3, 40)
    m.cyl(GLASS, (ax, 0.8, az), 2.95, 2.7, 40, tint=SKY)
    for k in range(24):
        a = math.tau * k / 24
        m.cyl("stone", (ax + math.cos(a) * 3.55, 0.8, az + math.sin(a) * 3.55), 0.17, 2.7, 12, r2=0.14)
    m.tube("stone", (ax, 3.5, az), 3.95, 2.9, 0.5, 40)
    m.cyl("stone", (ax, 3.9, az), 3.3, 0.9, 40)
    for k in range(20):
        a = math.tau * k / 20
        with m.frame((ax, 0, az), yaw=-a):
            m.box("glow_window", (3.28, 4.1, -0.24), (3.32, 4.6, 0.24))
    m.lathe("copper", (ax, 4.8, az), [(0, 0), (3.25, 0), (3.1, 0.8), (2.6, 1.7), (1.8, 2.45), (0.9, 2.85), (0, 2.95)], 40, tint=(1.0, 1.25, 1.15))
    for k in range(16):
        a = math.tau * k / 16
        pts = [(ax + math.cos(a) * r, 4.83 + y, az + math.sin(a) * r) for r, y in ((3.25, 0), (3.1, 0.8), (2.6, 1.7), (1.8, 2.45), (0.9, 2.85))]
        for p, q in zip(pts, pts[1:]):
            m.pipe("gold", p, q, 0.045, 5)
    m.cyl("stone", (ax, 7.7, az), 0.55, 0.8, 16)
    m.lathe("gold", (ax, 8.5, az), [(0, 0), (0.6, 0), (0.45, 0.45), (0.12, 0.8), (0, 1.5)], 16)
    # terraced ministries with roof gardens on the wings
    for s in (-1, 1):
        for t in range(3):
            x0, x1 = s * (5.0 + 0.0 * t), s * (8.3 - t * 0.7)
            lo, hi = min(x0, x1), max(x0, x1)
            z0, z1 = 2.4 + t * 0.35, 5.6 - t * 0.5
            y0, y1 = 0.1 + t * 1.5, 1.6 + t * 1.5
            m.box("stone", (lo, y0, z0), (hi, y1, z1), bevel=0.03, seg=1, tint=(1.05, 1.03, 0.98))
            for k in range(5):
                x = lo + 0.35 + k * (hi - lo - 0.7) / 4
                m.box("glow_window", (x - 0.2, y0 + 0.45, z1 - 0.01), (x + 0.2, y1 - 0.25, z1 + 0.03))
            m.box(CONC, (lo - 0.05, y1 - 0.08, z0 - 0.05), (hi + 0.05, y1 + 0.06, z1 + 0.05), bevel=0.02, seg=1)
            edge = (hi - 0.35) if s > 0 else (lo + 0.35)
            hedge(m, (edge, z0 + 0.3), (edge, z1 - 0.3), h=0.4 + y1, rng=rng) if t == -1 else None
    # the axis: a long pool, flags, trees
    m.box("stone", (-1.3, 0.05, 1.9), (1.3, 0.42, 8.4), bevel=0.03, seg=1)
    m.box(GLASS, (-1.05, 0.4, 2.1), (1.05, 0.45, 8.2), tint=(0.5, 1.4, 1.8))
    for k in range(4):
        m.pipe(PAINT, (0, 0.44, 3.0 + k * 1.5), (0, 1.3, 3.0 + k * 1.5), 0.07, 6, r2=0.02, tint=WHITE)
    for s in (-1, 1):
        for k in range(3):
            tree(m, s * 2.5, 3.6 + k * 1.8, 1.8, 0.75)
        flagpole(m, s * 1.9, 1.4, 6.2)
        lamp(m, s * 3.6, 7.0, 3.2)
        bench(m, s * 3.6, 5.4)


{"rail": rail, "fusion": fusion, "spaceport": spaceport, "shield": shield, "water": water, "capital": capital}[kind]()
m.finish(out)
