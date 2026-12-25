"""The Command Centre (command bunker), modelled in Blender.   blender -b -P build_command_center.py -- <out.glb>

A hardened headquarters: a low reinforced-concrete operations block half buried under an earth berm, with a stepped blast-door
entrance and a lit slit window band, a roof of antennas, a satellite dish, a radar mast and ventilation hoods, a communications
trailer, generators and fuel tanks behind a blast wall, a vehicle shelter with command vehicles, a helicopter pad, an armoured
gate with a guard bunker and sandbag posts, razor wire and a double fence. Front is +z.
"""
import math
import os
import sys
import random

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, P, hexc
from bl_parts import truck, fan, dish, radome, lattice, fence_poly, slats, watch_tower, hazard_ring
from bl_civic import lamp, flagpole
from bl_dress import *
from bl_parts import container
from bl_plant import gate_house, storage_tank, bullet, shed, air_unit, vent, pallets, ladder, rail

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "command_center.glb"
m = Model("command_center")
rng = random.Random(111)
CONC, CLAD, METAL, DARK, GLASS = "wall_concrete", "cladding", "metal", "steel_dark", "glass"
OLIVE = hexc("55633f")
GREEN = hexc("5a8a46")


def bag_row(x0, x1, z, courses=3):
    n = int((x1 - x0) / 0.42)
    for c in range(courses):
        off = 0.0 if c % 2 == 0 else 0.2
        for k in range(n - (c % 2)):
            x = x0 + 0.2 + off + k * 0.42
            t = rng.choice([(1.0, 0.95, 0.8), (0.92, 0.88, 0.72), (1.05, 1.0, 0.85)])
            m.box("sandbag", (x - 0.2, 0.15 + c * 0.2, z - 0.15), (x + 0.2, 0.15 + c * 0.2 + 0.2, z + 0.15), bevel=0.06, seg=2, yaw=rng.uniform(-0.05, 0.05), tint=t)


# ------------------------------------------------------------------ the ground
slab = [(math.cos(math.radians(30 + 60 * k)) * 12.3, math.sin(math.radians(30 + 60 * k)) * 12.3) for k in range(6)]
m.polygon(CONC, slab, -1.6, 1.7)
m.box("gravel", (-9.4, 0.1, -9.2), (9.4, 0.15, 8.2))
m.box("asphalt", (-2.2, 0.15, -1.5), (2.2, 0.16, 9.4))
m.box("asphalt", (-9.0, 0.15, 1.5), (9.0, 0.16, 3.6))
for k in range(8):
    m.box(CONC, (-0.05, 0.165, 4.4 + k * 0.6), (0.05, 0.17, 4.7 + k * 0.6), tint=(1.8, 1.8, 1.7))

# ------------------------------------------------------------------ the operations block: x +-5.4, z -8.8 .. -2.4, 4 high
X, Z0, Z1, H = 5.4, -8.8, -2.4, 4.0
m.box(CONC, (-X - 0.2, 0.1, Z0 - 0.2), (X + 0.2, 0.7, Z1 + 0.2), bevel=0.04, seg=1)
m.box(CONC, (-X, 0.7, Z0), (X, H, Z1), bevel=0.05, seg=1, tint=(0.82, 0.82, 0.86))
for k in range(9):                                                                          # formwork seams and tie holes
    m.box("dark", (-X, 1.0 + k * 0.33, Z1 - 0.005), (X, 1.012 + k * 0.33, Z1 + 0.012), tint=(0.5, 0.5, 0.5))
for k in range(9):
    for r_ in range(3):
        m.cyl("dark", (-X + 0.7 + k * 1.15, 1.2 + r_ * 0.9, Z1 - 0.002), 0.03, 0.03, 6)
