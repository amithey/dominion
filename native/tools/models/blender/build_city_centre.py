"""The City Centre, modelled in Blender.   blender -b -P build_city_centre.py -- <out.glb> [style]

A city's heart: a stepped civic tower of stone and glass at the back, two mid-rise mixed-use blocks with shopfronts and awnings
either side, a round plaza with a fountain and an obelisk, a bus shelter, a news kiosk, a clock on a pole, benches, lamps and
trees. Front is +z.
"""
import math
import os
import sys
import random

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, P, hexc
from bl_civic import *
from bl_style import STYLE, apply_style, crown, forecourt
from bl_dress import *
from bl_plant import gate_house, shed, air_unit, vent, pallets, ladder, rail

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "city_centre.glb"
m = Model("city_centre")
rng = random.Random(12)
apply_style(m)
ground(m, lawns=False)

# ------------------------------------------------------------------ the civic tower: three setbacks, glass bands, a crown
m.box(STONE, (-4.6, 0.1, -9.0), (4.6, 5.0, -3.4), bevel=0.04, seg=1)                                           # the base with an arcade
for i in range(5):
    px = -3.6 + i * 1.8
    m.box(STONE, (px - 0.25, 0.1, -3.4), (px + 0.25, 4.0, -2.9), bevel=0.03, seg=1, tint=(1.05, 1.05, 1.05))
m.box(STONE, (-4.8, 4.0, -3.5), (4.8, 4.4, -2.7), bevel=0.03, seg=1)
for i in range(4):
    m.box("dark", (-3.0 + i * 1.8 - 0.55, 0.1, -3.42), (-3.0 + i * 1.8 + 0.55, 3.2, -3.4))
    m.box("glass", (-3.0 + i * 1.8 - 0.5, 0.2, -3.4), (-3.0 + i * 1.8 + 0.5, 3.1, -3.36))
m.box("gold", (-0.7, 3.4, -3.34), (0.7, 3.7, -3.3))
for (x0, x1, z0, z1, y0, y1) in ((-3.8, 3.8, -8.4, -4.0, 5.0, 11.0), (-2.8, 2.8, -7.6, -4.8, 11.0, 16.0), (-1.8, 1.8, -6.8, -5.4, 16.0, 19.5)):
    m.box(STONE, (x0, y0, z0), (x1, y1, z1), bevel=0.03, seg=1)
    for fr, length in sides(m, x0, x1, z0, z1):                                                                # glass between stone piers that run the full height
        with fr:
            curtain(m, length - 0.7, y0 + 0.1, y1 - 0.2, 1.5, 0.95, (0.85, 0.95, 1.05), hexc("a9a79c"), rng, 0.3)
            n = max(2, int(length / 1.9))
            for k in range(n + 1):
                x = -length / 2 + 0.17 + (length - 0.34) * k / n
                m.box(STONE, (x - 0.17, y0, 0.0), (x + 0.17, y1 + 0.55, 0.24), bevel=0.02, seg=1)
                m.hull(STONE, [(x + a, y1 + 0.55, b) for a in (-0.17, 0.17) for b in (0.0, 0.24)] + [(x, y1 + 0.95, 0.12)])
    m.box(STONE, (x0 - 0.2, y1, z0 - 0.2), (x1 + 0.2, y1 + 0.3, z1 + 0.2), bevel=0.03, seg=1)               # the setback ledge
    m.box("asphalt", (x0, y1 + 0.3, z0), (x1, y1 + 0.34, z1), tint=FELT)
for sx in (-1, 1):                                                                                             # machinery on the setbacks
    air_unit(m, sx * 3.25, 11.34, -6.2, 0.7, 0.9, 0.7)
