"""More civic buildings, modelled in Blender.   blender -b -P build_civic_extra.py -- <out.glb> <variant>

Variants: lighthouse (water on +z), prison, embassy, stockExchange. Front is +z.
"""
import math
import os
import sys
import random

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, P, hexc
from bl_parts import truck, fence_poly, watch_tower, fan, hazard_ring
from bl_civic import *
from bl_civic import window as civic_window
from bl_style import STYLE, apply_style, crown, forecourt
from bl_dress import *
from bl_plant import gate_house, storage_tank, bullet, shed, air_unit, vent, pallets, ladder, rail, stockpile, bund, steel_tower
from bl_parts import fence

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out = args[0] if args else "extra.glb"
VAR = args[1] if len(args) > 1 else "lighthouse"
m = Model("extra_" + VAR)
if VAR == "stockExchange":
    apply_style(m)
rng = random.Random(abs(hash(VAR)) % 1000 + 9)
CLAD, DARK = "cladding", "steel_dark"


def noise(x, z):
    return (math.sin(x * 1.9) * math.cos(z * 2.4) + math.sin(x * 3.7 + z * 3.3) * 0.5) / 1.5


def window(x, y, z, w=0.9, h=1.4, tint=None):
    civic_window(m, x, y, z, w, h)


if VAR == "lighthouse":
    slab = [(math.cos(math.radians(30 + 60 * k)) * 12.3, math.sin(math.radians(30 + 60 * k)) * 12.3) for k in range(6)]
    m.polygon("wall_concrete", slab, -1.6, 1.7)
    m.polygon("gravel", [(math.cos(math.radians(30 + 60 * k)) * 11.5, math.sin(math.radians(30 + 60 * k)) * 11.5) for k in range(6)], 0.1, 0.04)

    def headland(x, z):
        """The knoll the light stands on: rock at the edges, worn level on top."""
        d = math.hypot((x - 0.8) / 8.4, (z + 1.4) / 7.0)
        y = 1.75 * min(1.0, max(0.0, (1.0 - d + 0.10 * fbm(x * 0.5, z * 0.5, 1.0)) * 3.0)) ** 0.7
        return y + (0.35 * fbm(x * 1.1, z * 1.1, 4.0) if d > 0.7 else 0.05 * fbm(x, z, 2.0)) if d < 1.12 and y > 0.02 else -1.0
    rock(m, -8.6, 10.0, -9.4, 6.4, headland, 44, 38, "stone", (0.50, 0.50, 0.50), 0.0, 2.0)
    m.grid("turf", -4.4, 6.6, -6.2, 3.4, lambda x, z: 1.80 + 0.10 * fbm(x * 0.8, z * 0.8, 6.0) if math.hypot((x - 1.0) / 5.4, (z + 1.4) / 4.7) < 1.0 else -0.4, 26, 24, base=0.0, tint=(0.62, 0.66, 0.42))
    for i, (bx, bz, r) in enumerate(((-6.6, 4.4, 0.7), (-3.2, 5.8, 0.55), (3.0, 6.2, 0.6), (7.6, 4.8, 0.8), (-8.2, 0.6, 0.5), (8.6, -1.6, 0.6), (2.2, 7.4, 0.35))):
        boulder(m, bx, bz, r, i * 2.7, tint=(0.50, 0.50, 0.50))
    # the tower: courses of whitewashed stone that taper, one weathered red band, small deep windows up the stair
    TX, TZ = 0.0, -2.4
    rad = lambda y: 1.12 + 1.15 * (1.0 - (y - 1.7) / 15.6) ** 1.35
    n = 26
    for k in range(n):
        y0, y1 = 1.7 + 15.6 * k / n, 1.7 + 15.6 * (k + 1) / n
        red = 0.36 <= k / n < 0.60
        t = 0.93 + 0.06 * ((k * 7) % 4) / 3
        m.cyl("plaster" if not red else "paint", (TX, y0, TZ), rad(y0), y1 - y0, 28, r2=rad(y1), tint=(0.56 * t, 0.03 * t, 0.0) if red else (1.06 * t, 1.08 * t, 1.10 * t))
        m.tube("stone", (TX, y0 - 0.015, TZ), rad(y0) + 0.012, rad(y0) - 0.1, 0.03, 28, tint=(0.7, 0.7, 0.7))
    m.cyl("stone", (TX, 1.5, TZ), 2.62, 0.75, 28, tint=(0.75, 0.75, 0.75))
    for k in range(5):
        y = 4.6 + k * 2.4
        with m.frame((TX, 0, TZ), yaw=(0.35, -0.5, 0.75, -0.2, 0.5)[k]):
            r = rad(y + 0.4)
            m.box("stone", (-0.3, y - 0.12, r - 0.25), (0.3, y + 1.0, r + 0.1), bevel=0.03, seg=1, tint=(0.8, 0.8, 0.8))
            m.box("dark", (-0.17, y, r + 0.08), (0.17, y + 0.85, r + 0.115))
            m.box(GLASS, (-0.14, y + 0.03, r + 0.11), (0.14, y + 0.82, r + 0.125))
    GY = 17.3
    m.tube(CONC, (TX, GY, TZ), 2.1, 1.1, 0.3, 24)                                                                 # the gallery deck
    m.cyl(CONC, (TX, GY - 0.4, TZ), 1.5, 0.4, 24, r2=1.2)
    for k in range(24):
        a = math.tau * k / 24
        m.pipe(METAL, (TX + math.cos(a) * 2.05, GY + 0.3, TZ + math.sin(a) * 2.05), (TX + math.cos(a) * 2.05, GY + 1.3, TZ + math.sin(a) * 2.05), 0.025, 4)
    m.tube(METAL, (TX, GY + 1.3, TZ), 2.08, 2.02, 0.04, 24)
    m.tube(METAL, (TX, GY + 0.8, TZ), 2.06, 2.02, 0.03, 24)
    for k in range(8):                                                                                           # the lantern room: glass between mullions
        a0, a1 = math.tau * k / 8, math.tau * (k + 1) / 8
        pts = []
        for a in (a0, a1):
            pts += [(TX + math.cos(a) * 1.1, GY + 0.3, TZ + math.sin(a) * 1.1), (TX + math.cos(a) * 1.1, GY + 2.4, TZ + math.sin(a) * 1.1)]
        m.hull(GLASS, pts, tint=(1.6, 1.8, 2.0))
        m.pipe(METAL, (TX + math.cos(a0) * 1.1, GY + 0.3, TZ + math.sin(a0) * 1.1), (TX + math.cos(a0) * 1.1, GY + 2.4, TZ + math.sin(a0) * 1.1), 0.05, 5)
    m.cyl("glow_warm", (TX, GY + 0.5, TZ), 0.45, 1.5, 14, tint=(1.0, 0.9, 0.55))
    m.cyl("paint", (TX, GY + 0.35, TZ), 0.5, 0.15, 14, tint=hexc("2a2f33"))
    m.cyl("paint", (TX, GY + 2.4, TZ), 1.25, 0.2, 24, tint=hexc("7a3a30"))
    m.cyl("paint", (TX, GY + 2.6, TZ), 1.2, 0.7, 24, r2=0.15, tint=hexc("2a2f33"))
    m.pipe("gold", (TX, GY + 3.3, TZ), (TX, GY + 4.1, TZ), 0.05, 6, r2=0.015)
    m.lathe("gold", (TX, GY + 3.3, TZ), [(0.0, 0.0), (0.18, 0.0), (0.2, 0.2), (0.0, 0.4)], 8)
    # the door, the keeper's cottage, the fog horn, a jetty and a boat
    m.box("dark", (-0.5, 1.7, TZ + 2.1), (0.5, 3.4, TZ + 2.3))
    m.box("wood", (-0.45, 1.7, TZ + 2.18), (0.45, 3.3, TZ + 2.3), bevel=0.02, seg=1, tint=(0.4, 0.28, 0.2))
    steps(m, -1.0, 1.0, TZ + 2.2, 4, 0.16, 0.3, role=STONE)
    HX0, HX1, HZ0, HZ1 = 3.4, 7.4, 1.0, 4.2                                                                       # the keeper's house and its store
    m.box("stone", (HX0 - 0.1, 0.3, HZ0 - 0.1), (HX1 + 0.1, 1.95, HZ1 + 0.1), bevel=0.04, seg=1, tint=(0.72, 0.72, 0.72))
    m.box("plaster", (HX0, 1.9, HZ0), (HX1, 4.0, HZ1), bevel=0.02, seg=1, tint=(1.04, 1.05, 1.06))
    gable_roof(m, HX0, HX1, HZ0, HZ1, 4.0, 1.7, overhang=0.25, role="roof_slate")
    for sx in (HX0, HX1):
        m.hull("plaster", [(sx + d, y, z) for d in (-0.05, 0.05) for y, z in ((4.0, HZ0 + 0.05), (4.0, HZ1 - 0.05), (5.6, (HZ0 + HZ1) / 2))], tint=(1.04, 1.05, 1.06))
    quoins(m, HX0, HX1, HZ0, HZ1, 1.9, 4.0, tint=(0.8, 0.8, 0.8))
    windows(m, HX0, HX1, HZ0, HZ1, (2.5,), 0.7, 1.0, 1.9, "lrb", 0.9)
    shed(m, -5.4, -2.9, -6.6, -4.4, 3.4, wall=hexc("d8d6cc"), rise=0.6, windows=False)
    m.box("brick", (6.4, 4.0, 2.3), (7.0, 6.2, 2.9), bevel=0.03, seg=1)
    m.marker("Smoke_Home_0", (6.7, 6.4, 2.6))
    for k in range(2):
        window(4.1 + k * 2.6, 2.5, 4.2, 0.75, 1.05)
    m.box("wood", (5.0, 1.8, 4.2), (5.8, 3.6, 4.26), tint=(0.4, 0.28, 0.2))
    m.box("wood", (-1.0, 0.6, 5.8), (1.0, 0.7, 12.0), bevel=0.01, seg=1, tint=hexc("a08060"))                    # a jetty toward the water
    for k in range(5):
        for sx in (-1, 1):
            m.cyl("wood", (sx * 0.95, -1.0, 6.2 + k * 1.3), 0.12, 1.6, 8, tint=hexc("5a4232"))
    m.pipe(METAL, (0.0, 0.7, 11.8), (0.0, 2.0, 11.8), 0.03, 5)
    m.box("glow_red", (-0.1, 2.0, 11.7), (0.1, 2.2, 11.9))
    m.cyl("paint", (-4.4, 1.7, 1.2), 0.4, 0.6, 12, tint=hexc("2a2f33"))                                          # the fog horn
    m.cyl("paint", (-4.4, 2.3, 1.2), 0.5, 0.4, 12, r2=0.15, tint=hexc("c0392b"))
    for k in range(3):
        with m.frame((-6.4 + k * 1.2, 0.3, 5.0), yaw=0.2 * k):                                                  # skiffs hauled out, upside down
            m.loft("paint", [[(math.cos(math.pi * q / 6) * w, 0.05 + math.sin(math.pi * q / 6) * w * 0.9, z) for q in range(7)] for z, w in ((-1.1, 0.34), (-0.5, 0.46), (0.2, 0.46), (0.8, 0.3), (1.2, 0.05))], outward_from=(0, 0, 0), tint=(hexc("4a6576"), hexc("8a8a80"), hexc("6e4038"))[k])
    
    flagpole(m, 5.9, 5.6, 6.0)
    for k in range(6):
        a = math.radians(30 + 60 * k)
        lamp(m, math.cos(a) * 10.0, math.sin(a) * 10.0, 2.4)
