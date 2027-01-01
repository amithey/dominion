"""Resource and farm buildings, modelled in Blender.   blender -b -P build_resources.py -- <out.glb> <variant>

Variants (each fills a hex): farm, oil, iron, gold, silicon, uranium, diamond, oilRefinery, chipFab, nuclearReactor, solarFarm.
The six deposit variants are what an Extractor becomes on each kind of deposit. Front is +z.
"""
import math
import os
import sys
import random

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, P, hexc
from bl_parts import truck, fan, fence_poly, slats, lattice, vent_stack, crate, drum, container
from bl_civic import lamp, flagpole, tree, gable_roof, bench
import bl_plant as pl
from bl_plant import gate_house, GREY, WHITE, YELLOW, RED, BLUE

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out = args[0] if args else "resource.glb"
VAR = args[1] if len(args) > 1 else "oil"
m = Model("res_" + VAR)
import zlib
from bl_dress import *
rng = random.Random(zlib.crc32(VAR.encode()) % 1000 + 11)      # (not hash(): that differs from run to run)
CONC, CLAD, METAL, DARK, GLASS, PAINT = "wall_concrete", "cladding", "metal", "steel_dark", "glass", "paint"
ORANGE = hexc("c8902a")
slab = [(math.cos(math.radians(30 + 60 * k)) * 12.3, math.sin(math.radians(30 + 60 * k)) * 12.3) for k in range(6)]
m.polygon(CONC, slab, -1.6, 1.7)


def noise(x, z):
    return (math.sin(x * 1.9) * math.cos(z * 2.4) + math.sin(x * 3.7 + z * 3.3) * 0.5) / 1.5


def heap(x, z, rx, rz, h, tint, role="earth"):
    def f(xx, zz):
        d = ((xx - x) / rx) ** 2 + ((zz - z) / rz) ** 2
        return -0.6 if d >= 1.0 else h * (1.0 - d) ** 0.8 + 0.12 * noise(xx * 2, zz * 2) * (1.0 - d)
    m.grid(role, x - rx, x + rx, z - rz, z + rz, f, max(6, int(rx * 5)), max(6, int(rz * 5)), base=0.1, tint=tint)


def fenced(h=1.7, gate=(-1.6, 1.6)):
    fence_poly(m, 11.0, gate=gate, hazard_every=5, h=h)
    for p in ((-9.0, 3.0), (9.0, 3.0), (-9.0, -8.0), (9.0, -8.2), (0.0, 8.6)):
        m.pipe(METAL, (p[0], 0.1, p[1]), (p[0], 5.0, p[1]), 0.05, 8)
        m.box(DARK, (p[0] - 0.4, 5.0, p[1] - 0.16), (p[0] + 0.4, 5.1, p[1] + 0.16), bevel=0.02, seg=1)
        m.box("glow_warm", (p[0] - 0.36, 4.97, p[1] - 0.13), (p[0] + 0.36, 5.0, p[1] + 0.13))


m.box("gravel", (-9.4, 0.1, -9.2), (9.4, 0.15, 8.2))

