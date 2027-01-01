"""The foot soldiers and the workers, modelled and animated in Blender.   blender -b -P build_infantry.py -- <out_dir> [kind ...]

One humanoid rig (bl_rig.py), ten people built on it: rifleman, sniper, commando, rocket (RPG), atgm, manpads, medic, worker, fpv (drone
operator) and scout. Each is one skinned mesh in a few roles (uniform, pants, gear, boot, glove, skin, metal, wood, banner = the nation's
colour on the shoulder patches, hivis, red, glass...) that the game dresses per nation, and its baked clips: idle_gun, run_gun, idle_shoot,
death, interact, walk_gun, run_low, idle_scan, get_down, prone_shoot, thrown, death_front and death_side. Metres, facing +z, standing on y 0, 1.85 m tall; the game scales them to its own readable size.

The soldiers hold their weapon in both hands in every clip: the hands are solved onto the grips of the weapon bone, which swings between
the low ready (moving, idle) and the shoulder (firing).
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import bmesh
from mathutils import Vector, Matrix, Quaternion
from bl_kit import P, hexc
from bl_rig import Rig, BONES, ORDER, gdir

out_dir = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
kinds_wanted = sys.argv[sys.argv.index("--") + 2:] if "--" in sys.argv else []
os.makedirs(out_dir, exist_ok=True)
W = BONES["weapon"][1]                        # the weapon bone's head: where the stock meets the shoulder
FPS = 30


def rx(deg):
    """A rotation about the left-right axis: positive tips the top (and a muzzle) forward/down, the front of the body toward the ground."""
    return Quaternion((1, 0, 0), math.radians(deg))


def rz(deg):
    return Quaternion((0, 0, 1), math.radians(deg))


def ry(deg):
    return Quaternion((0, 1, 0), math.radians(deg))


def sphere(m, role, c, r, tint=(1, 1, 1), sy=1.0):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r)
    for v in bm.verts:
        v.co.z *= sy
    m.add(role, bm, Matrix.Translation(P(*c)), tint)
    bm.free()


def limb(m, role, a, b, r0, r1=None, tint=(1, 1, 1)):
    m.pipe(role, a, b, r0, 8, tint=tint, r2=r1 if r1 is not None else r0 * 0.88)


# ------------------------------------------------------------------ the body
SKIN = (1.0, 1.0, 1.0)


def ellipsoid(m, role, c, rx_, ry_, rz_, tint=(1, 1, 1), seg=2):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=seg, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * rx_, v.co.y * rz_, v.co.z * ry_))      # game x, z(front) = blender -y, y = blender z
    m.add(role, bm, Matrix.Translation(P(*c)), tint)
    bm.free()


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def torso_weights(p):
    """The trunk bends between the hips, the small of the back and the chest."""
    y = p[1]
    up = smooth(1.0, 1.12, y)
    top = smooth(1.24, 1.38, y)
    return {"hips": 1.0 - up, "spine": up * (1.0 - top), "chest": up * top}


def arm_weights(side):
    def f(p):
        elbow = smooth(1.225, 1.135, p[1])
        cap = smooth(1.42, 1.5, p[1]) * 0.45
        return {"upperarm_" + side: (1.0 - elbow) * (1.0 - cap), "chest": (1.0 - elbow) * cap, "forearm_" + side: elbow}
    return f


def leg_weights(side):
    def f(p):
        knee = smooth(0.585, 0.475, p[1])
        hip = smooth(0.88, 0.99, p[1]) * 0.6
        return {"thigh_" + side: (1.0 - knee) * (1.0 - hip), "hips": (1.0 - knee) * hip, "shin_" + side: knee}
    return f


HEAD_DROP = -0.038                    # the head sits down into the collar, as under a helmet and body armour


def body(m, kind):
    """A man in field dress: loose cloth lofted over the limbs and skinned smoothly over the joints, armour and pouches strapped on."""
    k = KIND[kind]
    uni = k.get("uniform", "uniform")
    pants = k.get("pants", "pants")
    vest = k.get("vest", True)
    soldier = kind != "worker"
    # The trunk: the smock hangs a little over the belt.
    m.sleeve(uni, [(0, 0.93, 0, 0.172, 0.122), (0, 0.985, 0, 0.183, 0.132), (0, 1.04, 0, 0.172, 0.122), (0, 1.12, 0, 0.17, 0.117),
                   (0, 1.21, 0, 0.18, 0.12), (0, 1.3, 0, 0.193, 0.125), (0, 1.385, 0, 0.2, 0.126), (0, 1.45, -0.004, 0.196, 0.118),
                   (0, 1.5, -0.008, 0.158, 0.1), (0, 1.545, -0.008, 0.1, 0.082), (0, 1.58, -0.002, 0.078, 0.076)],
             torso_weights, 18, 0.009, 13.0, power=2.35)
    m.sleeve(pants, [(0, 0.85, 0, 0.12, 0.095), (0, 0.9, 0, 0.17, 0.118), (0, 0.97, 0, 0.17, 0.118)], lambda p: {"hips": 1.0}, 16, 0.004)
    m.bone = "hips"
    m.sleeve("gear", [(0, 1.0, 0, 0.184, 0.134), (0, 1.045, 0, 0.18, 0.13)], lambda p: {"hips": 1.0}, 18, power=2.35)    # the belt
    m.box("metal", (-0.022, 1.004, 0.13), (0.022, 1.042, 0.139), bevel=0.004, seg=1)
    if soldier:
        for sx, z in ((-0.15, 0.085), (0.15, 0.085), (0.175, -0.05), (-0.09, -0.13), (0.06, -0.13)):
            m.box("gear", (sx - 0.042, 0.915, z - 0.035), (sx + 0.042, 1.025, z + 0.035), bevel=0.014, seg=1, tint=(0.86, 0.86, 0.86))   # belt pouches
        m.box("dark", (-0.215, 0.87, -0.03), (-0.17, 1.02, 0.05), bevel=0.01, seg=1)                     # the holster
    m.bone = "chest"
    if vest:
        vr = k.get("vest_role", "gear")
        V = lambda p: {"spine": 1.0 - smooth(1.22, 1.32, p[1]), "chest": smooth(1.22, 1.32, p[1])}
        m.sleeve(vr, [(0, 1.15, 0.006, 0.197, 0.15), (0, 1.18, 0.006, 0.208, 0.16), (0, 1.32, 0.004, 0.214, 0.163), (0, 1.4, 0.002, 0.19, 0.16),
                      (0, 1.47, 0.0, 0.142, 0.148), (0, 1.49, 0.0, 0.13, 0.135)], V, 18, 0.003, power=3.2)          # the plate carrier
        for sx in (-1, 1):
            m.box(vr, (sx * 0.112 - 0.03, 1.46, -0.125), (sx * 0.112 + 0.03, 1.545, 0.125), bevel=0.02, seg=1)              # shoulder straps
        for r in range(3):
            m.box("dark", (-0.15, 1.325 + r * 0.042, 0.158), (0.15, 1.334 + r * 0.042, 0.1685), tint=(2.0, 2.0, 1.7))       # webbing
        for i, sx in enumerate((-0.105, -0.035, 0.035, 0.105)):
            h = 0.135 if i % 2 else 0.125
            m.box("gear", (sx - 0.031, 1.175, 0.15), (sx + 0.031, 1.175 + h, 0.212), bevel=0.012, seg=1, tint=(0.82, 0.82, 0.82))   # magazines
            m.box("gear", (sx - 0.033, 1.175 + h - 0.035, 0.15), (sx + 0.033, 1.175 + h + 0.008, 0.218), bevel=0.008, seg=1)       # their flaps
        m.box("gear", (0.06, 1.37, 0.15), (0.145, 1.455, 0.195), bevel=0.012, seg=1, tint=(0.9, 0.9, 0.9))                    # an admin pouch
        m.box("dark", (-0.15, 1.33, 0.14), (-0.095, 1.46, 0.19), bevel=0.01, seg=1, tint=(1.6, 1.6, 1.5))                      # the radio
        m.pipe("dark", (-0.135, 1.45, 0.165), (-0.18, 1.72, 0.1), 0.0055, 4)
        for sx in (-1, 1):
            m.box("gear", (sx * 0.222 - 0.026, 1.17, -0.07), (sx * 0.222 + 0.026, 1.29, 0.06), bevel=0.014, seg=1, tint=(0.88, 0.88, 0.88))
    if k.get("pack", True):
        pr = k.get("pack_role", "gear")
        m.box(pr, (-0.155, 1.16, -0.33), (0.155, 1.54, -0.145), bevel=0.055, seg=2, tint=(0.93, 0.93, 0.93))
        m.box(pr, (-0.115, 1.19, -0.385), (0.115, 1.37, -0.31), bevel=0.03, seg=2, tint=(0.8, 0.8, 0.8))
        m.box(pr, (-0.125, 1.47, -0.3), (0.125, 1.565, -0.16), bevel=0.035, seg=2)
        for sx in (-0.08, 0.08):
            m.box("dark", (sx - 0.011, 1.17, -0.392), (sx + 0.011, 1.55, -0.15), bevel=0.004, seg=1, tint=(1.8, 1.8, 1.6))
        m.pipe(pr, (-0.17, 1.135, -0.24), (0.17, 1.135, -0.24), 0.052, 10, tint=(0.75, 0.75, 0.75))        # a rolled mat below
    m.bone = "neck"
    m.cyl("skin", (0, 1.52, 0), 0.055, 0.12, 12, r2=0.05, tint=SKIN)
    if soldier:
        m.sleeve("gear", [(0, 1.535, 0.004, 0.098, 0.1), (0, 1.565, 0.01, 0.103, 0.105), (0, 1.6, 0.008, 0.088, 0.09), (0, 1.62, 0.006, 0.07, 0.074)],
                 lambda p: {"neck": 0.5, "chest": 0.5}, 14, 0.014, 22.0, tint=(1.0, 0.98, 0.9))                              # the scarf
    else:
        m.sleeve(uni, [(0, 1.53, 0, 0.088, 0.085), (0, 1.6, 0, 0.072, 0.072)], lambda p: {"neck": 0.4, "chest": 0.6}, 14, 0.003)
    m.bone = "head"
    with m.frame((0, HEAD_DROP, 0)):
        ellipsoid(m, "skin", (0, 1.752, -0.004), 0.079, 0.104, 0.098, SKIN)                                  # the skull
        ellipsoid(m, "skin", (0, 1.695, 0.028), 0.062, 0.062, 0.067, SKIN)                                   # the jaw and chin
        ellipsoid(m, "hair", (0, 1.778, -0.018), 0.083, 0.086, 0.094)
        for sx in (-1, 1):
            ellipsoid(m, "skin", (sx * 0.08, 1.737, -0.006), 0.014, 0.03, 0.02, SKIN, 1)                     # ears
            ellipsoid(m, "skin", (sx * 0.033, 1.752, 0.077), 0.019, 0.012, 0.013, (0.5, 0.45, 0.42), 1)      # the eyes, in the shade of the brow
        m.hull("skin", [(-0.009, 1.75, 0.088), (0.009, 1.75, 0.088), (-0.015, 1.713, 0.086), (0.015, 1.713, 0.086), (0.0, 1.717, 0.112)], tint=(1.0, 0.92, 0.88))
        ellipsoid(m, "skin", (0, 1.69, 0.09), 0.022, 0.005, 0.006, (0.62, 0.42, 0.4), 1)                     # the mouth
        if soldier and kind not in ("commando", "fpv"):
            ellipsoid(m, "hair", (0, 1.682, 0.034), 0.063, 0.052, 0.063, (1.6, 1.4, 1.2))                    # a few days' beard
            ellipsoid(m, "dark", (0, 1.754, 0.028), 0.079, 0.02, 0.072, (1.4, 1.3, 1.1), 2)                  # ballistic glasses
    for side, sx in (("R", -1), ("L", 1)):
        A = arm_weights(side)
        m.sleeve(uni, [(sx * 0.165, 1.52, 0, 0.03, 0.045), (sx * 0.198, 1.503, 0, 0.056, 0.066), (sx * 0.214, 1.46, 0, 0.066, 0.072),
                       (sx * 0.22, 1.4, 0, 0.063, 0.068), (sx * 0.225, 1.32, 0, 0.058, 0.063), (sx * 0.229, 1.24, 0, 0.054, 0.058),
                       (sx * 0.231, 1.18, -0.002, 0.052, 0.055), (sx * 0.232, 1.12, 0, 0.053, 0.055), (sx * 0.232, 1.04, 0, 0.047, 0.049),
                       (sx * 0.232, 0.97, 0, 0.041, 0.043), (sx * 0.232, 0.935, 0, 0.044, 0.045)], A, 12, 0.012, 21.0)
        m.sleeve("banner", [(sx * 0.2235, 1.3, 0, 0.066, 0.0715), (sx * 0.222, 1.335, 0, 0.0695, 0.075), (sx * 0.22, 1.37, 0, 0.067, 0.0725)], A, 14)   # the recognition band
        m.bone = "forearm_" + side
        if soldier:
            m.box("gear", (sx * 0.232 - 0.045, 1.14, -0.072), (sx * 0.232 + 0.045, 1.225, -0.025), bevel=0.018, seg=1)   # elbow pad
        m.bone = "hand_" + side
        gl = k.get("glove", "glove")
        m.box(gl, (sx * 0.232 - 0.03, 0.865, -0.034), (sx * 0.232 + 0.03, 0.945, 0.036), bevel=0.016, seg=2)            # the palm
        m.box(gl, (sx * 0.232 - 0.03, 0.8, -0.026), (sx * 0.232 + 0.026, 0.872, 0.05), bevel=0.014, seg=1)               # the fingers, curled
        m.box(gl, (sx * 0.232 - sx * 0.035 - 0.012, 0.85, 0.0), (sx * 0.232 - sx * 0.035 + 0.012, 0.9, 0.05), bevel=0.006, seg=1)
        L = leg_weights(side)
        m.sleeve(pants, [(sx * 0.085, 0.985, 0, 0.082, 0.1), (sx * 0.093, 0.92, -0.004, 0.096, 0.112), (sx * 0.098, 0.84, -0.002, 0.096, 0.106),
                         (sx * 0.1, 0.74, 0, 0.09, 0.096), (sx * 0.1, 0.64, 0, 0.08, 0.086), (sx * 0.1, 0.56, 0.003, 0.073, 0.079),
                         (sx * 0.1, 0.5, 0.002, 0.071, 0.077), (sx * 0.1, 0.42, -0.008, 0.074, 0.081), (sx * 0.1, 0.33, -0.008, 0.07, 0.077),
                         (sx * 0.1, 0.25, -0.004, 0.068, 0.073), (sx * 0.1, 0.205, 0, 0.066, 0.07), (sx * 0.1, 0.18, 0, 0.052, 0.056)],
                 L, 14, 0.014, 17.0)
        m.bone = "thigh_" + side
        m.box(pants, (sx * 0.185 - 0.02, 0.66, -0.05), (sx * 0.185 + 0.012, 0.8, 0.06), bevel=0.014, seg=1, tint=(0.92, 0.92, 0.92))   # the cargo pocket
        m.bone = "shin_" + side
        if soldier:
            m.box("gear", (sx * 0.1 - 0.056, 0.45, 0.035), (sx * 0.1 + 0.056, 0.585, 0.098), bevel=0.026, seg=2)          # knee pad
        m.sleeve("boot", [(sx * 0.1, 0.24, -0.002, 0.052, 0.057), (sx * 0.1, 0.15, -0.004, 0.05, 0.056), (sx * 0.1, 0.09, 0.0, 0.05, 0.062)],
                 lambda p, side=side: {"shin_" + side: smooth(0.07, 0.14, p[1]), "foot_" + side: 1.0 - smooth(0.07, 0.14, p[1])}, 12)
        m.bone = "foot_" + side
        x = sx * 0.1
        m.hull("boot", [(x - 0.036, 0.02, -0.075), (x + 0.036, 0.02, -0.075), (x - 0.05, 0.02, 0.1), (x + 0.05, 0.02, 0.1), (x - 0.034, 0.02, 0.19), (x + 0.034, 0.02, 0.19),
                        (x - 0.042, 0.12, -0.062), (x + 0.042, 0.12, -0.062), (x - 0.045, 0.115, 0.05), (x + 0.045, 0.115, 0.05), (x - 0.036, 0.065, 0.165), (x + 0.036, 0.065, 0.165)])
        m.hull("dark", [(x - 0.04, 0.0, -0.08), (x + 0.04, 0.0, -0.08), (x - 0.054, 0.0, 0.1), (x + 0.054, 0.0, 0.1), (x - 0.036, 0.0, 0.198), (x + 0.036, 0.0, 0.198),
                        (x - 0.04, 0.026, -0.08), (x + 0.04, 0.026, -0.08), (x - 0.054, 0.026, 0.1), (x + 0.054, 0.026, 0.1), (x - 0.036, 0.026, 0.198), (x + 0.036, 0.026, 0.198)])


def helmet(m, role="uniform", band=True):
    """A modern high-cut helmet in its cloth cover, with ear defenders, rails, a night-vision mount and the nation's band."""
    m.bone = "head"
    H = lambda p: {"head": 1.0}
    m.sleeve(role, [(0, 1.752, -0.02, 0.112, 0.127), (0, 1.775, -0.012, 0.116, 0.135), (0, 1.81, -0.008, 0.113, 0.132), (0, 1.845, -0.006, 0.098, 0.115),
                    (0, 1.872, -0.006, 0.07, 0.083), (0, 1.886, -0.006, 0.032, 0.04)], H, 18, 0.0025, 26.0)
    m.box(role, (-0.07, 1.768, 0.095), (0.07, 1.79, 0.134), bevel=0.01, seg=1)                             # the brow
    if band:
        m.sleeve("banner", [(0, 1.786, -0.01, 0.1185, 0.137), (0, 1.808, -0.008, 0.1165, 0.1355)], H, 18, caps=(False, False))
    m.box("dark", (-0.02, 1.815, 0.105), (0.02, 1.85, 0.137), bevel=0.006, seg=1, tint=(1.6, 1.6, 1.5))
    m.box("dark", (-0.045, 1.79, -0.158), (0.045, 1.83, -0.125), bevel=0.01, seg=1, tint=(1.6, 1.6, 1.5))  # the counterweight
    for sx in (-1, 1):
        ellipsoid(m, "gear", (sx * 0.094, 1.735, -0.004), 0.026, 0.04, 0.036, (0.7, 0.7, 0.7))             # ear defenders
        m.box("dark", (sx * 0.117 - 0.006, 1.775, -0.06), (sx * 0.117 + 0.006, 1.79, 0.05), tint=(1.6, 1.6, 1.5))
        m.pipe("gear", (sx * 0.095, 1.76, 0.03), (sx * 0.03, 1.665, 0.078), 0.006, 4)                      # chin strap