elif VAR == "prison":
    ground(m, lawns=False, pave=hexc("b8b8b4"))
    m.polygon("gravel", [(math.cos(math.radians(30 + 60 * k)) * 11.4, math.sin(math.radians(30 + 60 * k)) * 11.4) for k in range(6)], 0.13, 0.03)
    # the cell block: a long concrete hall with rows of barred windows, a gatehouse tower, an admin wing
    X0, X1, Z0, Z1 = -6.2, 6.2, -8.6, -3.6
    m.box("wall_concrete", (X0 - 0.2, 0.1, Z0 - 0.2), (X1 + 0.2, 0.7, Z1 + 0.2), bevel=0.03, seg=1)
    m.box("wall_concrete", (X0, 0.7, Z0), (X1, 7.4, Z1), bevel=0.04, seg=1, tint=(0.82, 0.82, 0.84))
    for side, (fr, length) in zip("flrb", sides(m, X0, X1, Z0, Z1)):
        with fr:
            n = int(length / 1.05)
            for r_ in range(3):
                y = 1.4 + r_ * 1.9
                for k in range(n):
                    wx = -length / 2 + (k + 0.5) * length / n
                    if side == "f" and abs(wx) < 2.3 and r_ < 2:
                        continue
                    m.box("wall_concrete", (wx - 0.36, y - 0.12, 0.0), (wx + 0.36, y + 1.02, 0.1), bevel=0.02, seg=1, tint=(1.05, 1.04, 1.0))
                    m.box("dark", (wx - 0.24, y, 0.095), (wx + 0.24, y + 0.88, 0.105))
                    m.box(GLASS, (wx - 0.22, y + 0.02, 0.1), (wx + 0.22, y + 0.86, 0.112))
                    for q in range(4):
                        m.pipe(DARK, (wx - 0.18 + q * 0.12, y, 0.14), (wx - 0.18 + q * 0.12, y + 0.88, 0.14), 0.014, 3)
                m.box("wall_concrete", (-length / 2, y - 0.42, 0.0), (length / 2, y - 0.3, 0.07), tint=(0.8, 0.8, 0.8))
            for k in range(int(length / 3.1) + 1):                                             # buttress piers
                wx = -length / 2 + k * length / int(length / 3.1)
                if side == "f" and abs(wx) < 2.4:
                    continue
                m.box("wall_concrete", (wx - 0.17, 0.7, 0.0), (wx + 0.17, 7.4, 0.2), bevel=0.03, seg=1, tint=(0.92, 0.92, 0.92))
    corners(m, X0, X1, Z0, Z1, 0.8, 7.3)
    m.box("wall_concrete", (X0 - 0.3, 7.4, Z0 - 0.3), (X1 + 0.3, 7.7, Z1 + 0.3), bevel=0.03, seg=1)
    deck(m, X0 - 0.2, X1 + 0.2, Z0 - 0.2, Z1 + 0.2, 7.7, rng, units=3, vents=5, hatch=True, par=0.5)
    control_cab(m, 4.9, -7.2, 9.6, 0.95, 0.7, 7.7)
    # the gate: a sally port with two heavy leaves and a lit sign, flanked by guard towers
    m.box("wall_concrete", (-2.2, 0.7, Z1), (2.2, 5.0, Z1 + 1.0), bevel=0.05, seg=1, tint=(0.95, 0.95, 0.98))
    m.box("dark", (-1.4, 0.7, Z1 + 0.98), (1.4, 3.2, Z1 + 1.02))
    for sx in (-1, 1):
        m.box(DARK, (sx * 0.7 - 0.66, 0.72, Z1 + 1.02), (sx * 0.7 + 0.66, 3.1, Z1 + 1.12), bevel=0.03, seg=1)
        for q in range(7):
            m.pipe(METAL, (sx * 0.7 - 0.55 + q * 0.18, 0.8, Z1 + 1.14), (sx * 0.7 - 0.55 + q * 0.18, 3.0, Z1 + 1.14), 0.025, 4)
    m.box("hazard", (-1.4, 3.3, Z1 + 1.0), (1.4, 3.5, Z1 + 1.1))
    sign(m, -1.5, 1.5, 3.8, 4.5, Z1 + 1.0, text="PRISON")
    # the walled yard in front: a high wall with razor wire and corner towers, an exercise yard with a basketball hoop
    m.box("wall_concrete", (-9.2, 0.1, -3.4), (-9.0, 4.2, 6.6), bevel=0.02, seg=1)
    m.box("wall_concrete", (9.0, 0.1, -3.4), (9.2, 4.2, 6.6), bevel=0.02, seg=1)
    m.box("wall_concrete", (-9.2, 0.1, 6.4), (-2.6, 4.2, 6.6), bevel=0.02, seg=1)
    m.box("wall_concrete", (2.6, 0.1, 6.4), (9.2, 4.2, 6.6), bevel=0.02, seg=1)
    for x0, z0, x1, z1 in ((-9.1, -3.4, -9.1, 6.5), (9.1, -3.4, 9.1, 6.5), (-9.2, 6.5, -2.6, 6.5), (2.6, 6.5, 9.2, 6.5)):
        razor(m, [(x0, z0), (x1, z1)], 4.3)
        length = math.hypot(x1 - x0, z1 - z0)
        n = max(2, int(length / 1.9))
        with m.frame((x0, 0, z0), yaw=-math.atan2(z1 - z0, x1 - x0)):
            m.box("wall_concrete", (0, 4.18, -0.2), (length, 4.32, 0.2), bevel=0.02, seg=1, tint=(0.9, 0.9, 0.9))
            for k in range(n + 1):                                                          # posts between the wall panels
                m.box("wall_concrete", (length * k / n - 0.13, 0.1, -0.19), (length * k / n + 0.13, 4.2, 0.19), bevel=0.02, seg=1, tint=(1.04, 1.04, 1.02))
    for sx in (-1, 1):                                                                       # gate piers and a sliding steel gate drawn half across
        m.box("wall_concrete", (sx * 2.6 - 0.35, 0.1, 6.1), (sx * 2.6 + 0.35, 4.9, 6.9), bevel=0.04, seg=1, tint=(1.04, 1.04, 1.02))
    for k in range(12):
        m.pipe(DARK, (-2.2 + k * 0.2, 0.2, 6.5), (-2.2 + k * 0.2, 3.6, 6.5), 0.025, 4)
    for y in (0.3, 1.9, 3.6):
        m.box(DARK, (-2.3, y, 6.46), (0.1, y + 0.08, 6.54))
    fence(m, -7.4, -1.4, 1.2, 5.5)
    shed(m, 3.2, 7.6, 1.4, 4.6, 2.7, wall=hexc("9aa19c"), roof=hexc("6f7a80"), rise=0.8, door=5.4)
    gate_house(m, 3.9, 8.0)
    for p in ((-9.0, 6.4), (9.0, 6.4), (-9.0, -3.4), (9.0, -3.4)):
        watch_tower(m, p[0] * 0.9, p[1] * 0.9, 5.6)
    m.box("asphalt", (-6.0, 0.13, 0.4), (-0.4, 0.15, 5.4))
    m.pipe(METAL, (-3.2, 0.13, 0.9), (-3.2, 3.0, 0.9), 0.05, 6)
    m.box("paint", (-3.7, 2.7, 0.85), (-2.7, 3.3, 0.95), tint=hexc("f0eee4"))
    m.tube("paint", (-3.2, 2.7, 1.2), 0.2, 0.17, 0.03, 12, tint=hexc("d85a2a"))
    for p in ((-3.0, 8.6), (3.0, 8.6)):
        lamp(m, p[0], p[1], 4.0)
    m.pipe(METAL, (0.0, 0.1, 8.0), (0.0, 6.0, 8.0), 0.05, 6)
    m.box("banner", (0.02, 4.8, 8.0), (0.04, 5.9, 9.0))
