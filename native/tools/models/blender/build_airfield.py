"""The Airfield, modelled in Blender.   blender -b -P build_airfield.py -- <out.glb>

Layout fixed by the game (air_operations.gd): the runway runs along z at x = -3.2 (4 m wide with shoulders), a taxiway joins it to
an apron at x 3.2 .. 9.6 whose four parking slots are at x = 5.6, z = -7.2 / -2.4 / 2.4 / 7.2; the slab top is y 0.1.
Runway with threshold bars, numbers, aiming points, centreline, edge lights green-white-red and PAPI; apron with taxi lines and
tie-downs; a vaulted hangar with open lit doors; a control tower with a glass cab; an operations building; a fuel farm; a fire
station with a crash tender; ground-support vehicles; a windsock, ILS antenna, approach lights and a fence. Front is +z.
"""
import math
import os
import sys
import random

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, P, hexc
from bl_parts import truck, fan, fence_poly, slats, radome, lattice
from bl_civic import lamp, flagpole, tree
from bl_dress import *
from bl_plant import gate_house, storage_tank, bullet, shed, air_unit, vent, pallets, ladder, rail
from bl_plant import bund

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "airfield.glb"
m = Model("airfield")
rng = random.Random(151)
CONC, CLAD, METAL, DARK, GLASS = "wall_concrete", "cladding", "metal", "steel_dark", "glass"
RX = -3.2
TEAL = hexc("2f6f7e")
LINE = hexc("f0eee4")
YEL = hexc("e8c020")

slab = [(math.cos(math.radians(30 + 60 * k)) * 12.3, math.sin(math.radians(30 + 60 * k)) * 12.3) for k in range(6)]
m.polygon(CONC, slab, -1.6, 1.7)
m.box("turf", (-9.4, 0.1, -9.6), (9.4, 0.14, 9.6), tint=hexc("8a9a60"))
m.box("gravel", (3.0, 0.14, -9.0), (9.8, 0.15, 9.0), tint=(1.0, 1.0, 1.0))


def paint(x0, z0, x1, z1, y=0.16, tint=LINE, h=0.012):
    m.box("paint", (x0, y, z0), (x1, y + h, z1), tint=tint)


# ------------------------------------------------------------------ the runway
m.box("asphalt", (RX - 2.0, 0.1, -10.2), (RX + 2.0, 0.17, 10.2))
for side in (-1, 1):
    m.box(CONC, (RX + side * 2.0 - (0.35 if side > 0 else 0.0), 0.1, -10.2), (RX + side * 2.0 + (0.35 if side < 0 else 0.0), 0.172, 10.2), tint=(1.25, 1.25, 1.25))
    paint(RX + side * 1.8 - 0.04, -9.9, RX + side * 1.8 + 0.04, 9.9)
for z in range(-8, 8, 2):                                                      # the centreline dashes
    paint(RX - 0.06, z + 0.2, RX + 0.06, z + 1.2)
for end in (-1, 1):
    for k in range(5):                                                         # the threshold bars
        x = RX - 1.5 + k * 0.75
        paint(x, end * 9.4 - 0.5, x + 0.35, end * 9.4 + 0.5)
    for k in range(2):                                                         # the touchdown marks
        for sx in (-0.8, 0.8):
            paint(RX + sx - 0.18, end * (6.6 - k * 1.2) - 0.35, RX + sx + 0.18, end * (6.6 - k * 1.2) + 0.35)
    paint(RX - 0.5, end * 4.2 - 0.5, RX - 0.3, end * 4.2 + 0.5)                # the aiming points
    paint(RX + 0.3, end * 4.2 - 0.5, RX + 0.5, end * 4.2 + 0.5)
for z, w in ((-8.6, "09"), (8.6, "27")):                                       # runway numbers as painted bars
    for q in range(2):
        xx = RX - 0.5 + q * 0.7
        paint(xx, z - 0.35, xx + 0.1, z + 0.35)
        paint(xx, z - 0.35, xx + 0.4, z - 0.25)
        paint(xx + 0.3, z - 0.35, xx + 0.4, z + 0.35)
        paint(xx, z + 0.25, xx + 0.4, z + 0.35)
for i in range(11):                                                            # edge lights: green at the near end, red at the far
    z = -9.5 + i * 1.9
    for side in (-1, 1):
        role = "glow_green" if z < -7.0 else ("glow_red" if z > 7.0 else "glow_warm")
        m.cyl(role, (RX + side * 2.45, 0.1, z), 0.07, 0.2, 8)