# ------------------------------------------------------------------ the variants
if VAR == "farm":
    m.box("turf", (-9.4, 0.1, -9.2), (9.4, 0.14, 8.2), tint=hexc("7aa050"))
    # Farm lane handled by district.gdshader
    # the barn: red, gambrel roof, white trim, a loft door and a cupola
    BX0, BX1, BZ0, BZ1 = -3.8, 3.8, -9.0, -3.4
    m.box("stone", (BX0 - 0.2, 0.1, BZ0 - 0.2), (BX1 + 0.2, 0.7, BZ1 + 0.2), bevel=0.03, seg=1)
    m.box("wood", (BX0, 0.7, BZ0), (BX1, 4.4, BZ1), bevel=0.02, seg=1, tint=(0.62, 0.34, 0.27))
    for k in range(int((BX1 - BX0) / 0.3)):                                                # weatherboards, each faded in its own way
        t = 0.82 + 0.3 * rng.random()
        for zz, s in ((BZ1, 1), (BZ0, -1)):
            m.box("wood", (BX0 + k * 0.3, 0.7, min(zz, zz + s * 0.035)), (BX0 + k * 0.3 + 0.28, 4.4, max(zz, zz + s * 0.035)), tint=(0.62 * t, 0.33 * t, 0.26 * t))
    for k in range(int((BZ1 - BZ0) / 0.3)):
        t = 0.82 + 0.3 * rng.random()
        for xx, s in ((BX1, 1), (BX0, -1)):
            m.box("wood", (min(xx, xx + s * 0.035), 0.7, BZ0 + k * 0.3), (max(xx, xx + s * 0.035), 4.4, BZ0 + k * 0.3 + 0.28), tint=(0.62 * t, 0.33 * t, 0.26 * t))
    for sx, xx in ((1, BX1), (-1, BX0)):
        for z in (BZ0 + 1.4, BZ0 + 4.0):
            m.box("paint", (xx - 0.07, 1.9, z - 0.45), (xx + 0.07, 2.9, z + 0.45), tint=hexc("e4dfd2"))
            m.box("dark", (xx - 0.085, 2.0, z - 0.35), (xx + 0.085, 2.8, z + 0.35))
            m.box(GLASS, (xx - 0.095, 2.03, z - 0.32), (xx + 0.095, 2.77, z + 0.32))
    m.box("paint", (-1.6, 0.7, BZ1), (1.6, 3.8, BZ1 + 0.1), tint=hexc("8f3a2a"))
    m.box("paint", (-1.7, 3.8, BZ1), (1.7, 3.95, BZ1 + 0.14), tint=hexc("efe9dc"))
    for dx in (-0.8, 0.8):
        m.box("paint", (dx - 0.7, 1.7, BZ1 + 0.1), (dx + 0.7, 1.85, BZ1 + 0.15), tint=hexc("efe9dc"))
    m.box("paint", (-0.05, 0.7, BZ1 + 0.1), (0.05, 3.8, BZ1 + 0.15), tint=hexc("efe9dc"))
    for sx in (BX0, BX1):
        for sz in (BZ0, BZ1):
            m.box("paint", (sx - 0.14, 0.7, sz - 0.14), (sx + 0.14, 4.5, sz + 0.14), tint=hexc("efe9dc"))
    m.hull("roof_slate", [(BX0 - 0.4, 4.4, BZ0 - 0.3), (BX1 + 0.4, 4.4, BZ0 - 0.3), (BX0 - 0.4, 4.4, BZ1 + 0.3), (BX1 + 0.4, 4.4, BZ1 + 0.3), (BX0 + 0.8, 6.0, BZ0 + 0.6), (BX1 - 0.8, 6.0, BZ0 + 0.6), (BX0 + 0.8, 6.0, BZ1 - 0.6), (BX1 - 0.8, 6.0, BZ1 - 0.6)])
    m.box("paint", (-0.6, 6.0, (BZ0 + BZ1) / 2 - 0.6), (0.6, 7.0, (BZ0 + BZ1) / 2 + 0.6), tint=hexc("efe9dc"))
    m.hull("roof_slate", [(-0.8, 7.0, (BZ0 + BZ1) / 2 - 0.8), (0.8, 7.0, (BZ0 + BZ1) / 2 - 0.8), (-0.8, 7.0, (BZ0 + BZ1) / 2 + 0.8), (0.8, 7.0, (BZ0 + BZ1) / 2 + 0.8), (0.0, 7.8, (BZ0 + BZ1) / 2)])
    m.box("paint", (-0.6, 4.5, BZ1 - 0.05), (0.6, 5.5, BZ1 + 0.08), tint=hexc("8f3a2a"))
    # the farmhouse
    FX, FZ = -7.0, -2.0
    m.box("stone", (FX - 2.05, 0.0, FZ - 1.65), (FX + 2.05, 0.5, FZ + 1.65), bevel=0.02, seg=1)
    m.box("plaster", (FX - 2.0, 0.4, FZ - 1.6), (FX + 2.0, 3.2, FZ + 1.6), bevel=0.03, seg=1, tint=hexc("e2d8c4"))
    for s in (-1, 1):                                                                       # gable ends up to the ridge
        m.hull("plaster", [(FX + s * 2.0 + d, y, FZ + b) for d in (-0.06, 0.0) for y, b in ((3.1, -1.55), (3.1, 1.55), (4.75, 0.0))], tint=hexc("e2d8c4"))
        with m.frame((FX + s * 2.0, 0, FZ), yaw=s * math.pi / 2):
            m.box("dark", (-0.35, 1.4, -0.02), (0.35, 2.5, 0.02))
            m.box(GLASS, (-0.31, 1.44, 0.0), (0.31, 2.46, 0.035))
            m.box(CONC, (-0.42, 1.3, 0.0), (0.42, 1.4, 0.12))
    gable_roof(m, FX - 2.0, FX + 2.0, FZ - 1.6, FZ + 1.6, 3.2, 1.9, overhang=0.35, role="roof_tile")
    m.box("brick", (FX + 1.0, 3.3, FZ - 0.3), (FX + 1.7, 5.0, FZ + 0.3), bevel=0.02, seg=1)
    m.marker("Smoke_Home_0", (FX + 1.35, 5.2, FZ))
    for k in range(3):
        m.box("dark", (FX - 1.4 + k * 1.2, 1.4, FZ + 1.58), (FX - 0.7 + k * 1.2, 2.5, FZ + 1.62))
        m.box(GLASS, (FX - 1.4 + k * 1.2, 1.4, FZ + 1.6), (FX - 0.7 + k * 1.2, 2.5, FZ + 1.64), tint=(1.6, 1.8, 2.0))
    m.box("wood", (FX - 0.9, 0.1, FZ + 1.6), (FX + 0.9, 0.3, FZ + 3.0), tint=hexc("c8b8a0"))                 # a porch
    for sx in (-0.85, 0.85):
        m.pipe("paint", (FX + sx, 0.3, FZ + 2.9), (FX + sx, 2.4, FZ + 2.9), 0.05, 6, tint=hexc("efe9dc"))
    m.box("wood", (FX - 1.0, 2.4, FZ + 1.5), (FX + 1.0, 2.5, FZ + 3.1), tint=hexc("6a5a3a"))
    # a silo, a windmill, hay bales, a tractor, a pond, fences, crop rows
    for i, (sx, sz) in enumerate(((4.6, -6.6), (6.6, -6.6))):
        m.cyl("cladding", (sx, 0.1, sz), 1.0, 7.0 - i * 1.0, 20, tint=hexc("c9ced0"))
        m.cyl("cladding", (sx, 7.1 - i * 1.0, sz), 1.1, 1.0, 20, r2=0.2, tint=hexc("b9c0c4"))
        for k in range(8):
            m.tube("cladding", (sx, 0.5 + k * 0.85, sz), 1.04, 0.98, 0.08, 20, tint=hexc("aab2b6"))
    WX, WZ = 7.2, -1.8
    m.box("paint", (WX - 0.4, 5.0, WZ - 0.4), (WX + 0.4, 5.6, WZ + 0.4), tint=hexc("b8bcbe"))
    pl.steel_tower(m, WX, WZ, 5.0, 1.7, 0.5, hexc("8f979b"), leg=0.05)
    with m.moving("wheel", (WX, 5.3, WZ + 0.55), (0, 0, 1), speed=-2.3):
        for k in range(16):
            a = math.tau * k / 16
            ca, sa = math.cos(a), math.sin(a)
            m.hull(METAL, [(WX + ca * r_ - sa * w, 5.3 + sa * r_ + ca * w, WZ + 0.55 + w * 0.5) for r_, ww in ((0.42, 0.07), (1.45, 0.19)) for w in (-ww, ww)] + [(WX + ca * 0.9, 5.3 + sa * 0.9, WZ + 0.57)])
        for r_ in (0.6, 1.3):
            ringp = [(WX + math.cos(math.tau * k / 16) * r_, 5.3 + math.sin(math.tau * k / 16) * r_, WZ + 0.56) for k in range(17)]
            for a_, b_ in zip(ringp, ringp[1:]):
                m.pipe(METAL, a_, b_, 0.018, 3)
    m.pipe(METAL, (WX, 5.3, WZ + 0.5), (WX, 5.3, WZ - 1.5), 0.045, 6)
    m.hull(METAL, [(WX + d, y, z) for d in (-0.015, 0.015) for y, z in ((5.2, WZ - 1.0), (5.4, WZ - 1.0), (4.95, WZ - 1.9), (5.65, WZ - 1.9))])
    m.tube("metal", (WX - 1.7, 0.05, WZ + 0.6), 0.75, 0.7, 0.7, 20)                                               # the stock tank it fills
    m.cyl("glass", (WX - 1.7, 0.05, WZ + 0.6), 0.7, 0.55, 20, tint=(0.8, 0.85, 0.8))
    pl.shed(m, 3.2, 7.4, 3.0, 5.6, 2.7, wall=hexc("8d9a93"), roof=hexc("8a5a44"), rise=0.9, door=5.3)            # the implement shed
    pl.pallets(m, 0.6, 4.2, rng, 2)
    hedge(m, (-9.2, 0.4), (-9.2, 4.6), 0.8, rng)
    for k in range(5):
        with m.frame((-7.4 + k * 1.3, 0.1, 3.0 + (k % 2) * 0.4), yaw=rng.uniform(-0.3, 0.3)):
            m.pipe("sandbag", (-0.6, 0.55, 0), (0.6, 0.55, 0), 0.55, 16, tint=(1.0, 0.92, 0.66))
            for q in (-0.3, 0.0, 0.3):
                m.pipe("wood", (q - 0.012, 0.55, 0), (q + 0.012, 0.55, 0), 0.558, 16, tint=(0.9, 0.85, 0.7))
            for sx in (-1, 1):
                for r_ in (0.42, 0.28, 0.14):
                    m.pipe("sandbag", (sx * 0.59, 0.55, 0), (sx * (0.605 + (0.42 - r_) * 0.05), 0.55, 0), r_, 12, tint=(0.82, 0.75, 0.52))
    # Toy tractor and micro-strip removed; district.gdshader renders full-hex ploughed soil & crops
    for k in range(18):                                                                                       # a post fence
        m.pipe("wood", (-9.2 + k * 1.1, 0.1, 8.0), (-9.2 + k * 1.1, 1.0, 8.0), 0.04, 5)
    m.box("wood", (-9.2, 0.5, 7.98), (10.0, 0.55, 8.02))
    m.box("wood", (-9.2, 0.85, 7.98), (10.0, 0.9, 8.02))
    for p in ((-9.0, -8.0), (9.0, 0.0), (-3.0, 3.0)):
        tree(m, p[0], p[1], 2.5, 1.2)