def headgear(m, kind):
    with m.frame((0, HEAD_DROP, 0)):
        _headgear(m, kind)


def _headgear(m, kind):
    k = KIND[kind]
    h = k.get("head", "helmet")
    m.bone = "head"
    if h == "helmet":
        helmet(m)
    elif h == "hardhat":
        ellipsoid(m, "hivis_yellow", (0, 1.79, 0.0), 0.11, 0.085, 0.12)
        m.cyl("hivis_yellow", (0, 1.76, 0.0), 0.125, 0.025, 14)
        m.box("hivis_yellow", (-0.09, 1.76, 0.1), (0.09, 1.78, 0.2), bevel=0.01, seg=1)                  # the peak
        m.box("hivis_yellow", (-0.012, 1.84, -0.1), (0.012, 1.88, 0.1))                                  # the ridge
    elif h == "boonie":
        ellipsoid(m, "camo", (0, 1.815, 0.0), 0.1, 0.07, 0.11)
        m.cyl("camo", (0, 1.775, 0.0), 0.19, 0.02, 16)
        for sx in (-1, 1):
            m.pipe("camo", (sx * 0.1, 1.82, 0.03), (sx * 0.14, 1.73, 0.04), 0.012, 4)
        m.box("dark", (-0.1, 1.795, -0.01), (0.1, 1.81, 0.09), tint=(0.8, 0.8, 0.8))
    elif h == "balaclava":
        ellipsoid(m, "dark", (0, 1.77, 0.0), 0.09, 0.1, 0.098)
        ellipsoid(m, "dark", (0, 1.69, 0.03), 0.075, 0.063, 0.08)                                        # the lower face covered
        m.box("glass", (-0.065, 1.738, 0.092), (0.065, 1.768, 0.112), bevel=0.006, seg=1, tint=(0.5, 1.2, 0.6))   # night-vision goggles
        helmet(m, "dark", True)
    elif h == "cap":
        ellipsoid(m, "uniform", (0, 1.8, -0.005), 0.095, 0.065, 0.11)
        m.box("uniform", (-0.08, 1.77, 0.08), (0.08, 1.785, 0.19), bevel=0.008, seg=1)
    elif h == "medic":
        helmet(m)
        for sx in (-1, 1):                                                                              # a red cross on each side
            m.box("paint", (sx * 0.106 - 0.006, 1.812, -0.03), (sx * 0.106 + 0.006, 1.856, 0.014), bevel=0.003, seg=1)
            m.box("red", (sx * 0.11 - 0.006, 1.816, -0.012), (sx * 0.11 + 0.006, 1.852, -0.004))
            m.box("red", (sx * 0.11 - 0.006, 1.83, -0.026), (sx * 0.11 + 0.006, 1.838, 0.01))
    elif h == "goggles":
        helmet(m)
        m.box("glass", (-0.068, 1.738, 0.092), (0.068, 1.768, 0.112), bevel=0.006, seg=1, tint=(0.6, 0.9, 1.4))