for i in range(4):                                                             # PAPI lights beside the near threshold
    m.box("glow_red" if i < 2 else "glow_warm", (RX - 3.4 - i * 0.55, 0.1, -6.0), (RX - 3.0 - i * 0.55, 0.45, -5.6))
for i in range(8):                                                             # the approach light bar
    m.cyl("glow_warm", (RX - 1.8 + i * 0.5, 0.1, -10.6), 0.07, 0.15, 8)

# ------------------------------------------------------------------ taxiway and apron with slots and tie-downs
m.box("asphalt", (RX + 2.0, 0.1, -1.4), (3.2, 0.16, 1.4), tint=(1.1, 1.1, 1.1))
paint(RX + 2.0, -0.04, 3.2, 0.04, tint=YEL)
for side in (-1, 1):
    paint(RX + 2.0, side * 1.3 - 0.03, 3.2, side * 1.3 + 0.03, tint=YEL)
m.box(CONC, (3.2, 0.1, -8.6), (9.6, 0.16, 8.6), tint=(1.3, 1.3, 1.3))
for k in range(9):                                                             # slab joints
    m.box("dark", (3.2, 0.16, -8.4 + k * 2.1), (9.6, 0.162, -8.38 + k * 2.1), tint=(0.5, 0.5, 0.5))
for sz in (-7.2, -2.4, 2.4, 7.2):
    for side in (-1, 1):
        paint(4.0, sz + side * 1.9 - 0.05, 8.0, sz + side * 1.9 + 0.05, y=0.165, tint=YEL)
    paint(7.95, sz - 1.9, 8.05, sz + 1.9, y=0.165, tint=YEL)
    paint(3.2, sz - 0.05, 4.0, sz + 0.05, y=0.165, tint=YEL)
    for side in (-1, 1):
        m.tube(METAL, (5.6 - 0.2, 0.165, sz + side * 1.2), 0.1, 0.07, 0.02, 10)
# ------------------------------------------------------------------ the hangar, left of the runway's far side: x -8.2, z -4
HX, HZ, HW, HL = -8.2, -4.0, 2.3, 3.7
m.box(CONC, (HX - HW - 2.2, 0.1, HZ + HL), (HX + HW + 2.4, 0.16, HZ + HL + 3.8), bevel=0.01, seg=1, tint=(1.3, 1.3, 1.3))
m.cut_box(CLAD, (HX - HW, 0.1, HZ - HL), (HX + HW, 2.6, HZ + HL), [[(HX - 1.9, 0.0, HZ + HL + 0.2), (HX + 1.9, 0.0, HZ + HL + 0.2), (HX - 1.9, 3.3, HZ + HL + 0.2), (HX + 1.9, 3.3, HZ + HL + 0.2),
                                                                  (HX - 1.9, 0.0, HZ + HL - 0.6), (HX + 1.9, 0.0, HZ + HL - 0.6), (HX - 1.9, 3.3, HZ + HL - 0.6), (HX + 1.9, 3.3, HZ + HL - 0.6)]], bevel=0.02, seg=1, tint=(1.1, 1.1, 1.1))
seam_vault(m, HX, HZ - HL - 0.15, HZ + HL + 0.15, HW + 0.08, 2.6, 1.75, 0.5, tint=(0.92, 0.95, 0.92))
vault_end(m, HX, HZ + HL - 0.05, HW, 2.6, 1.7)
vault_end(m, HX, HZ - HL + 0.05, HW, 2.6, 1.7)
for k in range(4):                                                             # side windows, buttress posts
    for sx in (-1, 1):
        z = HZ - HL + 0.9 + k * 1.85
        m.box("dark", (HX + sx * HW - 0.02, 1.1, z - 0.5), (HX + sx * HW + 0.02, 2.0, z + 0.5))
        m.box(GLASS, (HX + sx * HW - 0.035, 1.15, z - 0.46), (HX + sx * HW + 0.035, 1.95, z + 0.46))
        m.hull(CONC, [(HX + sx * (HW + d), y, z + 0.92 + w) for w in (-0.12, 0.12) for d, y in ((0, 0.0), (0.45, 0.0), (0, 2.5), (0.1, 2.5))])
