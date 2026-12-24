"""The building-site kit, modelled in Blender.   blender -b -P build_construction.py -- <out folder>

What stands on a construction site (scripts/construction.gd puts it together and moves it): a tracked excavator in four parts
(tracks, turning house with its cab, boom, stick with the bucket) whose origins are their pivots; a tower crane as a two-metre
mast section and a slewing top; a hoist hook with its load; and two yards of materials (bricks, sand, mixer, reinforcing bars;
timber, blocks, skip, site cabin).
Each part is its own .glb. The front is +z, a digging arm reaches along +z, the crane's jib along +z.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, hexc

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
YELLOW, WORN = hexc("e2a41c"), hexc("b8831a")
RED, WHITE = hexc("b8382c"), hexc("e8e4d8")
DARK, METAL, PAINT, CONC, WOOD = "steel_dark", "metal", "paint", "wall_concrete", "wood"


def save(m):
    m.finish(os.path.join(out, m.name + ".glb"))


# ---------------------------------------------------------------- the excavator
def digger_tracks():
    m = Model("site_digger_tracks")
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.62, s * 1.1))
        m.box("dark", (x0, 0.04, -1.45), (x1, 0.66, 1.45), bevel=0.26, seg=3, tint=(4.5, 4.2, 3.8))
        for k in range(13):                                     # the shoes of the track, above and below
            z = -1.2 + k * 0.2
            for y in (0.0, 0.62):
                m.box(DARK, (x0 - 0.02, y, z), (x1 + 0.02, y + 0.07, z + 0.12), bevel=0.01, seg=1)
        side = s * 1.1
        for k in range(5):
            m.pipe(METAL, (side - 0.02 * s, 0.24, -1.0 + k * 0.5), (side + 0.04 * s, 0.24, -1.0 + k * 0.5), 0.13, 10)
        for z in (-1.1, 1.1):
            m.pipe(PAINT, (side - 0.02 * s, 0.36, z), (side + 0.05 * s, 0.36, z), 0.22, 12, tint=WORN)
    m.box(DARK, (-0.65, 0.3, -0.8), (0.65, 0.62, 0.8), bevel=0.06, seg=1)
    m.cyl(METAL, (0, 0.6, 0), 0.62, 0.16, 20)
    save(m)


def digger_house():
    m = Model("site_digger_house")                              # stands on the turntable; y = 0 is its floor
    m.box(PAINT, (-1.05, 0.02, -1.55), (1.05, 0.34, 0.85), bevel=0.05, seg=2, tint=WORN)
    m.box(PAINT, (-1.02, 0.34, -1.5), (1.02, 1.12, -0.35), bevel=0.14, seg=3, tint=YELLOW)     # engine
    m.box(PAINT, (-1.08, 0.1, -1.95), (1.08, 0.98, -1.45), bevel=0.2, seg=3, tint=WORN)        # counterweight
    m.box(PAINT, (0.3, 0.34, -0.4), (1.02, 0.92, 0.8), bevel=0.06, seg=2, tint=YELLOW)         # tank beside the boom
    for k in range(6):
        m.box(DARK, (-0.8, 0.5 + k * 0.08, -1.0), (-1.035, 0.54 + k * 0.08, -0.5))
    m.pipe(DARK, (0.55, 1.1, -0.9), (0.55, 1.5, -0.95), 0.06, 8)
    # the cab
    m.box("glass", (-0.98, 0.62, -0.28), (-0.2, 1.62, 0.8), bevel=0.05, seg=2, tint=(1.6, 1.6, 1.6))
    m.box(PAINT, (-1.0, 0.3, -0.3), (-0.18, 0.66, 0.83), bevel=0.05, seg=2, tint=YELLOW)
    m.box(PAINT, (-1.03, 1.6, -0.34), (-0.15, 1.72, 0.88), bevel=0.05, seg=2, tint=YELLOW)
    for x in (-0.97, -0.21):
        for z in (-0.27, 0.79):
            m.pipe(PAINT, (x, 0.6, z), (x, 1.64, z), 0.045, 6, tint=YELLOW)
    m.cyl("glow_warm", (-0.6, 1.72, 0.1), 0.06, 0.1, 8)
    for x in (-0.06, 0.26):
        m.box(DARK, (x - 0.05, 0.3, 0.5), (x + 0.05, 0.75, 1.05), bevel=0.03, seg=1)            # the boom's foot
    save(m)


def girder(m, pts, w, tint):
    """A box girder through (y, z, depth) stations."""
    hw = w / 2
    for (y0, z0, d0), (y1, z1, d1) in zip(pts, pts[1:]):
        l = math.hypot(y1 - y0, z1 - z0)
        ny, nz = (z1 - z0) / l, -(y1 - y0) / l
        ring = []
        for y, z, d in ((y0, z0, d0), (y1, z1, d1)):
            for s in (-1, 1):
                for x in (-hw, hw):
                    ring.append((x, y + ny * s * d / 2, z + nz * s * d / 2))
        m.hull(PAINT, ring, tint=tint)


def digger_boom():
    m = Model("site_digger_boom")                               # pivot at the boom's foot, reaching up and out to (1.55, 2.35)
    girder(m, [(0.0, 0.0, 0.26), (1.35, 0.85, 0.44), (1.75, 1.45, 0.42), (1.55, 2.35, 0.24)], 0.3, YELLOW)
    for x in (-0.24, 0.24):
        m.pipe(PAINT, (x, 0.0, 0.42), (x, 0.75, 0.9), 0.075, 10, tint=WORN)
        m.pipe(METAL, (x, 0.75, 0.9), (x, 1.32, 1.02), 0.045, 10)
    m.pipe(PAINT, (0, 1.98, 1.25), (0, 2.03, 1.95), 0.075, 10, tint=WORN)
    m.pipe(METAL, (0, 2.03, 1.95), (0, 1.95, 2.5), 0.042, 10)
    m.pipe(DARK, (-0.22, 1.55, 2.35), (0.22, 1.55, 2.35), 0.08, 10)
    save(m)


def digger_stick():
    m = Model("site_digger_stick")                              # pivot at the boom's tip; the bucket hangs at (-1.55, 0.35)
    girder(m, [(0.38, 0.14, 0.18), (0.0, 0.08, 0.32), (-1.5, 0.35, 0.18)], 0.22, YELLOW)
    m.pipe(METAL, (0, 0.1, 0.32), (0, -1.05, 0.5), 0.045, 8)
    hw = 0.36
    shell = [(-1.42, 0.3), (-1.5, 0.62), (-1.86, 0.78), (-2.2, 0.62), (-2.3, 0.22)]             # the bucket's back, (y, z)
    for (y0, z0), (y1, z1) in zip(shell, shell[1:]):
        m.hull(DARK, [(x, y, z) for x in (-hw, hw) for y, z in ((y0, z0), (y1, z1), (y0 + 0.02, z0 - 0.05), (y1 + 0.05, z1 - 0.04))])
    for x in (-hw, hw):
        m.hull(DARK, [(x + d, y, z) for d in (-0.02, 0.02) for y, z in shell])
    for k in range(4):
        x = -0.27 + k * 0.18
        m.hull(METAL, [(x - 0.04, -2.27, 0.24), (x + 0.04, -2.27, 0.24), (x - 0.04, -2.31, 0.16), (x + 0.04, -2.31, 0.16), (x, -2.34, 0.02)])
    m.hull("earth", [(x, y, z) for x in (-hw + 0.03, hw - 0.03) for y, z in ((-1.5, 0.36), (-1.6, 0.66), (-1.95, 0.7), (-2.2, 0.32))], tint=(0.8, 0.7, 0.6))
    save(m)


# ---------------------------------------------------------------- the tower crane
def lattice_box(m, w, y0, y1, bays, tint):
    h = w / 2
    for x in (-h, h):
        for z in (-h, h):
            m.pipe(PAINT, (x, y0, z), (x, y1, z), 0.05, 6, tint=tint)
    step = (y1 - y0) / bays
    for k in range(bays):
        a, b = y0 + k * step, y0 + (k + 1) * step
        if k % 2:
            a, b = b, a
        for s in (-h, h):
            m.pipe(PAINT, (-h, a, s), (h, b, s), 0.026, 5, tint=tint)
            m.pipe(PAINT, (s, a, -h), (s, b, h), 0.026, 5, tint=tint)
        for s in (-h, h):
            m.pipe(PAINT, (-h, y0 + k * step, s), (h, y0 + k * step, s), 0.026, 5, tint=tint)
            m.pipe(PAINT, (s, y0 + k * step, -h), (s, y0 + k * step, h), 0.026, 5, tint=tint)


def crane():
    m = Model("site_crane_foot")
    m.box(CONC, (-1.0, -0.4, -1.0), (1.0, 0.3, 1.0), bevel=0.05, seg=1)
    for x in (-0.75, 0.75):
        for z in (-0.75, 0.75):
            m.box(CONC, (x - 0.24, 0.3, z - 0.24), (x + 0.24, 0.72, z + 0.24), bevel=0.04, seg=1, tint=(0.85, 0.85, 0.85))
    save(m)
    m = Model("site_crane_mast")                                # two metres, stacked
    lattice_box(m, 0.8, 0.0, 2.0, 2, YELLOW)
    save(m)
    m = Model("site_crane_top")                                 # slews about its origin; jib 10.5 m along +z
    m.cyl(METAL, (0, 0, 0), 0.55, 0.22, 18)
    m.box("glass", (0.45, -0.75, -0.05), (1.15, 0.2, 0.85), bevel=0.05, seg=1, tint=(1.5, 1.5, 1.5))
    m.box(PAINT, (0.42, 0.16, -0.1), (1.18, 0.28, 0.9), bevel=0.03, seg=1, tint=YELLOW)
    m.box(PAINT, (0.42, -0.88, -0.1), (1.18, -0.55, 0.9), bevel=0.03, seg=1, tint=YELLOW)
    lattice_box(m, 0.55, 0.2, 2.2, 2, YELLOW)
    m.pipe(PAINT, (0, 2.15, 0), (0, 2.7, 0), 0.06, 6, tint=YELLOW)
    # the jib: a triangular truss
    n, l = 12, 10.5
    for x in (-0.36, 0.36):
        m.pipe(PAINT, (x, 0.45, 0.2), (x, 0.45, l), 0.045, 6, tint=YELLOW)
    m.pipe(PAINT, (0, 1.05, 0.2), (0, 0.95, l - 0.4), 0.045, 6, tint=YELLOW)
    for k in range(n):
        z0, z1 = 0.3 + k * (l - 0.5) / n, 0.3 + (k + 1) * (l - 0.5) / n
        for x in (-0.36, 0.36):
            m.pipe(PAINT, (x, 0.45, z0), (0, 1.0, (z0 + z1) / 2), 0.022, 5, tint=YELLOW)
            m.pipe(PAINT, (0, 1.0, (z0 + z1) / 2), (x, 0.45, z1), 0.022, 5, tint=YELLOW)
        m.pipe(PAINT, (-0.36, 0.45, z0), (0.36, 0.45, z0), 0.022, 5, tint=YELLOW)
    # the counter-jib with its ballast and winch
    for x in (-0.36, 0.36):
        m.pipe(PAINT, (x, 0.45, -0.2), (x, 0.45, -4.2), 0.05, 6, tint=YELLOW)
    m.box(METAL, (-0.36, 0.42, -4.0), (0.36, 0.46, -0.3), tint=(0.7, 0.7, 0.7))
    for k in range(3):
        m.box(CONC, (-0.42, -0.45, -4.2 + k * 0.42), (0.42, 0.75, -3.84 + k * 0.42), bevel=0.03, seg=1)
    m.box(DARK, (-0.3, 0.46, -2.5), (0.3, 0.95, -1.7), bevel=0.06, seg=1)
    m.wire(DARK, [(0, 2.68, 0), (0, 1.02, 4.4)], r=0.022)
    m.wire(DARK, [(0, 2.68, 0), (0, 0.96, 8.6)], r=0.022)
    m.wire(DARK, [(0, 2.68, 0), (0, 0.5, -3.9)], r=0.03)
    m.cyl("glow_red", (0, 2.7, 0), 0.07, 0.12, 8)
    save(m)
    m = Model("site_crane_load")                                # hangs from the trolley; y = 0 is the hook
    m.box(DARK, (-0.14, -0.1, -0.1), (0.14, 0.24, 0.1), bevel=0.04, seg=1)
    for x in (-0.75, 0.75):
        m.wire(DARK, [(0, -0.05, 0), (x, -0.9, 0)], r=0.018)
    for k in range(5):
        m.box(DARK if k % 2 else METAL, (-1.3, -1.14 + (k // 3) * 0.12, -0.26 + (k % 3) * 0.19), (1.3, -1.03 + (k // 3) * 0.12, -0.13 + (k % 3) * 0.19), tint=(0.75, 0.42, 0.3))
    save(m)


# ---------------------------------------------------------------- the materials
rng = random.Random(41)


def pallet(m, x, z, yaw, what):
    with m.frame((x, 0, z), yaw=yaw):
        for k in range(5):
            m.box(WOOD, (-0.55, 0.1, -0.5 + k * 0.215), (0.55, 0.14, -0.36 + k * 0.215), tint=(0.9, 0.8, 0.65))
        for k in (-0.5, -0.05, 0.4):
            m.box(WOOD, (k, 0.0, -0.5), (k + 0.1, 0.1, 0.5), tint=(0.7, 0.6, 0.5))
        rows = 4 if what == "brick" else 3
        for r in range(rows):
            for a in range(4):
                for b in range(3):
                    if r == rows - 1 and rng.random() < 0.4:
                        continue
                    y, h = 0.15 + r * (0.6 / rows) , 0.6 / rows - 0.015
                    m.box("brick" if what == "brick" else CONC, (-0.52 + a * 0.26, y, -0.48 + b * 0.32), (-0.28 + a * 0.26, y + h, -0.18 + b * 0.32), bevel=0.012, seg=1,
                          tint=(1.0 + rng.uniform(-0.12, 0.04),) * 3)


def heap(m, role, x, z, r, h, tint=(1, 1, 1)):
    m.grid(role, x - r, x + r, z - r, z + r, lambda a, b: h * max(0.0, 1.0 - math.hypot(a - x, b - z) / r) ** 0.85
           + 0.05 * math.sin(a * 7.0 + b * 5.0) * max(0.0, 1.0 - math.hypot(a - x, b - z) / r) - 0.03, nx=12, nz=12, tint=tint)


def yards():
    m = Model("site_yard_a")                                    # bricks, sand, a mixer, reinforcing bars: 5.5 x 3 m
    pallet(m, -2.1, -0.4, 0.1, "brick")
    pallet(m, -0.75, -0.55, -0.12, "brick")
    pallet(m, -1.5, 0.95, 0.5, "block")
    heap(m, "sandbag", 1.1, -0.35, 1.05, 0.72, tint=(1.0, 0.95, 0.85))
    heap(m, "gravel", 2.45, 0.35, 0.8, 0.5)
    # the mixer
    with m.frame((0.35, 0, 1.15), yaw=0.7):
        for x in (-0.32, 0.32):
            m.pipe(PAINT, (x, 0.0, -0.4), (x, 0.75, 0), 0.03, 6, tint=RED)
            m.pipe(PAINT, (x, 0.0, 0.4), (x, 0.75, 0), 0.03, 6, tint=RED)
            m.pipe("dark", (x - 0.05, 0.16, -0.42), (x + 0.05, 0.16, -0.42), 0.16, 12, tint=(4, 4, 4))
        with m.frame((0, 0.8, 0), pitch=0.7):
            m.cyl(PAINT, (0, -0.35, 0), 0.24, 0.3, 14, r2=0.42, tint=hexc("d8782a"))
            m.cyl(PAINT, (0, -0.05, 0), 0.42, 0.22, 14, tint=hexc("d8782a"))
            m.cyl(PAINT, (0, 0.17, 0), 0.42, 0.34, 14, r2=0.22, tint=hexc("d8782a"), cap=False)
    for k in range(9):                                          # reinforcing bars on two bearers
        m.pipe(DARK, (-0.3 + rng.uniform(-0.1, 0.1), 0.14 + (k % 2) * 0.05, 1.95 + k * 0.05), (2.8 + rng.uniform(-0.1, 0.1), 0.14 + (k % 2) * 0.05, 1.95 + k * 0.05), 0.022, 5, tint=(1.0, 0.52, 0.34))
    for x in (0.2, 2.2):
        m.box(WOOD, (x, 0.0, 1.85), (x + 0.12, 0.11, 2.45))
    save(m)
    m = Model("site_yard_b")                                    # timber, blocks, a skip and the site cabin
    m.box(PAINT, (-2.75, 0.18, -0.95), (-0.35, 1.95, 0.25), bevel=0.05, seg=1, tint=hexc("d6d2c4"))
    m.box(PAINT, (-2.8, 1.95, -1.0), (-0.3, 2.05, 0.3), bevel=0.03, seg=1, tint=hexc("3f6f86"))
    m.box(PAINT, (-2.77, 0.2, -0.97), (-0.33, 0.42, 0.27), tint=hexc("3f6f86"))
    m.box("glass", (-2.45, 0.95, 0.24), (-1.6, 1.55, 0.28), tint=(1.7, 1.7, 1.7))
    m.box(PAINT, (-1.25, 0.25, 0.24), (-0.65, 1.7, 0.29), tint=hexc("8f8a7a"))
    for x in (-2.5, -0.65):
        m.box(CONC, (x - 0.15, 0.0, -0.8), (x + 0.15, 0.2, 0.1))
    for r in range(4):                                          # planks
        for k in range(5):
            m.box(WOOD, (0.15 + rng.uniform(-0.08, 0.08), 0.1 + r * 0.075, -0.95 + k * 0.17), (2.7 + rng.uniform(-0.1, 0.1), 0.16 + r * 0.075, -0.81 + k * 0.17), tint=(1.0 + rng.uniform(-0.2, 0.05),) * 3)
    for x in (0.5, 2.1):
        m.box(WOOD, (x, 0.0, -1.0), (x + 0.12, 0.1, -0.05), tint=(0.7, 0.6, 0.5))
    m.hull(PAINT, [(x, y, z) for (y, d) in ((0.05, 0.0), (0.85, 0.28)) for x in (0.55 - d, 1.95 + d) for z in (0.6, 1.6)], tint=hexc("a8661c"))
    m.box("earth", (0.42, 0.8, 0.68), (2.08, 0.93, 1.52), bevel=0.05, seg=1)
    for k in range(4):
        m.box(WOOD, (0.7 + k * 0.32, 0.82, 0.75), (0.78 + k * 0.32, 1.2, 1.3), yaw=0.3 * k, tint=(0.8, 0.7, 0.6))
    pallet(m, -1.4, 1.2, 0.2, "block")
    save(m)


digger_tracks(); digger_house(); digger_boom(); digger_stick(); crane(); yards()