cornice(m, -4.6, 4.6, -9.0, -3.4, 4.0, which="lrb")
windows(m, -4.6, 4.6, -9.0, -3.4, (1.2,), 1.1, 2.2, 1.9, "lrb")
m.pipe(METAL, (0.0, 19.8, -6.1), (0.0, 24.0, -6.1), 0.08, 8, r2=0.03)
m.cyl("glow_red", (0.0, 24.0, -6.1), 0.1, 0.16, 8)
with m.frame((0.0, 17.8, -5.35), pitch=math.pi / 2):
    m.cyl("paint", (0, 0, 0), 0.8, 0.08, 24, tint=hexc("f4f0e4"))
    m.tube("gold", (0, 0, 0), 0.85, 0.76, 0.1, 24)
m.box("dark", (-0.03, 17.8, -5.3), (0.03, 18.4, -5.26))
m.box("dark", (-0.03, 17.77, -5.3), (0.4, 17.83, -5.26))

# ------------------------------------------------------------------ the mixed-use blocks either side: shops below, flats above
for sx in (-1, 1):
    x0, x1 = (4.4, 8.4) if sx > 0 else (-8.4, -4.4)
    m.box(PLASTER, (x0, 0.1, -6.8), (x1, 8.6, -1.6), bevel=0.03, seg=1, tint=hexc("e8dcc4") if sx > 0 else hexc("d8c4a8"))
    m.box(STONE, (x0 - 0.1, 0.1, -1.7), (x1 + 0.1, 3.0, -1.5), bevel=0.02, seg=1)
    tone = hexc("7a3f38") if sx > 0 else hexc("3f5a55")
    for k in range(3):                                                                                         # shopfronts: glass over a stall riser, a door in the middle
        a = x0 + 0.2 + k * 1.2
        m.box("dark", (a, 0.15, -1.52), (a + 1.12, 2.45, -1.49))
        m.box("glass", (a + 0.06, 0.6 if k != 1 else 0.25, -1.5), (a + 1.06, 2.38, -1.47))
        m.box("wood", (a, 0.15, -1.52), (a + 1.12, 0.55 if k != 1 else 0.22, -1.44), tint=tone)
        for q in (a, a + 1.06):
            m.box("wood", (q - 0.02, 0.15, -1.52), (q + 0.08, 2.5, -1.42), tint=tone)
    sign(m, x0 + 0.2, x1 - 0.2, 2.52, 3.0, -1.5, tone, "HOTEL" if sx > 0 else "CAFE")
    for k in range(9):                                                                                         # a folding awning, its cloth faded
        a = x0 + 0.3 + k * 0.38
        c = tuple(q * (1.0 if k % 2 else 1.7) for q in tone)
        m.hull("paint", [(b, y, z) for b in (a, a + 0.38) for y, z in ((2.5, -1.45), (2.46, -1.45), (2.0, -0.6), (1.96, -0.6))], tint=c)
        m.box("paint", (a, 1.82, -0.62), (a + 0.38, 1.98, -0.6), tint=c)
    for fl in range(3):
        for i in range(3):
            window(m, x0 + 0.7 + i * 1.3, 3.5 + fl * 1.7, -1.6, 0.8, 1.2, 1)
    windows(m, x0, x1, -6.8, -1.6, (3.5, 5.2, 6.9), 0.8, 1.2, 1.5, "lrb")
    quoins(m, x0, x1, -6.8, -1.6, 3.1, 8.5)
    cornice(m, x0, x1, -6.8, -1.6, 8.6, step=0.34)
    m.box(STONE, (x0 - 0.06, 3.05, -6.86), (x1 + 0.06, 3.25, -1.45), bevel=0.02, seg=1)
    for fl in range(2):                                                                                        # iron balconies on the middle bay
        y = 5.05 + fl * 1.7
        m.box(STONE, (x0 + 1.45, y - 0.12, -1.6), (x1 - 1.45, y, -1.05), bevel=0.02, seg=1)
        rail(m, [(x0 + 1.47, -1.6), (x0 + 1.47, -1.08), (x1 - 1.47, -1.08), (x1 - 1.47, -1.6)], y, 0.55, 0.016, 0.16)
    split_ac(m, x0 + 0.5, 4.75, -1.6)
    m.box(STONE, (x0 - 0.2, 8.6, -7.0), (x1 + 0.2, 8.9, -1.4), bevel=0.04, seg=1)
    if STYLE in ("euro", "us"):
        deck(m, x0 - 0.15, x1 + 0.15, -6.95, -1.45, 8.9, rng, units=1, vents=3, hatch=True, par=0.4, role=STONE)
        chimney(m, x0 + 0.7, -5.9, 8.9, 10.6)
    else:
        crown(m, sx * 6.4, 8.9, -4.3, 4.0, 5.2, corners_only=True)