m.box("dark", (HX - 1.9, 0.1, HZ + HL - 0.65), (HX + 1.9, 3.3, HZ + HL - 0.6))
m.box("glow_warm", (HX - 1.7, 3.0, HZ + HL - 0.7), (HX + 1.7, 3.08, HZ + HL - 0.1))
for k in range(3):
    m.box("glow_warm", (HX - 1.3 + k * 1.1, 2.6, HZ + HL), (HX - 0.9 + k * 1.1, 2.7, HZ + HL + 0.05))
for sx in (-1, 1):
    m.box(METAL, (HX + sx * 2.1 - 0.08, 0.1, HZ + HL + 0.0), (HX + sx * 2.1 + 0.08, 3.3, HZ + HL + 0.1), bevel=0.01, seg=1)
m.box("hazard", (HX - 2.2, 3.3, HZ + HL), (HX + 2.2, 3.45, HZ + HL + 0.2))
for k in range(3):
    vent(m, HX, 4.3, HZ - 2.2 + k * 2.2, 0.35, 0.16)
m.pipe(METAL, (HX - 1.6, 0.1, HZ + HL + 3.0), (HX - 1.6, 5.2, HZ + HL + 3.0), 0.04, 6)
m.box("banner", (HX - 1.58, 4.0, HZ + HL + 3.0), (HX - 1.56, 5.1, HZ + HL + 4.0))

# ------------------------------------------------------------------ the control tower
TX, TZ = -8.2, 5.5
control_cab(m, TX, TZ, 6.6, 1.35, 0.9)
# ------------------------------------------------------------------ the operations building and a fire station with a crash tender
m.box(CONC, (-0.7, 0.02, 4.3), (3.1, 0.35, 8.5), bevel=0.02, seg=1)
m.box("plaster", (-0.6, 0.35, 4.4), (3.0, 4.2, 8.4), bevel=0.03, seg=1, tint=(0.92, 0.92, 0.90))
for fl in range(2):                                                            # ribbon windows between posts, all the way round
    y = 0.95 + fl * 1.75
    for z, s in ((4.4, -1), (8.4, 1)):
        m.box("dark", (-0.4, y, z - 0.03), (2.8, y + 1.0, z + 0.03))
        m.box(GLASS, (-0.4, y + 0.03, z - 0.045), (2.8, y + 0.97, z + 0.045))
        for k in range(6):
            m.box(METAL, (-0.42 + k * 0.64, y, z - 0.07), (-0.36 + k * 0.64, y + 1.0, z + 0.07))
        m.box(CONC, (-0.5, y - 0.1, z - 0.12), (2.9, y, z + 0.12), bevel=0.01, seg=1)
        m.box(CONC, (-0.5, y + 1.0, z - 0.2), (2.9, y + 1.07, z + 0.2), bevel=0.01, seg=1)
    for x in (-0.6, 3.0):
        for k in range(3):
            z = 5.1 + k * 1.3
            m.box("dark", (x - 0.03, y, z - 0.45), (x + 0.03, y + 1.0, z + 0.45))
            m.box(GLASS, (x - 0.045, y + 0.03, z - 0.42), (x + 0.045, y + 0.97, z + 0.42))
deck(m, -0.7, 3.1, 4.3, 8.5, 4.2, rng, units=2, vents=2)
corners(m, -0.6, 3.0, 4.4, 8.4, 0.3, 4.0)
split_ac(m, 3.02, 2.4, 7.1, math.pi / 2)
m.box(CONC, (-0.2, 2.42, 3.4), (2.6, 2.54, 4.4), bevel=0.02, seg=1)
for px in (-0.05, 2.45):
    m.pipe(METAL, (px, 0.05, 3.5), (px, 2.42, 3.5), 0.05, 8)
m.pipe(METAL, (3.6, 0.1, 3.4), (3.6, 5.6, 3.4), 0.04, 6)
m.box("banner", (3.62, 4.4, 3.4), (3.64, 5.5, 4.4))
shed(m, -9.4, -5.6, 7.2, 9.6, 3.0, wall=hexc("c9c4b4"), roof=hexc("8a5148"), rise=0.8, door=-6.7)
m.pipe(METAL, (-9.0, 3.2, 7.6), (-9.0, 5.0, 7.6), 0.03, 5)
# ------------------------------------------------------------------ the fuel farm, behind the apron on the far side
m.box(CONC, (-1.0, 0.1, -9.0), (2.6, 0.5, -3.8), bevel=0.03, seg=1, tint=(1.25, 1.25, 1.25))
for i in range(2):
    storage_tank(m, 1.0, -7.6 + i * 2.6, 0.95, 1.9, stair=1.2 + i, y0=0.4)