m.box(CONC, (-X - 0.3, H, Z0 - 0.3), (X + 0.3, H + 0.45, Z1 + 0.3), bevel=0.06, seg=2)                 # a heavy roof slab
m.box(CONC, (-X - 0.1, H + 0.45, Z0 - 0.1), (X + 0.1, H + 0.7, Z1 + 0.1), bevel=0.04, seg=1, tint=(0.9, 0.9, 0.92))
deck(m, -X - 0.1, X + 0.1, Z0 - 0.1, Z1 + 0.1, H + 0.68, rng, units=0, vents=4, hatch=True, par=0.3)
for sx in (-1, 1):                                                                          # ribs that carry the slab, and earth on its back edge
    for k in range(3):
        m.hull(CONC, [(sx * (3.0 + k * 1.05) + d, y, z) for d in (-0.16, 0.16) for y, z in ((0.7, Z1), (0.7, Z1 + 0.55), (H, Z1), (H, Z1 + 0.22))], tint=(0.92, 0.92, 0.94))
netting(m, 0.9, 5.0, -8.6, -5.9, H + 2.6, 4.0, 0.4)
for k in range(9):                                                                          # the lit slit band
    m.box("dark", (-X + 0.5 + k * 1.1, 3.0, Z1 - 0.01), (-X + 1.4 + k * 1.1, 3.4, Z1 + 0.05))
    m.box("glow_cyan", (-X + 0.55 + k * 1.1, 3.05, Z1 + 0.03), (-X + 1.35 + k * 1.1, 3.35, Z1 + 0.07), tint=(0.6, 0.8, 0.9))
# side and rear earth berms
bank(m, -X - 3.6, -X + 0.1, -9.6, -1.6, 3.4, 1.0, '-x')
bank(m, X - 0.1, X + 3.6, -9.6, -1.6, 3.4, 2.0, '+x')
bank(m, -X - 2.2, X + 2.2, -10.6, Z0 + 0.1, 3.4, 3.0, '-z')
# ------------------------------------------------------------------ the stepped blast-door entrance
EX = 0.0
m.box(CONC, (EX - 2.3, 0.1, Z1), (EX + 2.3, 3.4, Z1 + 1.2), bevel=0.05, seg=1, tint=(1.0, 1.0, 1.04))
m.box("dark", (EX - 1.4, 0.1, Z1 + 0.5), (EX + 1.4, 2.8, Z1 + 1.22))
m.box(DARK, (EX - 1.3, 0.12, Z1 + 0.9), (EX - 0.03, 2.6, Z1 + 1.1), bevel=0.04, seg=1)               # two heavy leaves
m.box(DARK, (EX + 0.03, 0.12, Z1 + 0.9), (EX + 1.3, 2.6, Z1 + 1.1), bevel=0.04, seg=1)
for sx in (-1, 1):
    for y in (0.6, 1.4, 2.2):
        m.box(METAL, (EX + sx * 0.65 - 0.5, y, Z1 + 1.1), (EX + sx * 0.65 + 0.5, y + 0.07, Z1 + 1.14), bevel=0.01, seg=1)
    m.cyl(METAL, (EX + sx * 0.18, 1.3, Z1 + 1.1), 0.12, 0.05, 10)
m.box("hazard", (EX - 1.3, 2.7, Z1 + 1.1), (EX + 1.3, 2.85, Z1 + 1.15))
m.box("glow_warm", (EX - 0.25, 3.0, Z1 + 1.1), (EX + 0.25, 3.12, Z1 + 1.3))
m.box("paint", (EX - 0.6, 3.5, Z1 + 0.02), (EX + 0.6, 3.9, Z1 + 0.06), tint=hexc("f0eee4"))
for sx in (-1, 1):
    m.box(CONC, (EX + sx * 2.5 - 0.5, 0.1, Z1 + 0.0), (EX + sx * 2.5 + 0.5, 1.6, Z1 + 2.8), bevel=0.04, seg=1)   # blast walls either side of the approach
steps_z = Z1 + 1.2
for k in range(3):
    m.box(CONC, (EX - 1.6 - k * 0.1, 0.1, steps_z + k * 0.35), (EX + 1.6 + k * 0.1, 0.1 + 0.2 * (3 - k), steps_z + (k + 1) * 0.35), bevel=0.02, seg=1)