# ------------------------------------------------------------------ the plaza: a ring fountain, an obelisk, a bus shelter, a kiosk
m.tube(STONE, (0.0, 0.13, 4.0), 3.6, 3.3, 0.5, 32)
m.cyl("glass", (0.0, 0.5, 4.0), 3.3, 0.04, 32, tint=(0.7, 1.1, 1.5))
m.cyl(STONE, (0.0, 0.5, 4.0), 0.9, 0.5, 14)
m.hull(STONE, [(-0.35, 1.0, 3.65), (0.35, 1.0, 3.65), (-0.35, 1.0, 4.35), (0.35, 1.0, 4.35), (-0.12, 6.4, 3.88), (0.12, 6.4, 3.88), (-0.12, 6.4, 4.12), (0.12, 6.4, 4.12)])
m.hull("gold", [(-0.12, 6.4, 3.88), (0.12, 6.4, 3.88), (-0.12, 6.4, 4.12), (0.12, 6.4, 4.12), (0.0, 7.0, 4.0)])
for k in range(8):
    a = math.tau * k / 8
    m.pipe("glass", (math.cos(a) * 2.6, 0.6, 4.0 + math.sin(a) * 2.6), (math.cos(a) * 1.6, 1.6, 4.0 + math.sin(a) * 1.6), 0.02, 4)
# a bus shelter
m.box("glass", (-9.0, 0.9, 1.0), (-6.6, 2.7, 1.05))
m.box("cladding", (-9.2, 2.7, 0.6), (-6.4, 2.85, 1.9), bevel=0.02, seg=1)
for sx in (-9.0, -6.6):
    m.pipe(DARK, (sx, 0.13, 1.0), (sx, 2.7, 1.0), 0.04, 6)
m.box("wood", (-8.6, 0.5, 1.2), (-7.0, 0.58, 1.7))
m.box("glow_cyan", (-8.0, 1.2, 0.96), (-7.2, 1.9, 1.0))
# a news kiosk
newsstand(m, 6.0, 6.4)
# a clock on a pole
m.pipe(DARK, (-5.2, 0.13, 6.8), (-5.2, 4.2, 6.8), 0.07, 8)
for fr in (0.0, math.pi / 2):
    with m.frame((-5.2, 4.45, 6.8), yaw=fr):
        if fr == 0.0:
            m.box(DARK, (-0.42, -0.42, -0.42), (0.42, 0.42, 0.42), bevel=0.06, seg=2)
        for s in (-1, 1):
            with m.frame((0, 0, s * 0.43), pitch=math.pi / 2):
                m.cyl("plaster", (0, -0.01, 0), 0.34, 0.03, 18)
            m.box("dark", (-0.015, 0.0, s * 0.45 - 0.01), (0.015, 0.26, s * 0.45 + 0.01))
            m.box("dark", (0.0, -0.015, s * 0.45 - 0.01), (0.18, 0.015, s * 0.45 + 0.01))
for p in ((-9.4, 5.0), (9.4, 4.0), (-8.0, 7.0), (7.8, 2.4), (-3.2, 9.6)):
    tree(m, p[0], p[1], 2.2, 1.0)
for sx in (-1, 1):
    bench(m, sx * 5.0, 4.2, math.pi / 2)
for k in range(6):
    a = math.radians(30 + 60 * k)
    lamp(m, math.cos(a) * 9.8, math.sin(a) * 9.8)
if STYLE != "euro":
    forecourt(m, 9.4)
m.finish(out)