def rifle(m, kind="rifle"):
    """The weapon bone's geometry, built round W (the stock at the shoulder, the muzzle at +z): a modern carbine, a suppressed
    submachine gun or a long precision rifle."""
    m.bone = "weapon"
    x, y, z = W
    L = {"rifle": 0.86, "smg": 0.6, "sniper": 1.18}[kind]
    grey = (2.2, 2.2, 2.1)
    fore = {"rifle": 0.62, "smg": 0.46, "sniper": 0.66}[kind]
    m.box("dark", (x - 0.02, y - 0.045, z + 0.03), (x + 0.02, y + 0.03, z + 0.3), bevel=0.007, seg=1, tint=grey)                    # receiver
    m.box("dark", (x - 0.024, y - 0.036, z + 0.3), (x + 0.024, y + 0.026, z + fore), bevel=0.008, seg=1, tint=(1.7, 1.7, 1.6))       # handguard
    m.box("metal", (x - 0.01, y + 0.03, z + 0.04), (x + 0.01, y + 0.04, z + fore), tint=(0.6, 0.6, 0.6))                             # the top rail
    m.pipe("metal", (x, y - 0.004, z + fore), (x, y - 0.004, z + L), 0.0115, 6, tint=(0.6, 0.6, 0.6))
    m.pipe("metal", (x, y - 0.004, z + L - 0.06), (x, y - 0.004, z + L + 0.01), 0.017, 6, tint=(0.5, 0.5, 0.5))                       # muzzle brake
    m.pipe("dark", (x, y, z - 0.12), (x, y, z + 0.04), 0.017, 6, tint=grey)                                                             # buffer tube
    m.hull("dark", [(x - 0.02, y + 0.025, z - 0.24), (x + 0.02, y + 0.025, z - 0.24), (x - 0.02, y - 0.1, z - 0.24), (x + 0.02, y - 0.1, z - 0.24),
                    (x - 0.02, y + 0.022, z - 0.06), (x + 0.02, y + 0.022, z - 0.06), (x - 0.02, y - 0.025, z - 0.06), (x + 0.02, y - 0.025, z - 0.06)], tint=grey)   # stock
    m.hull("dark", [(x - 0.013, y - 0.04, z + 0.15), (x + 0.013, y - 0.04, z + 0.15), (x - 0.013, y - 0.04, z + 0.215), (x + 0.013, y - 0.04, z + 0.215),
                    (x - 0.013, y - 0.205, z + 0.195), (x + 0.013, y - 0.205, z + 0.195), (x - 0.013, y - 0.19, z + 0.255), (x + 0.013, y - 0.19, z + 0.255)], tint=(1.5, 1.5, 1.4))   # magazine
    m.hull("dark", [(x - 0.014, y - 0.04, z + 0.055), (x + 0.014, y - 0.04, z + 0.055), (x - 0.014, y - 0.04, z + 0.1), (x + 0.014, y - 0.04, z + 0.1),
                    (x - 0.014, y - 0.13, z + 0.03), (x + 0.014, y - 0.13, z + 0.03), (x - 0.014, y - 0.13, z + 0.07), (x + 0.014, y - 0.13, z + 0.07)], tint=grey)   # grip
    if kind == "sniper":
        m.pipe("metal", (x, y + 0.08, z + 0.08), (x, y + 0.08, z + 0.4), 0.024, 10, tint=(0.55, 0.55, 0.55))
        m.pipe("glass", (x, y + 0.08, z + 0.4), (x, y + 0.08, z + 0.41), 0.028, 10)
        for sx in (-1, 1):
            m.pipe("metal", (x + sx * 0.02, y - 0.03, z + 0.62), (x + sx * 0.05, y - 0.2, z + 0.7), 0.008, 4)                            # the bipod
    else:
        m.box("dark", (x - 0.02, y + 0.04, z + 0.12), (x + 0.02, y + 0.095, z + 0.21), bevel=0.01, seg=1, tint=(1.5, 1.5, 1.5))         # the sight
        m.box("glass", (x - 0.014, y + 0.052, z + 0.208), (x + 0.014, y + 0.088, z + 0.213))
        m.box("dark", (x - 0.012, y - 0.1, z + fore - 0.17), (x + 0.012, y - 0.03, z + fore - 0.135), bevel=0.006, seg=1, tint=grey)      # foregrip
    if kind == "smg":
        m.pipe("dark", (x, y - 0.004, z + L - 0.06), (x, y - 0.004, z + L + 0.13), 0.021, 10, tint=grey)                                  # the suppressor