# ------------------------------------------------------------------ the roof: antennas, a dish, a radar mast, hoods
RY = H + 0.74
dish(m, (-3.4, RY, -5.5), 1.0, 0.6, 0.9)
radome(m, (4.2, RY, -4.4), 0.8)
lattice(m, 0.0, -6.8, 9.0, 0.9, RY, 0.04)
for y, w in ((RY + 3.0, 1.6), (RY + 5.0, 1.2), (RY + 7.0, 0.8)):
    m.pipe(METAL, (-w, y, -6.8), (w, y, -6.8), 0.03, 4)
m.pipe(METAL, (0.0, RY + 9.0, -6.8), (0.0, RY + 11.0, -6.8), 0.03, 5, r2=0.012)
m.cyl("glow_red", (0.0, RY + 11.0, -6.8), 0.08, 0.18, 8)
for gx, gz in ((-3.0, -4.2), (3.0, -4.2), (0.0, -9.0)):
    m.wire(METAL, [(0.0, RY + 8.0, -6.8), (gx, RY, gz)], 0.008, 4)
for k in range(4):                                                                          # whip antennas
    m.pipe(METAL, (-1.5 + k * 0.4, RY, -4.4), (-1.5 + k * 0.4, RY + 2.0 + 0.5 * (k % 2), -4.4), 0.012, 4)
for k in range(3):                                                                          # ventilation hoods
    m.box(CONC, (-4.4 + k * 1.2, RY, -3.4), (-3.5 + k * 1.2, RY + 0.9, -2.8), bevel=0.04, seg=1)
    m.box("dark", (-4.3 + k * 1.2, RY + 0.2, -2.82), (-3.6 + k * 1.2, RY + 0.7, -2.78))
    m.box(DARK, (-4.5 + k * 1.2, RY + 0.9, -3.5), (-3.4 + k * 1.2, RY + 1.0, -2.7), bevel=0.02, seg=1)
for k in range(2):
    air_unit(m, 1.4 + k * 1.5, RY, -3.2, 1.2, 0.8, 0.8)
# ------------------------------------------------------------------ behind a blast wall: generators and tanks (left), a vehicle shelter (right)
hesco(m, -9.0, 3.9, 6, rng=rng)
for i in range(2):
    container(m, -7.7 + i * 2.8, 5.6, 0.0, OLIVE, 2.4, 1.5, 1.9)
    m.pipe(DARK, (-7.2 + i * 2.8, 2.0, 5.3), (-7.2 + i * 2.8, 3.2, 5.3), 0.09, 8)
    m.cyl(DARK, (-7.2 + i * 2.8, 3.2, 5.3), 0.15, 0.07, 8)
for i in range(2):
    m.pipe("paint", (-7.2, 0.65, 6.7 + i * 0.8), (-5.0, 0.65, 6.7 + i * 0.8), 0.45, 18, tint=OLIVE)
netting(m, 4.8, 9.0, 4.4, 7.4, 3.2, 9.0)
pallets(m, 5.6, 5.4, rng, 3)
pallets(m, 6.2, 6.6, rng, 2)
# ------------------------------------------------------------------ the guard bunker, sandbag posts, gate, razor wire, fence
gate_house(m, 3.4, 8.2)
bag_row(-5.2, -1.4, 6.9)
barriers(m, -5.6, 8.4, 2, 0.12)
hesco(m, 5.6, 1.6, 4, rng=rng)
watch_tower(m, 8.4, -6.0, 5.2)
watch_tower(m, -8.4, -6.0, 5.2)
for p, a in (((-9.0, 2.5), 0.8), ((9.0, 2.5), -0.8), ((-3.2, 8.8), 3.1), ((0.0, -9.6), 0.0)):
    floodlight(m, p[0], p[1], 5.4, a)
fence_poly(m, 10.4, gate=(-2.4, 2.4), hazard_every=5, h=1.7)
fence_poly(m, 11.5, gate=(-2.4, 2.4), hazard_every=0, h=2.0)
flagpole(m, -2.0, 7.4, 8.0)
m.finish(out)