elif VAR == "embassy":
    ground(m, lawns=True, pave=hexc("d0ccc0"))
    # a formal mansion: a rusticated base, columned portico, wings with balustrades, a hip roof with dormers, flags before it
    X0, X1, Z0, Z1 = -7.0, 7.0, -8.6, -3.6
    m.box(STONE, (X0 - 0.2, 0.1, Z0 - 0.2), (X1 + 0.2, 1.2, Z1 + 0.2), bevel=0.03, seg=1)
    m.box("plaster", (X0, 1.2, Z0), (X1, 7.4, Z1), bevel=0.03, seg=1, tint=hexc("f0e8d8"))
    for fl in range(2):
        for k in range(8):
            wx = X0 + 1.0 + k * 1.72
            if abs(wx) < 1.7:
                continue
            window(wx, 1.9 + fl * 2.9, Z1, 0.9, 1.8)
    m.box(STONE, (X0 - 0.3, 7.4, Z0 - 0.3), (X1 + 0.3, 7.8, Z1 + 0.35), bevel=0.04, seg=2)
    for k in range(25):
        m.cyl(STONE, (X0 - 0.2 + k * (X1 - X0 + 0.4) / 24, 7.8, Z1 + 0.15), 0.07, 0.5, 8)
    m.box(STONE, (X0 - 0.3, 8.3, Z1 + 0.05), (X1 + 0.3, 8.4, Z1 + 0.25), bevel=0.02, seg=1)
    hip_roof(m, X0, X1, Z0, Z1, 7.8, 1.9, overhang=0.0, role="roof_slate")
    for k in range(4):
        dx = -4.5 + k * 3.0
        m.box("plaster", (dx - 0.6, 8.4, Z1 - 1.2), (dx + 0.6, 9.5, Z1 - 0.2), bevel=0.03, seg=1, tint=hexc("f0e8d8"))
        m.hull("roof_slate", [(dx - 0.8, 9.5, Z1 - 1.3), (dx + 0.8, 9.5, Z1 - 1.3), (dx - 0.8, 9.5, Z1 - 0.1), (dx + 0.8, 9.5, Z1 - 0.1), (dx, 10.3, Z1 - 0.7)])
        m.box("dark", (dx - 0.35, 8.7, Z1 - 0.22), (dx + 0.35, 9.4, Z1 - 0.18))
    for i in range(4):
        column(m, -1.9 + i * 1.27, Z1 + 0.5, 1.2, 6.8, 0.28, STONE)
    m.box(STONE, (-2.6, 6.8, Z1), (2.6, 7.3, Z1 + 0.9), bevel=0.03, seg=1)
    pediment(m, -2.8, 2.8, 7.3, Z1 + 0.9, 1.4, 0.4, role=STONE)
    m.cyl("gold", (0.0, 8.3, Z1 + 0.92), 0.4, 0.05, 20)
    m.box("dark", (-1.0, 1.2, Z1 - 0.02), (1.0, 4.4, Z1 + 0.02))
    for sx in (-1, 1):
        m.box("wood", (sx * 0.5 - 0.48, 1.2, Z1), (sx * 0.5 + 0.48, 4.3, Z1 + 0.1), bevel=0.02, seg=1, tint=(0.38, 0.26, 0.18))
    steps(m, -2.2, 2.2, Z1 + 0.9, 6, 0.2, 0.34, role=STONE)
    quoins(m, X0, X1, Z0, Z1, 1.3, 7.3)
    cornice(m, X0, X1, Z0, Z1, 7.4)
    windows(m, X0, X1, Z0, Z1, (1.9, 4.8), 0.9, 1.8, 1.9, "lrb")
    m.box(STONE, (X0 - 0.06, 4.15, Z0 - 0.06), (X1 + 0.06, 4.35, Z1 + 0.1), bevel=0.02, seg=1)
    chimney(m, -5.6, -7.2, 8.2, 11.4)
    chimney(m, 5.6, -7.2, 8.2, 11.4)
    hedge(m, (-6.9, -3.0), (-3.4, -3.0), 0.8, rng)
    hedge(m, (3.4, -3.0), (6.9, -3.0), 0.8, rng)
    # the gate: two stone piers with iron railings, a guard booth, five flagpoles and a driveway circle
    for sx in (-1, 1):
        m.box(STONE, (sx * 2.2 - 0.4, 0.13, 8.4), (sx * 2.2 + 0.4, 2.6, 9.2), bevel=0.03, seg=1)
        m.dome("gold", (sx * 2.2, 2.6, 8.8), 0.35, 0.3, 8, 3)
    iron_fence(m, [(-8.0, 8.6), (-2.7, 8.6)], 2.0, pier=2.6)
    iron_fence(m, [(2.7, 8.6), (8.0, 8.6)], 2.0, pier=2.6)
    for k in range(5):
        fx = -4.0 + k * 2.0
        m.pipe(METAL, (fx, 0.13, 4.0), (fx, 8.0, 4.0), 0.05, 6)
        m.cyl("gold", (fx, 8.0, 4.0), 0.1, 0.1, 8)
        m.box("banner" if k == 2 else "paint", (fx + 0.02, 6.5, 4.0), (fx + 0.04, 7.8, 5.2), tint=[hexc("8f4238"), hexc("44657f"), (1, 1, 1), hexc("58704c"), hexc("b39a4c")][k])
    m.cyl("pavers", (0.0, 0.16, 0.8), 3.2, 0.02, 28, tint=hexc("c8c2b2"))
    m.cyl("turf", (0.0, 0.18, 0.8), 1.6, 0.04, 20, tint=hexc("5a8a46"))
    m.lathe("stone", (0.0, 0.18, 0.8), [(0.0, 0.0), (0.9, 0.0), (0.95, 0.3), (0.3, 0.36), (0.22, 1.1), (0.75, 1.35), (0.7, 1.45), (0.0, 1.4)], 16)
    hedge(m, (-1.2, 2.2), (1.2, 2.2), 0.4, rng)
    gate_house(m, 4.4, 6.6)
    for p in ((-9.0, 5.0), (9.0, 5.0), (-9.4, -2.0), (9.4, -2.0)):
        tree(m, p[0], p[1], 2.6, 1.15)
    for k in range(6):
        a = math.radians(30 + 60 * k)
        lamp(m, math.cos(a) * 9.8, math.sin(a) * 9.8)