def team_weapon(m, kind):
    """The crew-served weapons a man carries: a light machine gun, a mortar tube (its baseplate on his back), a recoilless rifle."""
    m.bone = "weapon"
    x, y, z = W
    if kind == "mg":
        m.box("metal", (x - 0.03, y - 0.06, z + 0.0), (x + 0.03, y + 0.045, z + 0.45), bevel=0.01, seg=1)                 # the receiver
        m.pipe("metal", (x, y + 0.0, z + 0.45), (x, y + 0.0, z + 1.05), 0.022, 8)                                           # the heavy barrel
        m.pipe("metal", (x, y + 0.0, z + 0.62), (x, y + 0.0, z + 0.95), 0.036, 8, tint=(0.7, 0.7, 0.7))                  # its perforated jacket
        m.box("wood", (x - 0.028, y - 0.09, z - 0.3), (x + 0.028, y + 0.035, z + 0.02), bevel=0.012, seg=1)               # the stock
        m.box("gear", (x - 0.06, y - 0.2, z + 0.12), (x + 0.06, y - 0.06, z + 0.3), bevel=0.012, seg=1)                  # the ammunition box
        m.pipe("metal", (x - 0.03, y - 0.13, z + 0.3), (x - 0.12, y + 0.05, z - 0.02), 0.012, 4, tint=(1.3, 1.1, 0.7))     # the belt of rounds draped over
        m.box("metal", (x - 0.015, y + 0.045, z + 0.1), (x + 0.015, y + 0.1, z + 0.3))                                     # the carrying handle
        m.box("gear", (x - 0.02, y - 0.14, z + 0.05), (x + 0.02, y - 0.06, z + 0.1))                                        # the grip
        m.pipe("metal", (x - 0.04, y - 0.04, z + 0.8), (x - 0.1, y - 0.24, z + 0.9), 0.009, 4)                            # the bipod, folded forward
        m.pipe("metal", (x + 0.04, y - 0.04, z + 0.8), (x + 0.1, y - 0.24, z + 0.9), 0.009, 4)
    elif kind == "mortar":
        m.pipe("metal", (x, y + 0.03, z - 0.05), (x, y + 0.03, z + 0.95), 0.052, 12)                                        # the tube
        m.pipe("metal", (x, y + 0.03, z + 0.9), (x, y + 0.03, z + 0.97), 0.06, 12, tint=(0.6, 0.6, 0.6))
        m.box("gear", (x - 0.03, y - 0.03, z - 0.09), (x + 0.03, y + 0.09, z - 0.04))                                       # the breech cap
        m.pipe("metal", (x - 0.03, y - 0.02, z + 0.55), (x - 0.12, y - 0.3, z + 0.6), 0.01, 4)                            # the bipod legs
        m.pipe("metal", (x + 0.03, y - 0.02, z + 0.55), (x + 0.12, y - 0.3, z + 0.6), 0.01, 4)
        m.box("gear", (x - 0.03, y + 0.08, z + 0.4), (x + 0.03, y + 0.14, z + 0.5))                                         # the sight
    else:                                                                                                                    # rcl
        m.pipe("metal", (x, y + 0.03, z - 0.12), (x, y + 0.03, z + 1.1), 0.058, 12)
        m.pipe("metal", (x, y + 0.03, z - 0.12), (x, y + 0.03, z - 0.3), 0.058, 12, r2=0.1)                                 # the venturi at the breech
        m.pipe("gear", (x, y + 0.03, z + 1.05), (x, y + 0.03, z + 1.14), 0.065, 12)
        m.box("gear", (x - 0.03, y - 0.1, z + 0.18), (x + 0.03, y + 0.0, z + 0.26), bevel=0.01, seg=1)                     # the firing grip
        m.box("gear", (x - 0.025, y - 0.1, z + 0.5), (x + 0.025, y + 0.0, z + 0.56))
        m.box("glass", (x - 0.03, y + 0.1, z + 0.45), (x + 0.03, y + 0.15, z + 0.5))                                        # the optical sight
        m.box("gear", (x - 0.03, y + 0.085, z + 0.38), (x + 0.03, y + 0.1, z + 0.52))
        m.box("gear", (x - 0.06, y - 0.07, z - 0.12), (x + 0.06, y - 0.03, z + 0.05), bevel=0.01, seg=1)                  # the shoulder pad


def launcher(m, kind):
    m.bone = "weapon"
    x, y, z = W
    if kind == "rocket":
        m.pipe("metal", (x, y + 0.02, z - 0.2), (x, y + 0.02, z + 0.75), 0.04, 8)
        m.pipe("metal", (x, y + 0.02, z + 0.75), (x, y + 0.02, z + 0.9), 0.06, 8, r2=0.075)
        m.box("wood", (x - 0.03, y - 0.05, z + 0.12), (x + 0.03, y + 0.07, z + 0.34), bevel=0.01, seg=1)
        m.box("gear", (x - 0.02, y - 0.14, z + 0.28), (x + 0.02, y - 0.04, z + 0.33))
        warhead = hexc("7a7a50")
        m.pipe("metal", (x, y + 0.02, z + 0.9), (x, y + 0.02, z + 1.02), 0.075, 8, tint=warhead, r2=0.02)
    elif kind == "atgm":
        m.pipe("metal", (x, y + 0.03, z - 0.25), (x, y + 0.03, z + 0.95), 0.06, 10)
        m.box("gear", (x - 0.06, y - 0.06, z + 0.05), (x + 0.06, y + 0.1, z + 0.28), bevel=0.02, seg=1)   # the sight and battery
        m.box("glass", (x - 0.04, y + 0.03, z + 0.28), (x + 0.04, y + 0.09, z + 0.3))
        m.box("gear", (x - 0.025, y - 0.16, z + 0.3), (x + 0.025, y - 0.05, z + 0.36))
        m.pipe("gear", (x, y + 0.03, z + 0.95), (x, y + 0.03, z + 1.05), 0.06, 10)
    else:                                                                                          # manpads
        m.pipe("metal", (x, y + 0.03, z - 0.3), (x, y + 0.03, z + 1.1), 0.045, 10)
        m.pipe("metal", (x, y + 0.03, z + 1.1), (x, y + 0.03, z + 1.18), 0.055, 10, tint=hexc("7a7a50"))
        m.box("gear", (x - 0.04, y - 0.08, z + 0.1), (x + 0.04, y + 0.1, z + 0.3), bevel=0.015, seg=1)   # the gripstock and battery
        m.box("gear", (x - 0.02, y - 0.17, z + 0.18), (x + 0.02, y - 0.06, z + 0.25))
        m.box("metal", (x - 0.03, y + 0.05, z + 0.55), (x + 0.03, y + 0.13, z + 0.6))                 # the folded sight