m.box(CLAD, (-0.7, 0.5, -4.3), (0.7, 1.7, -3.9), bevel=0.03, seg=1)
m.pipe("paint", (-0.45, 0.8, -7.4), (-0.45, 0.8, -4.3), 0.08, 10, tint=hexc("c83a2e"))
bund(m, -1.0, 2.6, -9.0, -3.7, 0.7)
pallets(m, -0.4, -2.9, rng, 3)
truck(m, 3.9, -8.4, yaw=math.pi / 2, canvas=False, bed=3.0, body=hexc("e8ecee"))                                # a bowser

# ------------------------------------------------------------------ ground support on the apron: a tug, steps, a generator cart
with m.frame((9.2, 0, 0.0), yaw=math.pi / 2):
    m.box("paint", (-0.5, 0.3, -0.7), (0.5, 0.9, 0.7), bevel=0.06, seg=2, tint=hexc("e0b020"))
    m.box(GLASS, (-0.4, 0.9, -0.3), (0.4, 1.4, 0.3), bevel=0.03, seg=1)
    for sx in (-1, 1):
        m.pipe("dark", (sx * 0.45, 0.3, -0.45), (sx * 0.6, 0.3, -0.45), 0.3, 10)
        m.pipe("dark", (sx * 0.45, 0.3, 0.45), (sx * 0.6, 0.3, 0.45), 0.3, 10)
with m.frame((9.2, 0, 4.8), yaw=-0.3):
    for k in range(5):
        m.box(METAL, (-0.5, 0.2 + k * 0.28, -0.5 + k * 0.2), (0.5, 0.26 + k * 0.28, 0.0 + k * 0.2 + 0.5), bevel=0.01, seg=1)
    m.box("paint", (-0.55, 0.2, -0.6), (-0.5, 1.7, 1.0), tint=hexc("e0b020"))
    m.box("paint", (0.5, 0.2, -0.6), (0.55, 1.7, 1.0), tint=hexc("e0b020"))
m.box("paint", (9.3, 0.16, -5.4), (9.9, 1.0, -4.6), bevel=0.04, seg=1, tint=hexc("5d6a4a"))
m.cyl(METAL, (9.6, 1.0, -5.0), 0.12, 0.3, 8)

# ------------------------------------------------------------------ windsock, ILS antenna, lighting masts, fence
m.pipe(METAL, (1.2, 0.1, 9.6), (1.2, 4.0, 9.6), 0.05, 8)
for k in range(4):
    m.pipe("paint", (1.2 + k * 0.5, 4.0 - k * 0.04, 9.6), (1.2 + (k + 1) * 0.5, 3.96 - k * 0.04, 9.6), 0.26 - k * 0.04, 10, tint=hexc("f08030") if k % 2 == 0 else hexc("f0eee4"), r2=0.22 - k * 0.04)
lattice(m, RX - 0.0, 9.9, 3.4, 0.5, 0.1, 0.03)
for k in range(5):                                                                                               # a localizer array
    m.box(METAL, (RX - 1.4 + k * 0.7, 3.3, 9.85), (RX - 1.3 + k * 0.7, 3.5, 9.95))
m.box(DARK, (RX - 1.6, 3.2, 9.8), (RX + 1.6, 3.28, 10.0), bevel=0.01, seg=1)
for p, a in (((9.4, 3.0), -1.6), ((9.4, -4.0), -1.6), ((-6.4, 1.6), 1.6)):
    floodlight(m, p[0], p[1], 6.0, a)
fence_poly(m, 11.4, gate=(-1.6, 1.6), hazard_every=6, h=1.5)
for sz in (-7.2, -2.4, 2.4, 7.2):                                              # jet blast deflectors behind the stands
    m.hull(METAL, [(x, y, sz + w) for w in (-1.5, 1.5) for x, y in ((9.0, 0.12), (9.06, 0.12), (9.5, 1.25), (9.55, 1.25))], tint=(1.0, 0.98, 0.94))
    for w in (-1.3, 0.0, 1.3):
        m.pipe(DARK, (9.9, 0.1, sz + w), (9.5, 1.15, sz + w), 0.04, 5)
m.finish(out)