elif VAR == "oil":
    # the drilling rig: a substructure, a tall derrick with its crown and racking board, the drill floor and doghouse
    DX, DZ = -3.6, -3.6
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box(DARK, (DX + sx * 1.9 - 0.13, 0.1, DZ + sz * 1.7 - 0.13), (DX + sx * 1.9 + 0.13, 2.1, DZ + sz * 1.7 + 0.13))
        m.pipe(DARK, (DX + sx * 1.9, 0.2, DZ - 1.7), (DX + sx * 1.9, 2.0, DZ + 1.7), 0.05, 4)
        m.pipe(DARK, (DX + sx * 1.9, 2.0, DZ - 1.7), (DX + sx * 1.9, 0.2, DZ + 1.7), 0.05, 4)
    m.box(METAL, (DX - 2.4, 2.1, DZ - 2.2), (DX + 2.4, 2.25, DZ + 2.2))
    pl.rail(m, [(DX - 2.4, DZ + 2.2), (DX - 2.4, DZ - 2.2), (DX + 2.4, DZ - 2.2), (DX + 2.4, DZ + 2.2)], 2.25, 0.9, 0.02, 1.1)
    pl.steel_tower(m, DX, DZ, 12.2, 2.9, 0.95, ORANGE, y0=2.2, bays=8, leg=0.085)
    m.box(DARK, (DX - 0.75, 14.4, DZ - 0.75), (DX + 0.75, 14.55, DZ + 0.75))
    pl.rail(m, [(DX - 0.75, DZ - 0.75), (DX + 0.75, DZ - 0.75), (DX + 0.75, DZ + 0.75), (DX - 0.75, DZ + 0.75), (DX - 0.75, DZ - 0.75)], 14.55, 0.6, 0.02, 1.5)
    m.box(METAL, (DX - 1.25, 9.0, DZ + 0.4), (DX + 1.25, 9.08, DZ + 1.5))                                           # the racking board
    pl.rail(m, [(DX - 1.25, DZ + 0.6), (DX - 1.25, DZ + 1.5), (DX + 1.25, DZ + 1.5), (DX + 1.25, DZ + 0.6)], 9.08, 0.7, 0.018, 1.5)
    for k in range(9):
        m.pipe(DARK, (DX - 0.8 + k * 0.12, 2.3, DZ + 0.95), (DX - 0.55 + k * 0.12, 9.8, DZ + 0.75), 0.03, 4)       # pipe stood back in the derrick
    m.box(PAINT, (DX - 0.25, 7.0, DZ - 0.22), (DX + 0.25, 8.2, DZ + 0.22), bevel=0.05, seg=1, tint=YELLOW)          # the travelling block
    m.pipe(DARK, (DX, 8.2, DZ), (DX, 14.4, DZ), 0.03, 4)
    m.pipe(METAL, (DX, 0.2, DZ), (DX, 7.0, DZ), 0.07, 6)
    m.box(CLAD, (DX - 2.3, 2.25, DZ - 2.0), (DX - 1.1, 4.2, DZ - 0.2), bevel=0.02, seg=1, tint=hexc("c4c0ae"))       # the doghouse
    m.box(GLASS, (DX - 1.12, 3.0, DZ - 1.7), (DX - 1.07, 3.8, DZ - 0.5))
    m.cyl("glow_red", (DX, 15.1, DZ), 0.08, 0.2, 8)
    m.marker("Smoke_Industry_0", (DX, 14.9, DZ))
    for k in range(9):                                                                                              # the stair up to the floor
        m.box(METAL, (DX + 2.4 + k * 0.27, 1.95 - k * 0.22, DZ + 0.9), (DX + 2.7 + k * 0.27, 2.0 - k * 0.22, DZ + 1.7))
    m.pipe(PAINT, (DX + 2.4, 3.1, DZ + 1.7), (DX + 4.8, 1.1, DZ + 1.7), 0.025, 4, tint=YELLOW)
    for k in range(3):                                                                                              # mud tanks and their pump
        x = -8.4 + k * 0.0
        m.box(PAINT, (-8.6, 0.25, -7.6 + k * 2.3), (-6.9, 1.55, -5.6 + k * 2.3), bevel=0.03, seg=1, tint=BLUE)
        for q in range(4):
            m.box(PAINT, (-6.92, 0.3, -7.45 + k * 2.3 + q * 0.5), (-6.82, 1.5, -7.36 + k * 2.3 + q * 0.5), tint=tuple(t * 0.8 for t in BLUE))
        m.box("dark", (-8.45, 1.54, -7.45 + k * 2.3), (-7.05, 1.565, -5.75 + k * 2.3))
    m.pipe(METAL, (-6.8, 1.0, -5.0), (DX - 1.6, 1.0, -5.0), 0.1, 8)
    for k in range(12):                                                                                             # the pipe deck
        m.pipe(DARK if k % 4 else METAL, (-6.8, 0.62 + (k % 2) * 0.02, 0.3 + k * 0.17), (-1.8, 0.62 + (k % 2) * 0.02, 0.3 + k * 0.17), 0.075, 6)
    for x in (-6.2, -2.4):
        m.box(DARK, (x - 0.1, 0.1, 0.15), (x + 0.1, 0.54, 2.4))
    # the producing side: two pumping units, a separator and the tank battery behind its bund
    pl.pumpjack(m, 4.6, 4.9, yaw=math.pi * 0.06, s=1.0)
    pl.pumpjack(m, -3.4, 5.9, yaw=-math.pi * 0.05, s=0.88, tint=hexc("4f6b7d"), tip=-0.13)
    for i in range(3):
        pl.storage_tank(m, 6.4 - (i % 2) * 2.9, -6.9 + i * 2.6, 1.25, 3.3 if i < 2 else 2.7, tint=hexc("a9aea6") if i != 1 else hexc("7d8a80"), stair=2.4)
    pl.bund(m, 1.7, 8.2, -8.6, 0.2)
    pl.bullet(m, 1.1, 2.2, 2.6, 0.5, yaw=0.0, tint=hexc("b9bdb6"))
    m.pipe(METAL, (2.0, 0.3, 2.2), (2.0, 0.3, -2.0), 0.08, 8)
    m.pipe(METAL, (2.0, 0.3, 4.4), (2.0, 0.3, 2.2), 0.08, 8)
    pl.gate_house(m, -0.4, 7.9)
    pl.pallets(m, 5.2, 7.7, rng, 3)