else:   # stockExchange
    ground(m, lawns=False, pave=hexc("c8c8c4"))
    X0, X1, Z0, Z1 = -6.0, 6.0, -8.6, -3.0
    m.box(STONE, (X0 - 0.3, 0.1, Z0 - 0.3), (X1 + 0.3, 1.4, 0.8), bevel=0.04, seg=2, tint=(1.0, 1.0, 1.03))
    steps(m, -3.4, 3.4, 0.8, 6, 0.22, 0.4, role=STONE)
    m.box(STONE, (X0, 1.4, Z0), (X1, 8.4, Z1), bevel=0.04, seg=1, tint=(1.0, 1.0, 1.03))
    for k in range(9):
        m.box("dark", (X0, 1.8 + k * 0.7, Z1 - 0.01), (X1, 1.82 + k * 0.7, Z1 + 0.02), tint=(0.5, 0.5, 0.5))
    for i in range(6):
        column(m, -4.2 + i * 1.68, -1.0, 1.4, 8.0, 0.36, STONE)
    m.box(STONE, (-5.0, 8.0, Z1), (5.0, 8.6, -0.3), bevel=0.04, seg=1, tint=(1.0, 1.0, 1.03))
    m.box("gold", (-4.5, 8.15, -0.28), (4.5, 8.55, -0.24))
    for k in range(10):
        m.box("dark", (-4.2 + k * 0.85, 8.25, -0.24), (-4.1 + k * 0.85, 8.45, -0.22))
    pediment(m, -5.2, 5.2, 8.6, -0.3, 1.9, 0.5, role=STONE)
    for k in range(5):                                                                                           # a frieze of bas-relief figures as pale blocks
        m.box(STONE, (-3.0 + k * 1.3, 9.2, -0.5), (-2.4 + k * 1.3, 10.0, -0.3), bevel=0.04, seg=2, tint=(0.9, 0.9, 0.9))
    m.box(STONE, (X0 - 0.1, 8.4, Z0 - 0.1), (X1 + 0.1, 8.8, Z1 + 0.1), bevel=0.03, seg=1)
    m.box("dark", (-1.4, 1.4, Z1 - 0.02), (1.4, 5.4, Z1 + 0.02))
    for sx in (-1, 1):
        m.box(DARK, (sx * 0.7 - 0.66, 1.4, Z1), (sx * 0.7 + 0.66, 5.2, Z1 + 0.1), bevel=0.03, seg=1)
        m.box("gold", (sx * 0.7 - 0.5, 2.0, Z1 + 0.1), (sx * 0.7 + 0.5, 4.4, Z1 + 0.13), bevel=0.02, seg=1, tint=(0.5, 0.4, 0.2))
    deck(m, X0 - 0.05, X1 + 0.05, Z0 - 0.05, Z1 + 0.05, 8.8, rng, units=2, vents=3, sky=0, hatch=False, par=0.6, role=STONE)
    quoins(m, X0, X1, Z0, Z1, 1.5, 7.9)
    cornice(m, X0, X1, Z0, Z1, 8.4)
    for fr, length in sides(m, X0, X1, Z0, Z1, "lrb"):
        with fr:
            n = int(length / 1.75)
            for k in range(n + 1):
                pilaster(m, (k - n / 2) * (length - 1.5) / n, 0.0, 1.5, 7.9, 0.36)
            for k in range(n):
                x = (k + 0.5 - n / 2) * (length - 1.5) / n
                civic_window(m, x, 2.2, 0.0, 0.8, 2.3)
                civic_window(m, x, 5.4, 0.0, 0.8, 1.5)
    # a rooftop glass dome over the trading floor and a ticker display on the front
    m.cyl(STONE, (0.0, 8.8, -6.0), 2.35, 0.7, 24)
    m.tube(STONE, (0.0, 9.5, -6.0), 2.5, 2.1, 0.14, 24)
    m.lathe(GLASS, (0.0, 9.55, -6.0), [(0.0, 0.0), (2.2, 0.0), (2.08, 0.6), (1.6, 1.2), (0.8, 1.62), (0.0, 1.75)], 24, tint=(0.8, 0.88, 0.92))
    prof = [(2.23, 0.0), (2.11, 0.6), (1.63, 1.21), (0.83, 1.64), (0.05, 1.78)]
    for k in range(16):
        a = math.tau * k / 16
        for (r0, y0), (r1, y1) in zip(prof, prof[1:]):
            m.pipe(METAL, (math.cos(a) * r0, 9.55 + y0, -6.0 + math.sin(a) * r0), (math.cos(a) * r1, 9.55 + y1, -6.0 + math.sin(a) * r1), 0.035, 4)
    for r, y in prof[1:3]:
        m.tube(METAL, (0.0, 9.55 + y - 0.03, -6.0), r + 0.03, r - 0.04, 0.06, 24)
    m.cyl("copper", (0.0, 11.2, -6.0), 0.35, 0.35, 10, r2=0.05)
    m.box("paint", (-3.0, 5.7, Z1 + 0.0), (3.0, 7.0, Z1 + 0.08), tint=hexc("1d252a"))
    for k in range(10):
        m.box("glow_green" if k % 3 else "glow_red", (-2.8 + k * 0.58, 6.2 + (k % 3) * 0.12, Z1 + 0.08), (-2.5 + k * 0.58, 6.3 + (k % 3) * 0.12, Z1 + 0.1))
    # the forecourt: the bull and the bear on plinths, armoured van, lamps, trees, flags
    for sx, tintc, nm in ((-1, hexc("5a3a2a"), "bull"), (1, hexc("3a3a3a"), "bear")):
        m.box(STONE, (sx * 5.4 - 0.9, 0.13, 3.0), (sx * 5.4 + 0.9, 0.9, 4.4), bevel=0.04, seg=1)
        with m.frame((sx * 5.4, 0.9, 3.7), yaw=-sx * 0.4):
            m.hull("paint", [(-0.4, 0.0, -0.7), (0.4, 0.0, -0.7), (-0.4, 0.0, 0.5), (0.4, 0.0, 0.5), (-0.35, 0.9, -0.6), (0.35, 0.9, -0.6), (-0.3, 0.9, 0.3), (0.3, 0.9, 0.3)], tint=tintc)
            m.hull("paint", [(-0.25, 0.4, 0.4), (0.25, 0.4, 0.4), (-0.2, 0.4, 0.9), (0.2, 0.4, 0.9), (-0.2, 1.0, 0.4), (0.2, 1.0, 0.4), (-0.15, 0.9, 0.9), (0.15, 0.9, 0.9)], tint=tintc)
            if nm == "bull":
                for hx in (-1, 1):
                    m.pipe("paint", (hx * 0.15, 1.0, 0.85), (hx * 0.4, 1.3, 0.8), 0.04, 5, tint=hexc("f0eee4"))
            for lx in (-0.3, 0.3):
                for lz in (-0.5, 0.4):
                    m.box("paint", (lx - 0.07, 0.0, lz - 0.07), (lx + 0.07, 0.4, lz + 0.07), tint=tintc)
    for sx in (-1, 1):
        for k in range(3):
            lamp(m, sx * (2.4 + k * 2.4), 4.6)
    for k in range(4):
        fx = -4.5 + k * 3.0
        m.pipe(METAL, (fx, 0.13, 6.4), (fx, 6.0, 6.4), 0.05, 6)
        m.box("paint", (fx + 0.02, 4.8, 6.4), (fx + 0.04, 5.9, 7.4), tint=[hexc("8f4238"), hexc("44657f"), hexc("58704c"), hexc("b39a4c")][k])
    for p in ((-9.0, 7.0), (9.0, 7.0), (-9.4, -3.0), (9.4, -3.0)):
        tree(m, p[0], p[1], 2.4, 1.05)
    for k in range(6):
        a = math.radians(30 + 60 * k)
        lamp(m, math.cos(a) * 9.8, math.sin(a) * 9.8)
if VAR == "stockExchange" and STYLE != "euro":
    crown(m, 0.0, 8.8, -5.8, 12.0, 5.6, corners_only=True)
    forecourt(m, 9.0)
m.finish(out)
