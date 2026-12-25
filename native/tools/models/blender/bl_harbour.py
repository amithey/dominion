"""Quay parts shared by the Port and the Shipyard: the quay itself with fenders and bollards, rails, mast lights, a harbour
tower, yard tractors. Game coordinates; the quay top is y 0.43 and its water edge z 9.6."""
import math
from bl_kit import hexc

CONC, CLAD, METAL, DARK, GLASS = "wall_concrete", "cladding", "metal", "steel_dark", "glass"
Q = 0.43


def beam(m, a, b, w, role=METAL, tint=(1, 1, 1)):
    m.pipe(role, a, b, w, 4, tint=tint)


def quay(m, paved):
    """A deep concrete slab, a paved or asphalt yard, a coping, rubber fenders on chains, mushroom bollards, rings and drains."""
    m.box(CONC, (-8.2, -1.6, -8.6), (8.2, 0.4, 9.6), bevel=0.05, seg=2)
    m.box("pavers" if paved else "asphalt", (-8.0, 0.4, -8.4), (8.0, Q, 9.4))
    m.box(CONC, (-8.2, 0.4, 9.3), (8.2, 0.5, 9.6), bevel=0.02, seg=1)                     # the coping
    m.box("hazard", (-8.0, Q, 8.7), (8.0, Q + 0.012, 8.85))
    for i in range(11):
        fx = -7.5 + i * 1.5
        m.cyl("dark", (fx, -0.6, 9.78), 0.22, 0.95, 12)                                   # a rubber fender
        m.tube("dark", (fx, -0.1, 9.78), 0.24, 0.2, 0.06, 12)
        m.pipe(METAL, (fx, 0.35, 9.6), (fx, 0.3, 9.72), 0.015, 4)
    for i in range(8):
        bx = -7.0 + i * 2.0
        m.lathe("metal", (bx, Q, 9.15), [(0.0, 0.0), (0.2, 0.0), (0.2, 0.22), (0.3, 0.3), (0.3, 0.44), (0.0, 0.44)], 12)   # a mushroom bollard
        m.tube(METAL, (bx + 0.5, Q, 8.8), 0.1, 0.07, 0.02, 10)                              # a mooring ring
    for gx in (-6.0, -2.0, 2.0, 6.0):                                                       # drain grates
        m.box("dark", (gx - 0.5, Q, 7.9), (gx + 0.5, Q + 0.015, 8.1))
        for k in range(6):
            m.box(METAL, (gx - 0.45 + k * 0.18, Q + 0.015, 7.9), (gx - 0.42 + k * 0.18, Q + 0.025, 8.1))


def tower(m, x, z):
    """The harbour master's tower: a shaft, a glass cab with its gallery, aerials, a flag."""
    from bl_dress import control_cab
    control_cab(m, x, z, 6.2, 1.05, 0.72, Q)
    m.pipe(METAL, (x + 1.2, 6.2, z + 0.8), (x + 1.2, 9.6, z + 0.8), 0.03, 5)
    m.box("banner", (x + 1.22, 8.4, z + 0.8), (x + 1.24, 9.5, z + 1.8))


def mast_lights(m, pts, h=7.0):
    for p in pts:
        m.pipe(METAL, (p[0], Q, p[1]), (p[0], h, p[1]), 0.07, 8)
        m.box(DARK, (p[0] - 0.7, h, p[1] - 0.18), (p[0] + 0.7, h + 0.1, p[1] + 0.18), bevel=0.02, seg=1)
        for k in range(3):
            m.box("glow_warm", (p[0] - 0.6 + k * 0.45, h - 0.04, p[1] - 0.15), (p[0] - 0.3 + k * 0.45, h, p[1] + 0.15))


def tractor(m, x, z, yaw):
    """A skeletal trailer left on the quay, its landing legs down."""
    with m.frame((x, Q, z), yaw=yaw):
        for sx in (-0.42, 0.42):
            m.box(DARK, (sx - 0.06, 0.62, -4.4), (sx + 0.06, 0.8, 0.2))
        for k in range(5):
            m.box(DARK, (-0.95, 0.66, -4.3 + k * 1.05), (0.95, 0.76, -4.16 + k * 1.05))
        for sx in (-1, 1):
            for wz in (-3.9, -3.0):
                m.pipe("dark", (sx * 0.7, 0.38, wz), (sx * 1.0, 0.38, wz), 0.38, 14)
            m.pipe(METAL, (sx * 0.5, 0.0, -0.4), (sx * 0.5, 0.65, -0.4), 0.05, 6)