elif VAR in ("iron", "gold", "uranium", "diamond", "silicon"):
    # a mine on its deposit: the shaft and its headframe, a covered belt to the mill, and what each ore needs after that
    ORE = {"iron": hexc("7a3d2a"), "gold": hexc("a8895a"), "uranium": hexc("6b6a4c"), "diamond": hexc("5d6468"), "silicon": hexc("f2ead8")}[VAR]
    STEEL = {"iron": hexc("7b4a3c"), "gold": hexc("8f979b"), "uranium": hexc("7d8a80"), "diamond": hexc("5f7488"), "silicon": hexc("9a9f9d")}[VAR]
    if VAR != "silicon":
        pl.headframe(m, -5.6, -5.4, 11.4 if VAR == "iron" else 10.2, STEEL, back=4.6)
    if VAR == "iron":
        pl.shed(m, 2.6, 7.2, -1.4, 2.0, 5.6, hexc("d6dcd6"), rise=0.9, door=4.9)                                     # the crusher house
        pl.gallery(m, (-4.0, 1.6, -4.2), (2.8, 5.0, -0.4), tint=hexc("d6dcd6"))
        pl.gallery(m, (4.6, 4.6, 2.0), (-1.4, 4.9, 4.6), w=0.7, h=0.7, tint=hexc("d6dcd6"), legs=2)
        pl.stockpile(m, -2.4, 5.0, 3.5, 3.0, ORE, squash=0.86, seed=1.0)
        pl.stockpile(m, -7.4, 2.0, 2.0, 1.5, tuple(t * 0.75 for t in ORE), seed=3.0)
        for sz in (-0.45, 0.45):                                                                                    # wagons waiting under the loader
            m.pipe(DARK, (2.4, 0.16, 5.6 + sz), (9.0, 0.16, 5.6 + sz), 0.05, 4)
        for k in range(13):
            m.box("wood", (2.5 + k * 0.5, 0.05, 4.9), (2.72 + k * 0.5, 0.13, 6.3), tint=(0.5, 0.42, 0.36))
        for i in range(3):
            x = 3.5 + i * 2.05
            m.hull(PAINT, [(x + a * w, y, 5.6 + c * w * 0.72) for y, w in ((0.6, 0.72), (1.6, 0.92)) for a in (-1, 1) for c in (-1, 1)], tint=hexc("6d4236"))
            for k in (-0.5, 0.0, 0.5):
                m.box(DARK, (x + k - 0.04, 0.65, 4.9), (x + k + 0.04, 1.6, 6.3))
            pl_y = lambda px, pz, x=x: 1.5 + 0.35 * max(0.0, 1.0 - math.hypot((px - x) / 0.85, (pz - 5.6) / 0.62)) + 0.04 * noise(px * 4, pz * 4)
            m.grid("earth", x - 0.84, x + 0.84, 5.0, 6.2, pl_y, 8, 6, tint=ORE)
            for a in (-0.5, 0.5):
                for sz in (-0.45, 0.45):
                    m.pipe("dark", (x + a, 0.4, 5.6 + sz - 0.06), (x + a, 0.4, 5.6 + sz + 0.06), 0.24, 10)
    elif VAR == "gold":
        pl.shed(m, 2.2, 7.8, -1.6, 1.0, 5.2, hexc("e8dfc6"), rise=0.8, door=3.6)                                       # the mill steps down the slope
        pl.shed(m, 2.2, 7.8, 1.0, 3.2, 3.6, hexc("e8dfc6"), rise=0.6, door=6.2)
        pl.gallery(m, (-4.0, 1.6, -4.2), (2.4, 4.4, -0.6), tint=hexc("d6dcd6"))
        for k in range(4):                                                                                          # leach tanks in a row, a walkway over them
            pl.storage_tank(m, -7.2 + k * 2.1, 3.4, 0.92, 1.9 + (k % 2) * 0.25, tint=hexc("8b9a94"), stair=1.2)
        m.box(METAL, (-8.0, 2.75, 3.15), (0.2, 2.82, 3.65))
        pl.rail(m, [(-8.0, 3.65), (0.2, 3.65)], 2.82, 0.8, 0.018, 1.1)
        pl.thickener(m, 5.2, 6.2, 1.7, 1.3, (0.9, 0.85, 0.7))
        pl.stockpile(m, -1.0, 6.9, 1.7, 1.1, ORE, seed=2.0)
    elif VAR == "uranium":
        pl.shed(m, 2.4, 7.6, -1.6, 1.8, 4.6, hexc("e4e8e2"), rise=0.7, door=5.0)
        pl.gallery(m, (-4.0, 1.6, -4.2), (2.6, 4.0, -0.4), tint=hexc("d6dcd6"))
        pl.thickener(m, -6.4, 2.2, 1.9, 1.4, (0.8, 0.95, 0.6))
        pl.thickener(m, -2.4, 3.4, 1.5, 1.2, (0.8, 0.95, 0.6))
        m.pipe(METAL, (-4.6, 0.7, 2.6), (-3.9, 0.7, 3.0), 0.1, 8)
        pl.bund(m, 2.4, 7.8, 3.6, 7.0, 0.5)                                                                           # yellowcake drums under a roof, behind a bund
        for i in range(24):
            x, z = 3.0 + (i % 6) * 0.82, 4.2 + (i // 6) * 0.72
            for lay in range(2 if (i * 7) % 5 else 1):
                m.cyl(PAINT, (x, 0.12 + lay * 0.86, z), 0.29, 0.82, 12, tint=hexc("c2a22e"))
                m.tube(DARK, (x, 0.5 + lay * 0.86, z), 0.305, 0.27, 0.05, 12)
        for x in (2.6, 7.6):
            for z in (3.8, 6.8):
                m.pipe(METAL, (x, 0.1, z), (x, 3.0 if z > 5 else 3.4, z), 0.07, 6)
        m.hull(CLAD, [(x, y + t, z) for x in (2.3, 7.9) for y, z in ((3.4, 3.5), (3.0, 7.1)) for t in (0.0, 0.08)], tint=hexc("b8c4c0"))
        from bl_parts import trefoil
        trefoil(m, (7.0, 3.4, 1.86), 0.45)
        pl.stockpile(m, -5.8, 6.4, 1.7, 1.0, ORE, seed=2.0)
    elif VAR == "diamond":
        def pit(px, pz):                                                                                            # an open working behind its spoil bank
            d = math.hypot(px - 4.0, (pz - 2.8) * 1.08)
            if d > 4.6:
                return -0.6
            bank = 1.25 * math.exp(-((d - 3.7) / 0.55) ** 2) * (1.0 + 0.16 * noise(px, pz))
            return max(0.02, bank) + 0.04 * noise(px * 2, pz * 2) if d > 3.1 else 0.10 + 0.42 * math.floor(d / 1.05) / 2.0 + 0.03 * noise(px * 3, pz * 3)
        m.grid("earth", -0.6, 8.6, -1.8, 7.4, pit, 46, 46, base=0.05, tint=ORE)
        m.cyl("glass", (4.0, 0.1, 2.8), 0.85, 0.1, 20, tint=(0.6, 0.9, 0.95))
        pl.gallery(m, (-4.0, 1.6, -4.2), (-5.6, 4.2, 2.0), tint=hexc("d6dcd6"), legs=2)
        pl.shed(m, -8.4, -3.4, 1.8, 5.0, 4.8, hexc("e6eaea"), rise=0.8, door=-6.0)                                      # the sorting house
        m.box("glow_cyan", (-4.6, 2.2, 5.01), (-3.6, 2.8, 5.05))
        m.box(CONC, (1.6, 0.1, -8.4), (5.4, 2.7, -6.0), bevel=0.03, seg=1)                                               # the strong room
        pl.parapet(m, 1.6, 5.4, -8.4, -6.0, 2.7, 0.3)
        m.box(DARK, (3.0, 0.1, -6.02), (4.0, 2.0, -5.9), bevel=0.02, seg=1)
        pl.air_unit(m, 2.6, 2.7, -7.2, 1.1, 0.9, 0.8)
        pl.stockpile(m, -2.0, 6.6, 1.5, 1.1, tuple(t * 1.2 for t in ORE), seed=4.0)
    else:   # silicon: a sand quarry with its washing and drying plant
        pl.stockpile(m, -5.4, -3.8, 3.4, 3.1, ORE, "plaster", squash=0.95, seed=1.0)
        pl.stockpile(m, -6.4, 2.6, 2.4, 1.9, tuple(min(1.0, t * 1.12) for t in ORE), "plaster", seed=5.0)
        pl.shed(m, 1.6, 6.8, -2.6, 0.8, 5.0, hexc("eef0ee"), rise=0.9, door=4.2)
        pl.gallery(m, (6.2, 1.0, -7.6), (3.4, 5.2, -2.2), legs=2)
        pl.gallery(m, (2.0, 4.4, -1.4), (-4.8, 4.8, -3.8), w=0.7, h=0.7, legs=2)
        m.hull(PAINT, [(6.4 + a * w, y, -7.7 + c * w) for y, w in ((1.0, 0.45), (2.4, 1.15)) for a in (-1, 1) for c in (-1, 1)], tint=YELLOW)     # the feed hopper
        for a in (-0.8, 0.8):
            for c in (-0.8, 0.8):
                m.pipe(DARK, (6.4 + a, 0.1, -7.7 + c), (6.4 + a, 1.9, -7.7 + c), 0.06, 5)
        for k in range(3):                                                                                          # drying silos on legs
            x = 1.6 + k * 2.1
            for a in range(4):
                q = math.tau * a / 4 + 0.78
                m.pipe(DARK, (x + math.cos(q) * 0.7, 0.1, 3.4 + math.sin(q) * 0.7), (x + math.cos(q) * 0.7, 1.8, 3.4 + math.sin(q) * 0.7), 0.07, 5)
            m.cyl(CLAD, (x, 0.9, 3.4), 0.15, 0.95, 18, r2=0.86, tint=hexc("e8eceb"))
            m.cyl(CLAD, (x, 1.85, 3.4), 0.86, 3.4, 22, tint=hexc("e8eceb"))
            m.cyl(CLAD, (x, 5.25, 3.4), 0.9, 0.4, 22, r2=0.2, tint=hexc("d0d6d6"))
            for q in range(1, 5):
                m.tube(METAL, (x, 1.85 + q * 0.7, 3.4), 0.89, 0.83, 0.05, 22)
        m.box(METAL, (1.0, 5.6, 3.1), (6.4, 5.68, 3.7))
        pl.rail(m, [(1.0, 3.7), (6.4, 3.7)], 5.68, 0.8, 0.018, 1.2)
        pl.ladder(m, 6.9, 3.4, 0.2, 5.6, yaw=math.pi / 2)
        pl.thickener(m, -2.0, 5.6, 1.7, 1.2, (0.9, 0.95, 0.9))
    pl.gate_house(m, -2.3 if VAR != "gold" else 1.0, 8.0)
    pl.pallets(m, 5.6, 8.0, rng, 2)
elif VAR == "oilRefinery":
    # three process units along a pipe rack, a furnace with its stack, spheres and a tank farm, a control room and the flare
    pl.pipe_rack(m, (-8.4, -1.4), (8.2, -1.4), levels=(2.7, 3.7), w=1.8, bay=2.4)
    pl.pipe_rack(m, (1.6, -0.4), (1.6, 6.0), levels=(2.7,), w=1.3, bay=2.1)
    for (cx, cz, cr, ch, dk, tn, tt) in ((-6.6, -5.6, 0.95, 11.6, 4, 0.3, WHITE), (-4.0, -6.2, 0.62, 14.2, 4, 1.4, hexc("c4c8c2")), (-1.8, -5.4, 0.78, 9.4, 3, 0.6, WHITE), (0.2, -6.4, 0.5, 7.4, 2, 2.0, hexc("aeb4ae"))):
        ox, oz = pl.column(m, cx, cz, cr, ch, tt, dk, tn)
        m.pipe(METAL, (ox, 1.1, oz), (cx + 0.2, 1.1, -2.2), 0.11, 8)
        m.pipe(METAL, (cx + 0.2, 1.1, -2.2), (cx + 0.2, 2.8, -2.0), 0.11, 8)
    m.box(DARK, (-5.6, 5.4, -5.95), (-4.4, 5.5, -5.45))                                                                 # a bridge between the towers
    m.box(CONC, (2.2, 0.05, -7.6), (5.0, 0.6, -4.2), bevel=0.02, seg=1)                                                    # the furnace
    m.box(PAINT, (2.4, 0.9, -7.4), (4.8, 4.0, -4.4), bevel=0.03, seg=1, tint=hexc("8e8a80"))
    for k in range(5):
        m.box(DARK, (2.36 + k * 0.6, 0.9, -7.45), (2.46 + k * 0.6, 4.05, -4.35))
    m.hull(PAINT, [(3.6 + a * w, y, -5.9 + c * d) for y, w, d in ((4.0, 1.2, 1.5), (5.2, 0.5, 0.5)) for a in (-1, 1) for c in (-1, 1)], tint=hexc("7b776e"))
    m.cyl(PAINT, (3.6, 5.2, -5.9), 0.46, 7.4, 18, r2=0.36, tint=hexc("9a958a"))
    for y in (7.0, 9.6):
        m.tube(DARK, (3.6, y, -5.9), 0.52, 0.36, 0.1, 18)
    m.marker("Smoke_Industry_1", (3.6, 12.8, -5.9))
    for i in range(2):                                                                                                    # spheres on their legs
        cx, cz, R = 7.0, -7.0 + i * 3.7, 1.42
        for k in range(8):
            a = math.tau * k / 8
            m.pipe(PAINT, (cx + math.cos(a) * R * 0.94, 0.1, cz + math.sin(a) * R * 0.94), (cx + math.cos(a) * R * 0.94, 2.3, cz + math.sin(a) * R * 0.94), 0.075, 6, tint=WHITE)
        m.dome(PAINT, (cx, 2.3, cz), R, R, 28, 9, tint=WHITE)
        with m.frame((cx, 2.3, cz), pitch=math.pi):
            m.dome(PAINT, (0, 0, 0), R, R, 28, 9, tint=WHITE)
        m.tube(METAL, (cx, 2.24, cz), R + 0.03, R - 0.05, 0.1, 28)
        m.box(METAL, (cx - 0.5, 2.3 + R, cz - 0.4), (cx + 0.5, 2.36 + R, cz + 0.4))
        pl.rail(m, [(cx - 0.5, cz + 0.4), (cx + 0.5, cz + 0.4), (cx + 0.5, cz - 0.4), (cx - 0.5, cz - 0.4), (cx - 0.5, cz + 0.4)], 2.36 + R, 0.6, 0.018, 1.2)
    for i, (tx, tz, tr, th) in enumerate(((-6.4, 2.6, 1.75, 2.9), (-2.4, 2.4, 1.55, 2.5), (-4.6, 6.0, 1.45, 2.3))):
        pl.storage_tank(m, tx, tz, tr, th, tint=(WHITE, hexc("b8b4a4"), WHITE)[i], band=(None, None, RED)[i], stair=3.4 + i)
    pl.bund(m, -8.6, -0.5, 0.3, 7.8, 0.6)
    for k in range(3):
        pl.bullet(m, 4.9 + k * 1.55, 2.4, 3.0, 0.5, yaw=math.pi / 2, tint=WHITE)
    m.box("brick", (3.2, 0.1, 5.4), (7.4, 2.9, 7.6), bevel=0.02, seg=1)                                                      # the control room
    m.box(CONC, (3.0, 2.9, 5.2), (7.6, 3.05, 7.8), bevel=0.02, seg=1)
    pl.parapet(m, 3.0, 7.6, 5.2, 7.8, 3.05, 0.3)
    for k in range(4):
        m.box("dark", (3.5 + k * 1.0, 1.2, 7.58), (4.2 + k * 1.0, 2.2, 7.62))
        m.box(GLASS, (3.54 + k * 1.0, 1.24, 7.6), (4.16 + k * 1.0, 2.16, 7.64))
    pl.air_unit(m, 4.4, 3.05, 6.4, 1.2, 0.9, 0.8)
    pl.vent(m, 6.4, 3.05, 6.2)
    m.pipe(PAINT, (-8.7, 0.1, -8.0), (-8.7, 14.0, -8.0), 0.17, 10, tint=GREY)                                                # the flare, guyed
    m.pipe(METAL, (-8.35, 0.1, -8.0), (-8.35, 13.2, -8.0), 0.05, 5)
    for a in (0.3, 2.4, 4.5):
        m.wire(DARK, [(-8.7, 10.5, -8.0), (-8.7 + math.cos(a) * 1.4, 0.1, -8.0 + math.sin(a) * 1.4)], 0.014, 4)
    m.cyl(DARK, (-8.7, 14.0, -8.0), 0.26, 0.4, 10)
    m.cyl("glow_warm", (-8.7, 14.4, -8.0), 0.30, 1.0, 10, r2=0.05, tint=(1.0, 0.72, 0.35))
    m.marker("Smoke_Industry_0", (-8.7, 15.5, -8.0))
    pl.gate_house(m, 0.9, 8.3)
elif VAR == "chipFab":
    # a clean factory: a white windowless hall under its plant deck, a glazed front, a gas farm and the bridge from the utility block
    W0, W1, D0, D1, H = -5.6, 5.6, -8.2, -0.4, 5.6
    PANEL = hexc("ffffff")
    m.box(CONC, (W0 - 0.15, 0.05, D0 - 0.15), (W1 + 0.15, 0.6, D1 + 0.15), bevel=0.02, seg=1)
    m.box(CLAD, (W0, 0.6, D0), (W1, H, D1), bevel=0.02, seg=1, tint=PANEL)
    for zf, f in ((D1, 1), (D0, -1)):
        m.box(PAINT, (W0, H - 0.95, min(zf, zf + f * 0.03)), (W1, H - 0.6, max(zf, zf + f * 0.03)), tint=BLUE)
    m.box(GLASS, (W0 + 0.5, 0.9, D1), (W1 - 0.5, 3.7, D1 + 0.10))
    for k in range(12):
        x = W0 + 0.5 + k * (W1 - W0 - 1.0) / 11
        m.box(METAL, (x - 0.035, 0.6, D1 + 0.04), (x + 0.035, 3.8, D1 + 0.2))
    for y in (0.9, 2.3, 3.7):
        m.box(METAL, (W0 + 0.5, y - 0.03, D1 + 0.04), (W1 - 0.5, y + 0.03, D1 + 0.17))
    m.box("glow_cyan", (W0 + 0.8, 1.3, D1 + 0.10), (W0 + 3.4, 2.1, D1 + 0.115), tint=(0.55, 0.65, 0.7))
    pl.parapet(m, W0, W1, D0, D1, H, 0.6, CLAD, 0.18, PANEL)
    for i in range(4):                                                                                                        # the plant deck
        pl.air_unit(m, W0 + 1.5 + i * 2.05, H, -6.7, 1.7, 1.5, 1.35, 1)
        m.box(METAL, (W0 + 1.3 + i * 2.05, H + 0.35, -5.95), (W0 + 1.75 + i * 2.05, H + 0.75, -4.3))
    m.box(METAL, (W0 + 0.8, H + 0.25, -4.5), (W1 - 2.0, H + 0.85, -3.9))
    for i in range(3):                                                                                                        # scrubbers and their stacks
        x = 2.0 + i * 1.25
        m.cyl(PAINT, (x, H, -2.4), 0.46, 1.7, 16, tint=WHITE)
        m.cyl(PAINT, (x, H + 1.7, -2.4), 0.46, 0.4, 16, r2=0.2, tint=WHITE)
        m.cyl(METAL, (x, H + 2.1, -2.4), 0.2, 2.0, 12)
        m.box(METAL, (x - 0.16, H + 0.3, -3.95), (x + 0.16, H + 0.62, -2.7))
    m.marker("Smoke_Industry_0", (3.2, H + 4.3, -2.4))
    for k in range(4):
        pl.vent(m, -4.8 + k * 1.3, H, -2.0, 0.5 + 0.2 * (k % 2))
    pl.ladder(m, 5.0, D1 + 0.02, 0.6, H, yaw=0.0)
    m.box(PAINT, (-1.7, 4.0, D1 + 0.02), (1.7, 4.55, D1 + 0.09), tint=hexc("e2e4e2"))
    m.box("glow_warm", (-1.5, 4.12, D1 + 0.09), (1.5, 4.43, D1 + 0.11), tint=(0.8, 0.85, 0.9))
    m.box(CONC, (-1.6, 3.0, D1), (1.6, 3.16, D1 + 1.9), bevel=0.02, seg=1)                                                      # the entrance canopy
    for sx in (-1.45, 1.45):
        m.pipe(METAL, (sx, 0.1, D1 + 1.75), (sx, 3.0, D1 + 1.75), 0.06, 8)
    pl.shed(m, -8.8, -5.2, 2.4, 6.2, 3.4, hexc("f2f4f2"), rise=0.6, door=-7.0)                                                    # utilities, and the pipe bridge to the hall
    pl.pipe_rack(m, (-5.0, 2.8), (-5.0, -0.1), levels=(3.0,), w=1.0, bay=2.8, tints=[WHITE, BLUE, GREY, RED])
    for k in range(4):                                                                                                        # the gas farm
        pl_x = 2.6 + k * 1.45
        m.cyl(CONC, (pl_x, 0.05, 3.6), 0.62, 0.2, 16)
        m.cyl(PAINT, (pl_x, 0.55, 3.6), 0.5, 3.0 - (k % 2) * 0.6, 18, tint=WHITE)
        m.dome(PAINT, (pl_x, 3.55 - (k % 2) * 0.6, 3.6), 0.5, 0.26, 18, 3, tint=WHITE)
        for a in range(3):
            q = math.tau * a / 3
            m.pipe(METAL, (pl_x + math.cos(q) * 0.42, 0.2, 3.6 + math.sin(q) * 0.42), (pl_x + math.cos(q) * 0.42, 0.7, 3.6 + math.sin(q) * 0.42), 0.05, 5)
        m.pipe(METAL, (pl_x, 0.4, 3.6), (pl_x, 0.4, 5.0), 0.05, 6)
    m.pipe(METAL, (2.4, 0.4, 5.0), (7.2, 0.4, 5.0), 0.07, 6)
    pl.bund(m, 1.7, 7.8, 2.6, 5.4, 0.45)
    for k in range(5):
        m.box(METAL, (2.2 + k * 1.1, 0.1, 5.9), (2.24 + k * 1.1, 1.7, 7.3))                                                      # vaporiser fins
        m.box(METAL, (2.5 + k * 1.1, 0.1, 5.9), (2.54 + k * 1.1, 1.7, 7.3))
        m.box(METAL, (2.8 + k * 1.1, 0.1, 5.9), (2.84 + k * 1.1, 1.7, 7.3))
    for p in ((-3.6, 5.0), (-0.6, 5.6), (-5.4, 7.6)):
        tree(m, p[0], p[1], 2.2, 0.95)
    pl.gate_house(m, -2.3, 8.1)
elif VAR == "nuclearReactor":
    m.box(CONC, (-8.0, 0.1, -8.4), (8.0, 0.6, 1.4), bevel=0.03, seg=1)
    m.lathe(CONC, (-3.2, 0.6, -3.0), [(0.0, 0.0), (2.6, 0.0), (2.6, 5.6), (2.45, 5.9), (1.8, 7.0), (0.9, 7.7), (0.0, 7.95)], 32, tint=(1.15, 1.13, 1.1))    # the containment dome
    m.tube(CONC, (-3.2, 3.8, -3.0), 2.66, 2.56, 0.2, 32, tint=(0.9, 0.9, 0.92))
    m.box(DARK, (-3.9, 0.6, -0.45), (-2.5, 2.2, -0.35), bevel=0.02, seg=1)                                       # the airlock
    m.lathe(CONC, (4.2, 0.6, -5.2), [(0.0, 0.0), (2.9, 0.0), (2.5, 2.6), (1.9, 5.2), (1.7, 7.0), (1.8, 9.0), (2.1, 11.0), (1.95, 11.1), (0.0, 11.1)], 32, tint=(1.18, 1.16, 1.12))   # a cooling tower
    m.tube("dark", (4.2, 11.7, -5.2), 2.1, 1.9, 0.1, 32)
    m.cyl("glass", (4.2, 0.62, -5.2), 2.8, 0.1, 28, tint=(0.8, 0.9, 1.0))
    m.marker("Smoke_Industry_0", (4.2, 11.9, -5.2))
    m.box(CLAD, (0.2, 0.6, -3.6), (3.0, 4.6, 0.4), bevel=0.04, seg=1, tint=hexc("b8c0c4"))                         # the turbine hall
    m.hull(CLAD, [(0.0, 4.6, -3.8), (3.2, 4.6, -3.8), (0.0, 4.6, 0.6), (3.2, 4.6, 0.6), (0.0, 5.6, -1.6), (3.2, 5.6, -1.6)], tint=(0.7, 0.72, 0.75))
    for k in range(4):
        m.box(GLASS, (0.4 + k * 0.6, 2.4, 0.38), (0.9 + k * 0.6, 3.6, 0.44), tint=(1.4, 1.7, 1.9))
    vent_stack(m, -7.0, -7.0, 10.0, 0.6)
    m.marker("Smoke_Industry_1", (-7.0, 10.4, -7.0))
    for k in range(3):                                                                                           # transformers and the switchyard
        m.box(METAL, (-7.2 + k * 2.0, 0.1, 3.2), (-6.0 + k * 2.0, 1.6, 4.4), bevel=0.05, seg=2, tint=(0.85, 0.95, 0.9))
        for q in range(3):
            m.pipe("paint", (-6.9 + k * 2.0 + q * 0.4, 1.6, 3.8), (-6.9 + k * 2.0 + q * 0.4, 2.5, 3.8), 0.08, 8, tint=hexc("d9c9a8"))
    lattice(m, 2.0, 4.0, 6.0, 0.8, 0.1, 0.04)
    lattice(m, 6.6, 4.0, 6.0, 0.8, 0.1, 0.04)
    m.pipe(DARK, (2.0, 6.0, 4.0), (6.6, 6.0, 4.0), 0.05, 5)
    # the auxiliary building wrapped round the containment, its roof plant, the steam lines, a ladder and rails on the dome
    m.box(CONC, (-7.0, 0.6, -7.2), (-4.6, 4.2, -0.6), bevel=0.03, seg=1, tint=(0.95, 0.95, 0.97))
    pl.parapet(m, -7.0, -4.6, -7.2, -0.6, 4.2, 0.4)
    pl.roof_gear(m, -6.7, -4.9, -6.9, -0.9, 4.2, rng, units=2, vents=2)
    for k in range(4):
        m.box("dark", (-7.04, 1.7, -6.5 + k * 1.5), (-6.98, 2.7, -5.7 + k * 1.5))
    for k in range(2):
        m.pipe(METAL, (-1.0, 3.0 + k * 0.6, -2.6 + k * 0.5), (0.3, 3.0 + k * 0.6, -2.6 + k * 0.5), 0.17, 10)
    pl.rail(m, [(-3.2 + math.cos(math.tau * k / 18) * 2.5, -3.0 + math.sin(math.tau * k / 18) * 2.5) for k in range(19)], 6.25, 0.7, 0.02, 3.0, tint=GREY)
    pl.ladder(m, -3.2 + 2.6 * math.sin(0.55), -3.0 + 2.6 * math.cos(0.55), 0.6, 6.2, yaw=0.55)
    for k in range(16):                                                                                                  # the slanted legs the cooling tower stands on
        a, b = math.tau * k / 16, math.tau * (k + 0.5) / 16
        m.pipe(CONC, (4.2 + math.cos(a) * 3.15, 0.55, -5.2 + math.sin(a) * 3.15), (4.2 + math.cos(b) * 2.85, 1.5, -5.2 + math.sin(b) * 2.85), 0.09, 5)
        m.pipe(CONC, (4.2 + math.cos(a) * 3.15, 0.55, -5.2 + math.sin(a) * 3.15), (4.2 + math.cos(b - math.tau / 16) * 2.85, 1.5, -5.2 + math.sin(b - math.tau / 16) * 2.85), 0.09, 5)
    for y in (4.6, 8.2, 11.0):
        r_ = {4.6: 2.02, 8.2: 1.77, 11.0: 2.1}[y]
        m.tube(CONC, (4.2, 0.6 + y, -5.2), r_ + 0.07, r_ - 0.1, 0.14, 32)
    m.box(CLAD, (5.0, 0.1, 5.4), (8.4, 3.0, 7.4), bevel=0.04, seg=1, tint=hexc("e0e2dc"))
    m.box("glow_cyan", (5.4, 1.6, 7.38), (8.0, 2.6, 7.42), tint=(0.5, 0.7, 0.9))
    pl.gate_house(m, -2.3, 7.8)
    fenced(2.0)
else:   # solarFarm
    m.box("turf", (-9.4, 0.1, -9.2), (9.4, 0.14, 8.2), tint=hexc("7aa050"))
    CELL = [(0.9, 0.95, 1.0), (1.0, 1.0, 1.0), (0.8, 0.88, 1.0), (1.04, 1.02, 1.04)]
    for r_ in range(6):                                                                                             # tables of panels, tipped to the front, two high
        z = -8.0 + r_ * 2.35
        half = 9.0 - abs(r_ - 2.4) * 0.55 if r_ < 5 else 4.6
        n = int(half / 1.06)
        for sgn in (-1, 1):
            for c in range(n - 1):
                x0 = sgn * (0.55 + c * 1.06)
                x1 = x0 + sgn * 1.0
                lo_x, hi_x = min(x0, x1), max(x0, x1)
                for v in range(2):
                    za, ya, zb, yb = z + 0.85 - v * 0.86, 0.62 + v * 0.50, z + 0.85 - (v + 0.96) * 0.86, 0.62 + (v + 0.96) * 0.50
                    m.hull(METAL, [(x, y - t, zz) for x in (lo_x, hi_x) for y, zz in ((ya, za), (yb, zb)) for t in (0.0, 0.05)])
                    m.hull("solar", [(x, y + t, zz) for x in (lo_x + 0.035, hi_x - 0.035) for y, zz in ((ya + 0.02, za - 0.035), (yb - 0.02, zb + 0.035)) for t in (0.0, 0.015)], tint=rng.choice(CELL))
                    for q in (1, 2, 3):
                        xx = lo_x + (hi_x - lo_x) * q / 4
                        m.hull(METAL, [(xx + d, y + 0.022, zz) for d in (-0.007, 0.007) for y, zz in ((ya, za), (yb, zb))] + [(xx, ya + 0.03, za), (xx, yb + 0.03, zb)])
                if c % 2 == 0:
                    xm = lo_x + 0.2
                    m.pipe(METAL, (xm, 0.05, z - 0.55), (xm, 1.38, z - 0.55), 0.045, 5)
                    m.pipe(METAL, (xm, 0.05, z + 0.55), (xm, 0.76, z + 0.55), 0.045, 5)
                    m.pipe(METAL, (xm, 0.35, z - 0.55), (xm, 0.72, z + 0.55), 0.03, 4)
            m.pipe(METAL, (sgn * 0.55, 1.32, z - 0.5), (sgn * (0.55 + (n - 1) * 1.06), 1.32, z - 0.5), 0.035, 4)
            m.box(PAINT, (sgn * 0.42 - 0.12, 0.35, z - 0.72), (sgn * 0.42 + 0.12, 0.95, z - 0.55), tint=WHITE)               # a combiner box
    for k in range(3):
        m.pipe(METAL, (-7.2, 0.1, 6.4), (-7.2, 4.4, 6.4), 0.05, 5) if k == 0 else m.pipe(METAL, (-7.2, 4.4 - k * 0.5, 6.4), (-6.7 + k * 0.1, 4.4 - k * 0.5, 6.4), 0.025, 4)     # the weather mast
    m.box(CLAD, (6.2, 0.1, 4.4), (8.8, 2.6, 7.0), bevel=0.04, seg=1, tint=hexc("e0e2dc"))                        # the inverter house
    m.box(CONC, (6.1, 2.6, 4.3), (8.9, 2.75, 7.1), bevel=0.03, seg=1)
    slats(m, 6.6, 8.4, 0.5, 2.0, 7.0, tint=hexc("dfe4e6"))
    m.box(METAL, (4.6, 0.1, 5.0), (5.8, 1.6, 6.2), bevel=0.04, seg=1, tint=(0.85, 0.95, 0.9))                    # a transformer
    for q in range(3):
        m.pipe("paint", (4.8 + q * 0.4, 1.6, 5.6), (4.8 + q * 0.4, 2.4, 5.6), 0.07, 8, tint=hexc("d9c9a8"))
    container(m, 3.2, 7.4, 0.0, hexc("f2f4f2"), 2.8, 1.2, 1.7)
    for k in range(2):
        lamp(m, -6.0 + k * 8.0, 7.4)
    fenced(1.6)
m.finish(out)