def extras(m, kind):
    if kind == "worker":
        m.bone = "chest"
        # The hi-vis vest: cloth hung over the overalls, open at the throat, with a zip, two bands round it and one over each shoulder.
        V = lambda p: {"spine": 1.0 - smooth(1.16, 1.3, p[1]), "chest": smooth(1.16, 1.3, p[1])}
        hang = [(1.09, 0.194, 0.142), (1.13, 0.197, 0.145), (1.17, 0.199, 0.144), (1.21, 0.202, 0.144), (1.3, 0.21, 0.145), (1.34, 0.212, 0.145),
                (1.385, 0.214, 0.145), (1.45, 0.206, 0.136), (1.5, 0.166, 0.118), (1.53, 0.118, 0.1)]
        m.sleeve("hivis_orange", [(0, y, 0, a, b) for y, a, b in hang], V, 18, 0.01, 15.0, power=2.5)
        for y in (1.15, 1.32):
            m.sleeve("reflect", [(0, y, 0, 0.205 + (y - 1.15) * 0.08, 0.15), (0, y + 0.045, 0, 0.207 + (y - 1.15) * 0.08, 0.15)], V, 18, 0.004, power=2.5)
        for sx in (-0.115, 0.115):
            m.box("reflect", (sx - 0.02, 1.34, 0.12), (sx + 0.02, 1.47, 0.152), bevel=0.008, seg=1)
            m.box("reflect", (sx - 0.02, 1.34, -0.152), (sx + 0.02, 1.47, -0.12), bevel=0.008, seg=1)
        m.box("dark", (-0.006, 1.1, 0.13), (0.006, 1.46, 0.156), bevel=0.002, seg=1)
        m.box("dark", (0.07, 1.215, 0.142), (0.13, 1.3, 0.162), bevel=0.006, seg=1)                     # a radio in its pocket
        for sx in (-1, 1):
            m.bone = "shin_L" if sx > 0 else "shin_R"
            m.box("gear", (sx * 0.1 - 0.05, 0.44, 0.045), (sx * 0.1 + 0.05, 0.57, 0.095), bevel=0.02, seg=1)     # knee pads
        m.bone = "hand_R"                                                                              # a hammer
        m.pipe("wood", (-0.23, 0.9, 0.0), (-0.23, 0.9, 0.34), 0.017, 6)
        m.box("metal", (-0.27, 0.87, 0.3), (-0.19, 0.95, 0.38), bevel=0.01, seg=1)
        m.bone = "thigh_L"
        m.box("gear", (0.14, 0.7, -0.05), (0.2, 0.85, 0.07), bevel=0.01, seg=1)                          # a tool pouch
    elif kind == "medic":
        m.bone = "chest"
        m.box("paint", (-0.24, 1.32, -0.34), (-0.05, 1.56, -0.15), bevel=0.03, seg=1, tint=hexc("e8e8e0"))   # the medical pack
        m.box("red", (-0.17, 1.4, -0.345), (-0.13, 1.5, -0.34))
        m.box("red", (-0.2, 1.43, -0.345), (-0.1, 1.47, -0.34))
        m.bone = "upperarm_L"
        m.box("paint", (0.255, 1.33, -0.05), (0.285, 1.45, 0.05), tint=hexc("f4f0e4"))                  # the armband
        m.box("red", (0.285, 1.375, -0.012), (0.295, 1.41, 0.012))
        m.bone = "thigh_L"
        m.box("gear", (0.14, 0.62, -0.1), (0.21, 0.86, 0.1), bevel=0.02, seg=1)                          # a trauma pouch
    elif kind == "fpv":
        m.bone = "chest"
        m.box("gear", (-0.12, 1.38, 0.17), (0.12, 1.46, 0.3), bevel=0.01, seg=1)                          # the controller
        m.pipe("metal", (-0.1, 1.46, 0.28), (-0.12, 1.62, 0.3), 0.007, 4)
        m.pipe("metal", (0.1, 1.46, 0.28), (0.12, 1.62, 0.3), 0.007, 4)
        m.box("glow_cyan", (-0.05, 1.455, 0.2), (0.05, 1.462, 0.26))
        m.bone = "chest"
        m.box("gear", (-0.2, 1.3, -0.5), (0.2, 1.5, -0.35), bevel=0.02, seg=1)                            # the drone case
        m.pipe("metal", (0.0, 1.5, -0.45), (0.0, 1.75, -0.45), 0.008, 4)
    elif kind == "scout":
        m.bone = "weapon"
        x, y, z = W
        m.box("dark", (x - 0.07, y - 0.03, z + 0.03), (x + 0.07, y + 0.03, z + 0.14), bevel=0.01, seg=1)   # binoculars
        m.pipe("metal", (x - 0.04, y, z + 0.14), (x - 0.04, y, z + 0.2), 0.026, 8)
        m.pipe("metal", (x + 0.04, y, z + 0.14), (x + 0.04, y, z + 0.2), 0.026, 8)
        m.bone = "chest"
        m.pipe("metal", (0.17, 1.45, -0.34), (0.17, 1.95, -0.34), 0.008, 4)                              # a whip antenna
        m.box("gear", (0.1, 1.3, -0.4), (0.24, 1.46, -0.3))
    elif kind == "mortar":
        m.bone = "chest"
        m.box("metal", (-0.2, 1.3, -0.4), (0.2, 1.62, -0.37), bevel=0.01, seg=1, tint=(0.8, 0.8, 0.85))                  # the baseplate strapped to the pack
        m.box("gear", (-0.16, 1.3, -0.37), (0.16, 1.62, -0.35))
        m.pipe("metal", (-0.12, 1.62, -0.38), (-0.12, 1.95, -0.34), 0.012, 4)                                                # the bipod, strapped on top
        m.pipe("metal", (0.12, 1.62, -0.38), (0.12, 1.95, -0.34), 0.012, 4)
    elif kind == "mg":
        m.bone = "chest"
        for k in range(3):
            m.box("gear", (-0.2 + k * 0.14, 1.3, 0.165), (-0.12 + k * 0.14, 1.46, 0.2), bevel=0.01, seg=1, tint=(1.0, 0.8, 0.5))   # spare ammunition cans
    elif kind == "sniper":
        m.bone = "chest"
        m.box("camo", (-0.215, 1.3, -0.14), (0.215, 1.55, 0.14), bevel=0.03, seg=1)                      # a camouflage smock
        for k in range(9):
            sphere(m, "camo", (-0.16 + (k % 3) * 0.16, 1.34 + (k // 3) * 0.09, 0.14), 0.045)             # ghillie tufts


# ------------------------------------------------------------------ the kinds
# weapon: rifle | smg | sniper | rocket | atgm | manpads | none; hold: how the hands take it
KIND = {
    "rifleman": {"weapon": "rifle", "head": "helmet"},
    "sniper": {"weapon": "sniper", "head": "boonie", "uniform": "camo", "pants": "camo", "pack": True},
    "commando": {"weapon": "smg", "head": "balaclava", "uniform": "dark_uniform", "pants": "dark_uniform", "vest_role": "gear"},
    "rocket": {"weapon": "rocket", "head": "helmet"},
    "atgm": {"weapon": "atgm", "head": "helmet"},
    "manpads": {"weapon": "manpads", "head": "helmet"},
    "medic": {"weapon": "none", "head": "medic"},
    "worker": {"weapon": "none", "head": "hardhat", "vest": False, "pack": False, "uniform": "work_uniform", "pants": "work_uniform"},
    "fpv": {"weapon": "none", "head": "goggles", "vest": True},
    "scout": {"weapon": "scout", "head": "cap", "pack": True},
    "mg": {"weapon": "mg", "head": "helmet"},
    "mortar": {"weapon": "mortar", "head": "helmet", "pack": True},
    "rcl": {"weapon": "rcl", "head": "helmet"},
}
GRIPS = {   # weapon-bone-local grip points: (right hand, left hand)
    "rifle": ((0, -0.1, 0.07), (0, -0.045, 0.44)),
    "smg": ((0, -0.1, 0.07), (0, -0.045, 0.38)),
    "sniper": ((0, -0.1, 0.07), (0, -0.07, 0.46)),
    "rocket": ((0, -0.1, 0.22), (0, 0.0, 0.5)),
    "atgm": ((0, -0.12, 0.3), (0, 0.04, 0.62)),
    "manpads": ((0, -0.1, 0.2), (0, 0.0, 0.5)),
    "scout": ((-0.04, 0.0, 0.17), (0.04, 0.0, 0.17)),
    "mg": ((0, -0.12, 0.07), (0, -0.05, 0.45)),
    "mortar": ((0, -0.04, 0.2), (0, -0.04, 0.62)),
    "rcl": ((0, -0.12, 0.22), (0, -0.05, 0.53)),
}
LOW_PITCH = {"rifle": 30.0, "smg": 32.0, "sniper": 28.0, "rocket": -22.0, "atgm": -18.0, "manpads": -22.0, "mg": 26.0, "mortar": -38.0, "rcl": -20.0}
AIM_PITCH = {"mortar": -62.0}          # while firing: the mortar man holds his tube up at an angle instead of shouldering it


# ------------------------------------------------------------------ the poses
def legs(D, phase, amp=38.0, knee=48.0, walk=True):
    for side, off in (("L", 0.0), ("R", math.pi)):
        s = math.sin(phase + off)
        c = math.cos(phase + off)
        theta = amp * s                                    # positive: the foot swings forward
        flex = 10.0 + knee * max(0.0, c) ** 1.4
        D["thigh_" + side] = rx(-theta)
        D["shin_" + side] = rx(-theta + flex)
        D["foot_" + side] = rx(max(-14.0, min(55.0, 0.75 * (-theta + flex) - 6.0)))
    return D


def stance(D, l_thigh, l_shin, r_thigh, r_shin, spread=5.0):
    """Standing with the left foot ahead: the thigh swings forward by its angle, the shin back by its own; the soles stay flat."""
    D["thigh_L"] = rz(-spread) @ rx(-l_thigh)
    D["thigh_R"] = rz(spread) @ rx(-r_thigh)
    D["shin_L"] = rz(-spread * 0.6) @ rx(l_shin)
    D["shin_R"] = rz(spread * 0.6) @ rx(r_shin)
    return D


def hold_pose(rig, kind, D, off, pitch, woff=(0, 0, 0), ys=0.0):
    """The weapon at `pitch` degrees (positive: the muzzle down) and offset, both hands on its grips."""
    w = KIND[kind]["weapon"]
    D["weapon"] = rx(pitch)
    heads = rig.fk(D, off)
    heads["weapon"] = heads["weapon"] + Vector(P(*woff))
    gr, gl = GRIPS[w]
    targets = {}
    for side, g in (("R", gr), ("L", gl)):
        p = (W[0] + g[0], W[1] + g[1], W[2] + g[2])
        q = D["weapon"].to_matrix() @ (Vector(P(*p)) - rig.restpos["weapon"])
        tp = heads["weapon"] + q
        targets[side] = (tp.x, tp.z, -tp.y)
    for side in ("R", "L"):
        D.update(rig.solve_arm(side, targets[side], shoulder=heads["upperarm_" + side]))
        D["hand_" + side] = D["forearm_" + side]
    return D


def free_arms(rig, D, off, swing, lift=0.0, lean=0.0):
    """Arms hanging and swinging (no weapon): the wrists reach points beside the hips, swung forward and back."""
    heads = rig.fk(D, off)
    for side, sx, s in (("R", -1, swing), ("L", 1, -swing)):
        T = rig.attach(heads, D, "chest", (sx * 0.27, 1.05 + lift * max(0.0, s), 0.28 * s + 0.02))
        D.update(rig.solve_arm(side, T, shoulder=heads["upperarm_" + side], pole_out=0.3))
        D["hand_" + side] = D["forearm_" + side]
    return D


def woff_for(kind, aim):
    return (0, 0, 0)


def clip_idle(rig, kind, frames=48):
    w = KIND[kind]["weapon"]
    for f in range(frames + 1):
        t = f / frames * math.tau
        D = {"hips": rx(0.4 * math.sin(t)), "spine": rx(0.6 * math.sin(t)), "chest": rx(0.8 * math.sin(t)), "head": rx(-0.6 * math.sin(t))}
        stance(D, 20.0, 4.0, -4.0, 22.0)                       # weight on both feet, one ahead of the other
        off = (0, -0.03 + 0.004 * math.sin(t), 0)
        if w in LOW_PITCH or w == "scout":
            pitch = LOW_PITCH.get(w, -70.0) + 0.8 * math.sin(t)
            if w == "scout":
                hold_pose(rig, kind, D, off, 0.0, (0, 0.0, 0.0))
            else:
                hold_pose(rig, kind, D, off, pitch)
        else:
            free_arms(rig, D, off, 0.0)
            if kind == "fpv":
                heads = rig.fk(D, off)
                for side, sx in (("R", -1), ("L", 1)):
                    T = rig.attach(heads, D, "chest", (sx * 0.1, 1.4, 0.28))
                    D.update(rig.solve_arm(side, T, shoulder=heads["upperarm_" + side]))
                    D["hand_" + side] = D["forearm_" + side]
        rig.key_pose("idle_gun", f, D, off)


def clip_run(rig, kind, frames=24):
    w = KIND[kind]["weapon"]
    for f in range(frames + 1):
        phase = f / frames * math.tau
        twist = ry(7.0 * math.sin(phase))
        D = {"hips": rx(9.0 + 1.5 * math.cos(2 * phase)) @ ry(-6.0 * math.sin(phase)), "spine": rx(13.0), "chest": twist @ rx(17.0 + 1.5 * math.cos(2 * phase)),
             "neck": rx(8.0), "head": rx(1.0)}
        legs(D, phase)
        off = (0, -0.02 - 0.045 * abs(math.sin(phase)) * 1.0 + 0.0, 0.0)
        off = (0.012 * math.sin(phase), -0.01 - 0.05 * (1 - abs(math.cos(phase))) * 0.0 + 0.04 * math.cos(2 * phase), 0.0)
        if w in LOW_PITCH:
            hold_pose(rig, kind, D, off, LOW_PITCH[w] + 3.0 * math.sin(2 * phase))
        elif w == "scout":
            hold_pose(rig, kind, D, off, 55.0)
        elif kind == "fpv":
            free_arms(rig, D, off, 0.0)
            heads = rig.fk(D, off)
            for side, sx in (("R", -1), ("L", 1)):
                T = rig.attach(heads, D, "chest", (sx * 0.1, 1.35, 0.3))
                D.update(rig.solve_arm(side, T, shoulder=heads["upperarm_" + side]))
                D["hand_" + side] = D["forearm_" + side]
        else:
            free_arms(rig, D, off, math.sin(phase) * 1.0, 0.25)
        rig.key_pose("run_gun", f, D, off)


def clip_shoot(rig, kind, frames=12):
    w = KIND[kind]["weapon"]
    for f in range(frames + 1):
        kick = max(0.0, 1.0 - f / 4.0) if f < 5 else 0.0
        D = {"hips": rx(5.0), "spine": rx(10.0 - 1.5 * kick), "chest": rx(13.0 - 2.5 * kick), "neck": rx(9.0), "head": rx(5.0) @ rz(-7.0)}
        stance(D, 38.0, 1.0, 6.0, 38.0)                        # a fighting crouch: knees bent, leaning into the weapon
        D["foot_R"] = rx(14.0)
        off = (0, -0.09, -0.012 * kick)
        if w in LOW_PITCH:
            pitch = AIM_PITCH.get(w, 0.0) - (2.5 * kick if w in ("rifle", "smg", "sniper", "mg") else (6.0 * kick if w == "mortar" else 0.0))
            hold_pose(rig, kind, D, off, pitch, (0, 0.0, -0.03 * kick))
        elif w == "scout":
            hold_pose(rig, kind, D, off, 0.0, (0, 0.2, 0.0))
        else:
            free_arms(rig, D, off, 0.0)
        rig.key_pose("idle_shoot", f, D, off)


def clip_interact(rig, kind, frames=20):
    for f in range(frames + 1):
        t = f / frames
        s = math.sin(t * math.tau)
        strike = max(0.0, -math.sin(t * math.tau))          # 0..1 as the hammer comes down
        D = {"hips": rx(6.0 + 4.0 * strike), "spine": rx(6.0), "chest": rx(4.0 + 3.0 * strike), "head": rx(-8.0)}
        D["thigh_L"] = rz(-4.0)
        D["thigh_R"] = rz(4.0)
        D["shin_L"] = rx(6.0)
        D["shin_R"] = rx(10.0)
        off = (0, -0.03 - 0.02 * strike, 0.0)
        heads = rig.fk(D, off)
        up = 0.5 * max(0.0, s)
        TR = rig.attach(heads, D, "chest", (-0.15, 0.92 + 0.5 * up + 0.12 * (1 - strike) * 0, 0.34 + 0.02 * strike))
        TL = rig.attach(heads, D, "chest", (0.12, 1.12, 0.3))
        D.update(rig.solve_arm("R", TR, shoulder=heads["upperarm_R"]))
        D.update(rig.solve_arm("L", TL, shoulder=heads["upperarm_L"]))
        D["hand_R"] = D["forearm_R"]
        D["hand_L"] = D["forearm_L"]
        rig.key_pose("interact", f, D, off)


def clip_death(rig, kind, frames=36):
    for f in range(frames + 1):
        t = min(1.0, f / (frames * 0.78))
        e = t * t * (3 - 2 * t)                         # ease
        fall = -88.0 * e                                # every bone's global tilt: the whole body goes over backwards
        D = {"hips": rx(fall), "spine": rx(fall - 3.0 * e), "chest": rx(fall - 6.0 * e), "head": rx(fall - 16.0 * e)}
        off = (0, -0.72 * e, -0.05 * e)
        D["thigh_L"] = rx(fall) @ rz(-6.0 * e)
        D["thigh_R"] = rx(fall + 6.0 * e) @ rz(8.0 * e)
        D["shin_L"] = rx(fall + 10.0 * e)
        D["shin_R"] = rx(fall + 24.0 * e)
        D["foot_L"] = rx(fall + 20.0 * e)
        D["foot_R"] = rx(fall + 30.0 * e)
        heads = rig.fk(D, off)
        for side, sx in (("R", -1), ("L", 1)):
            tgt = rig.attach(heads, D, "chest", (sx * (0.3 + 0.28 * e), 1.46 - 0.35 * e, 0.0 + 0.1 * e))
            D.update(rig.solve_arm(side, tgt, shoulder=heads["upperarm_" + side]))
            D["hand_" + side] = D["forearm_" + side]
        rig.key_pose("death", f, D, off)


# ------------------------------------------------------------------ how a man carries himself (2027-01-01)
def planted(rig, D, lift=0.0):
    """The hips offset that leaves the lower foot on the ground in pose D (no flight phase: a walk, a crouched run)."""
    heads = rig.fk(D, (0, 0, 0))
    return (0, 0.1 - min(heads["foot_L"].z, heads["foot_R"].z) + lift, 0.0)


def carry(rig, kind, D, off, pitch, woff=(0, 0, 0), swing=0.0):
    """The weapon in both hands at `pitch`, or the arms swinging for a man without one."""
    w = KIND[kind]["weapon"]
    if w in LOW_PITCH:
        hold_pose(rig, kind, D, off, pitch, woff)
    elif w == "scout":
        hold_pose(rig, kind, D, off, 55.0 if pitch > 0 else 0.0, woff)
    else:
        free_arms(rig, D, off, swing, 0.1)
    return D


def clip_walk(rig, kind, frames=32):
    """An easy patrol walk, upright, the weapon low: 1.45 m/s in the model's own metres."""
    low = LOW_PITCH.get(KIND[kind]["weapon"], 30.0)
    for f in range(frames + 1):
        phase = f / frames * math.tau
        D = {"hips": rx(2.0) @ ry(-5.0 * math.sin(phase)) @ rz(2.0 * math.cos(phase)), "spine": rx(4.0),
             "chest": ry(5.0 * math.sin(phase)) @ rx(6.0), "neck": rx(4.0), "head": ry(4.0 * math.sin(phase)) @ rx(0.0)}
        legs(D, phase, 25.0, 34.0)
        off = planted(rig, D)
        carry(rig, kind, D, off, low + 1.5 * math.sin(2 * phase), swing=0.6 * math.sin(phase))
        rig.key_pose("walk_gun", f, D, off)


def clip_low(rig, kind, frames=22):
    """Bent double under fire: short quick steps, the back low, the head up. 2.3 m/s in the model's own metres."""
    low = LOW_PITCH.get(KIND[kind]["weapon"], 30.0)
    for f in range(frames + 1):
        phase = f / frames * math.tau
        D = {"hips": rx(30.0) @ ry(-6.0 * math.sin(phase)), "spine": rx(44.0), "chest": ry(5.0 * math.sin(phase)) @ rx(50.0),
             "neck": rx(26.0), "head": rx(4.0)}
        for side, o in (("L", 0.0), ("R", math.pi)):
            s, c = math.sin(phase + o), math.cos(phase + o)
            theta = 27.0 + 31.0 * s
            flex = 52.0 + 34.0 * max(0.0, c) ** 1.4 - 12.0 * s
            D["thigh_" + side] = rx(-theta)
            D["shin_" + side] = rx(-theta + flex)
            D["foot_" + side] = rx(max(-8.0, min(50.0, 0.6 * (-theta + flex) - 8.0)))
        off = planted(rig, D, 0.015 * (1 + math.cos(2 * phase)))
        carry(rig, kind, D, off, min(low, 18.0) if low > 0 else low + 14.0, swing=0.5 * math.sin(phase))
        rig.key_pose("run_low", f, D, off)


def ready(rig):
    D = {"hips": rx(0.0), "spine": rx(0.0), "chest": rx(0.0), "neck": rx(0.0), "head": rx(0.0)}
    stance(D, 20.0, 4.0, -4.0, 22.0)
    D["foot_L"] = rx(0.0)
    D["foot_R"] = rx(0.0)
    return D, (0, -0.03, 0)


def crouched(rig):
    D = {"hips": rx(24.0), "spine": rx(38.0), "chest": rx(44.0), "neck": rx(26.0), "head": rx(6.0)}
    D["thigh_L"], D["shin_L"], D["foot_L"] = rx(-82.0), rx(18.0), rx(0.0)
    D["thigh_R"], D["shin_R"], D["foot_R"] = rx(-8.0), rx(84.0), rx(60.0)
    heads = rig.fk(D, (0, 0, 0))
    return D, (0, 0.1 - heads["foot_L"].z, 0.0)


def prone(rig, kick=0.0):
    """On his belly behind the weapon, propped on his elbows, the legs spread behind him."""
    D = {"hips": rx(87.0), "spine": rx(70.0 - kick), "chest": rx(54.0 - 2.0 * kick), "neck": rx(26.0), "head": rx(4.0)}
    D["thigh_L"], D["thigh_R"] = rx(90.0) @ rz(-15.0), rx(90.0) @ rz(13.0)
    D["shin_L"], D["shin_R"] = rx(91.0) @ rz(-17.0), rx(91.0) @ rz(15.0)
    D["foot_L"], D["foot_R"] = rx(150.0) @ rz(-20.0), rx(150.0) @ rz(20.0)
    return D, (0, -0.8, -0.25)


def flat(rig):
    """Face down, where a man lies who was hit."""
    D = {"hips": rx(91.0), "spine": rx(92.0), "chest": rx(91.0) @ ry(6.0), "neck": rx(90.0), "head": rx(86.0) @ ry(38.0)}
    D["thigh_L"], D["thigh_R"] = rx(91.0) @ rz(-12.0), rx(95.0) @ rz(20.0)
    D["shin_L"], D["shin_R"] = rx(90.0) @ rz(-10.0), rx(92.0) @ rz(-14.0)
    D["foot_L"], D["foot_R"] = rx(150.0) @ rz(-25.0), rx(150.0) @ rz(15.0)
    return D, (0, -0.8, -0.1)


def between(a, b, t):
    """Pose and hips offset a part of the way from a to b, eased."""
    t = t * t * (3 - 2 * t)
    D = {}
    for name in set(a[0]) | set(b[0]):
        D[name] = a[0].get(name, Quaternion()).slerp(b[0].get(name, Quaternion()), t)
    return D, tuple(a[1][i] + (b[1][i] - a[1][i]) * t for i in range(3))


def along(keys, t):
    """keys: [(time, pose)]."""
    for (t0, a), (t1, b) in zip(keys, keys[1:]):
        if t <= t1:
            return between(a, b, max(0.0, (t - t0) / (t1 - t0)))
    return between(keys[-1][1], keys[-1][1], 0.0)


def clip_down(rig, kind, frames=20):
    """To the ground: a crouch, a dive forward on to the elbows. Played backwards he gets up."""
    low = LOW_PITCH.get(KIND[kind]["weapon"], 30.0)
    keys = [(0.0, ready(rig)), (0.4, crouched(rig)), (1.0, prone(rig))]
    for f in range(frames + 1):
        t = f / frames
        D, off = along(keys, t)
        e = min(1.0, t / 0.8)
        carry(rig, kind, D, off, low * (1 - e) + (-10.0 * e if KIND[kind]["weapon"] == "mortar" else 0.0), (0, 0.09 * e, 0.06 * e))
        rig.key_pose("get_down", f, D, off)


def clip_prone(rig, kind, frames=12):
    for f in range(frames + 1):
        kick = max(0.0, 1.0 - f / 4.0) if f < 5 else 0.0
        D, off = prone(rig, kick)
        carry(rig, kind, D, off, -10.0 if KIND[kind]["weapon"] == "mortar" else -1.5 * kick, (0, 0.09, 0.06 - 0.03 * kick))
        rig.key_pose("prone_shoot", f, D, off)


def clip_scan(rig, kind, frames=150):
    """Standing watch: he looks one way and the other, the weapon going with him, and shifts his weight."""
    low = LOW_PITCH.get(KIND[kind]["weapon"], 30.0)
    for f in range(0, frames + 1, 3):
        t = f / frames * math.tau
        look = 34.0 * math.sin(t) + 9.0 * math.sin(3 * t)
        D = {"hips": ry(0.12 * look) @ rz(1.6 * math.sin(t)), "spine": ry(0.25 * look), "chest": ry(0.45 * look) @ rx(1.0 + math.sin(2 * t)), "neck": ry(0.7 * look),
             "head": ry(1.0 * look) @ rx(-1.0)}
        stance(D, 16.0, 4.0, -4.0, 18.0)
        off = (0.02 * math.sin(t), -0.025, 0)
        if KIND[kind]["weapon"] in LOW_PITCH:
            w = KIND[kind]["weapon"]
            D["weapon"] = ry(0.45 * look) @ rx(low + 2.0 * math.sin(2 * t))
            heads = rig.fk(D, off)
            for side, g in zip(("R", "L"), GRIPS[w]):
                q = D["weapon"].to_matrix() @ (Vector(P(W[0] + g[0], W[1] + g[1], W[2] + g[2])) - rig.restpos["weapon"])
                tp = heads["weapon"] + q
                D.update(rig.solve_arm(side, (tp.x, tp.z, -tp.y), shoulder=heads["upperarm_" + side]))
                D["hand_" + side] = D["forearm_" + side]
        else:
            carry(rig, kind, D, off, low)
        rig.key_pose("idle_scan", f, D, off)


def loose_arms(rig, D, off, right, left):
    """The wrists at points given from the chest as it stands at rest."""
    heads = rig.fk(D, off)
    for side, at in (("R", right), ("L", left)):
        D.update(rig.solve_arm(side, rig.attach(heads, D, "chest", at), shoulder=heads["upperarm_" + side], pole_out=0.9))
        D["hand_" + side] = D["forearm_" + side]
    return D


def clip_thrown(rig, kind, frames=18):
    """In the air, limbs flying. The game turns the whole body over and carries it along its arc."""
    for f in range(frames + 1):
        t = f / frames * math.tau
        s, c = math.sin(t), math.cos(t)
        D = {"hips": rx(0.0), "spine": rx(-7.0 + 5.0 * s), "chest": rx(-13.0 + 8.0 * s) @ ry(8.0 * c), "neck": rx(-16.0 + 10.0 * s), "head": rx(-20.0 + 14.0 * s)}
        D["thigh_L"], D["shin_L"] = rx(-28.0 - 24.0 * s) @ rz(-14.0), rx(22.0 - 20.0 * s) @ rz(-10.0)
        D["thigh_R"], D["shin_R"] = rx(-4.0 + 26.0 * c) @ rz(16.0), rx(44.0 + 18.0 * c) @ rz(10.0)
        D["foot_L"], D["foot_R"] = rx(40.0), rx(64.0)
        D["weapon"] = rx(40.0 + 14.0 * c) @ ry(-35.0)
        loose_arms(rig, D, (0, 0, 0), (-0.52, 1.56 + 0.16 * s, 0.1 + 0.14 * c), (0.5, 1.6 - 0.18 * c, -0.02 + 0.16 * s))
        rig.key_pose("thrown", f, D, (0, 0, 0))


def clip_death_front(rig, kind, frames=34):
    """Hit on the move or from behind: the knees go, and he pitches on to his face."""
    knees = ({"hips": rx(18.0), "spine": rx(30.0), "chest": rx(36.0), "neck": rx(44.0), "head": rx(50.0),
              "thigh_L": rx(-14.0), "thigh_R": rx(4.0), "shin_L": rx(74.0), "shin_R": rx(88.0), "foot_L": rx(70.0), "foot_R": rx(80.0)}, (0, -0.4, 0.05))
    keys = [(0.0, ready(rig)), (0.42, knees), (0.86, flat(rig)), (1.0, flat(rig))]
    for f in range(frames + 1):
        t = f / frames
        D, off = along(keys, t)
        e = smooth(0.3, 0.86, t)
        D["weapon"] = rx(25.0 + 62.0 * e) @ ry(30.0 * e)
        loose_arms(rig, D, off, (-0.26 - 0.2 * e, 1.18 + 0.42 * e, 0.3 - 0.24 * e), (0.24 + 0.22 * e, 1.15 + 0.1 * e, 0.3 - 0.22 * e))
        rig.key_pose("death_front", f, D, off)


def clip_death_side(rig, kind, frames=32):
    """Spun round by the hit, he folds up and goes over on his side."""
    buckle = ({"hips": rx(14.0) @ ry(-24.0), "spine": rx(24.0) @ ry(-34.0) @ rz(10.0), "chest": rx(28.0) @ ry(-44.0) @ rz(14.0), "neck": rx(30.0) @ ry(-40.0), "head": rx(34.0) @ ry(-36.0),
               "thigh_L": rx(-44.0), "thigh_R": rx(-20.0), "shin_L": rx(34.0), "shin_R": rx(62.0), "foot_L": rx(8.0), "foot_R": rx(40.0)}, (0, -0.25, 0.0))
    over = ry(-34.0) @ rz(-84.0)
    side = ({"hips": over, "spine": over @ rx(12.0), "chest": over @ rx(20.0), "neck": over @ rx(26.0), "head": over @ rx(34.0) @ rz(-10.0),
             "thigh_L": over @ rx(-46.0), "thigh_R": over @ rx(-22.0), "shin_L": over @ rx(28.0), "shin_R": over @ rx(46.0), "foot_L": over @ rx(40.0), "foot_R": over @ rx(60.0)}, (0.12, -0.79, 0.0))
    keys = [(0.0, ready(rig)), (0.38, buckle), (0.85, side), (1.0, side)]
    for f in range(frames + 1):
        t = f / frames
        D, off = along(keys, t)
        e = smooth(0.3, 0.85, t)
        D["weapon"] = ry(-30.0 * e) @ rx(25.0 * (1 - e) + 8.0 * e)
        loose_arms(rig, D, off, (-0.2, 1.2 + 0.1 * e, 0.3 + 0.06 * e), (0.18, 1.2 + 0.16 * e, 0.32 + 0.04 * e))
        rig.key_pose("death_side", f, D, off)


# ------------------------------------------------------------------ build
def build(kind):
    rig = Rig("inf_" + kind)
    k = KIND[kind]
    body(rig, kind)
    headgear(rig, kind)
    extras(rig, kind)
    w = k["weapon"]
    if w in ("rifle", "smg", "sniper"):
        rifle(rig, w)
    elif w in ("rocket", "atgm", "manpads"):
        launcher(rig, w)
    elif w in ("mg", "mortar", "rcl"):
        team_weapon(rig, w)
    rig.bone = "hips"
    clip_idle(rig, kind)
    clip_run(rig, kind)
    clip_shoot(rig, kind)
    clip_interact(rig, kind)
    clip_death(rig, kind)
    clip_walk(rig, kind)
    clip_thrown(rig, kind)
    clip_death_front(rig, kind)
    clip_death_side(rig, kind)
    if kind != "worker":
        clip_low(rig, kind)
        clip_scan(rig, kind)
        clip_down(rig, kind)
        clip_prone(rig, kind)
    rig.export(os.path.join(out_dir, "inf_%s.glb" % kind))


for kind in (kinds_wanted or list(KIND.keys())):
    build(kind)
