"""Field fortifications, modelled in Blender.   blender -b -P build_fortification.py -- <out.glb> [trench|dugout|hedgehog|atDitch]

The ground of the map cannot be cut, so a trench is a dark floor between banks of spoil: the pieces run along x and butt together at
x +-2, the enemy is on +z. trench: revetted with planks, sandbags along the parapet. dugout: the same with a roof of logs, earth and
netting over a firing slit. hedgehog: two of rusted rail. atDitch: a wide ditch with a steep spoil bank.
"""
import math
import os
import sys
import random

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, Vector, hexc
from bl_dress import fbm, METAL, DARK

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out = args[0] if args else "fort_trench.glb"
VAR = args[1] if len(args) > 1 else "trench"
m = Model("fort_" + VAR)
rng = random.Random({"trench": 3, "dugout": 5, "hedgehog": 7, "atDitch": 9}[VAR])
SOIL, WET, TIMBER = (0.40, 0.47, 0.48), (0.20, 0.23, 0.24), (0.62, 0.52, 0.42)


def heap(x0, x1, z0, z1, f, nx, nz, tint):
    m.grid("earth", x0, x1, z0, z1, f, nx, nz, tint=tint)


def bump(z, at, near, far, h):
    """A bank with its crest at `at`: steep over `near` towards the ditch, easy over `far` away from it."""
    d = z - at
    s = d / far if (d > 0) == (at > 0) else d / near
    return h * max(0.0, 1.0 - abs(s)) ** 0.8


def bag(x, y, z, yaw=0.0, w=0.27):
    t = rng.uniform(0.80, 1.05)
    with m.frame((x, y, z), yaw=yaw + rng.uniform(-0.1, 0.1)):
        m.box("sandbag", (-w, 0.0, -0.15), (w, 0.16, 0.15), bevel=0.065, seg=2, tint=(0.62 * t, 0.67 * t, 0.70 * t))


def spoil(front, back):
    """The banks before and behind, one height field: lumpy, with clods on the skirts."""
    def f(x, z):
        y = max(bump(z, 0.98, 0.42, 0.85, front), bump(z, -0.92, 0.38, 0.75, back))
        y *= 1.0 - 0.35 * max(0.0, (abs(x) - 1.7) / 0.42) ** 2 * (0.6 + 0.4 * fbm(z * 3.0, x, 5.0))
        return y + (0.07 * fbm(x * 1.6, z * 1.9, 3.0) + 0.05 * fbm(x * 4.2, z * 4.0, 8.0)) * min(1.0, y * 6.0) - 0.03
    heap(-2.12, 2.12, -1.75, 1.95, f, 30, 28, SOIL)
    m.box("earth", (-2.05, 0.02, -0.62), (2.05, 0.06, 0.62), tint=WET)


def revet(z, h):
    """Planks against the wall of the trench, held by pickets."""
    face = -1 if z > 0 else 1
    for k in range(int(h / 0.15)):
        t = rng.uniform(0.75, 1.1)
        x = rng.uniform(-0.1, 0.1)
        m.box("wood", (-2.0, 0.05 + k * 0.15, z - 0.02), (x, 0.185 + k * 0.15, z + 0.02), tint=tuple(c * t for c in TIMBER))
        t = rng.uniform(0.75, 1.1)
        m.box("wood", (x + 0.015, 0.05 + k * 0.15, z - 0.02), (2.0, 0.185 + k * 0.15, z + 0.02), tint=tuple(c * t for c in TIMBER))
    for k in range(5):
        x = -1.7 + k * 0.85
        m.pipe("wood", (x, 0.0, z + face * 0.05), (x + rng.uniform(-0.03, 0.03), h + 0.12, z + face * 0.04), 0.035, 6, tint=(0.5, 0.42, 0.35))


def boards():
    """Duckboards on the floor."""
    for s in (-0.2, 0.2):
        m.box("wood", (-1.95, 0.06, s - 0.03), (1.95, 0.10, s + 0.03), tint=(0.5, 0.43, 0.36))
    for k in range(20):
        t = rng.uniform(0.7, 1.05)
        m.box("wood", (-1.93 + k * 0.196, 0.10, -0.31), (-1.93 + k * 0.196 + 0.14, 0.125, 0.31), tint=tuple(c * t for c in TIMBER))


def crate(x, y, z, yaw):
    with m.frame((x, y, z), yaw=yaw):
        m.box("paint", (-0.24, 0.0, -0.13), (0.24, 0.2, 0.13), bevel=0.01, seg=1, tint=hexc("4a5138"))
        for s in (-0.16, 0.16):
            m.box(DARK, (s - 0.02, -0.0, -0.135), (s + 0.02, 0.205, 0.135))


def rail_beam(p, q, w=0.11):
    """A length of rolled steel, two flanges and a web, from p to q."""
    p, q = Vector(p), Vector(q)
    d = (q - p).normalized()
    u = d.cross(Vector((0.3, 1.0, 0.2))).normalized()
    v = d.cross(u)
    t = rng.uniform(0.85, 1.1)
    for a, b, c, e in ((-1, -0.72, -1, 1), (0.72, 1, -1, 1), (-0.8, 0.8, -0.14, 0.14)):
        m.hull(METAL, [tuple(o + u * (i * w) + v * (j * w)) for o in (p, q) for i in (a, b) for j in (c, e)], tint=(0.66 * t, 0.50 * t, 0.40 * t))


if VAR == "hedgehog":
    for cx, turn in ((-1.05, 0.25), (1.05, 1.15)):
        L = 0.98
        for k in range(3):
            a = turn + math.tau * k / 3
            c, s = math.cos(a) * 0.78, math.sin(a) * 0.78
            off = (math.cos(a + math.pi / 2) * 0.10, math.sin(a + math.pi / 2) * 0.10)
            rail_beam((cx - c * L + off[0], 0.60 - 0.62 * L, -s * L + off[1]), (cx + c * L + off[0], 0.60 + 0.62 * L, s * L + off[1]))
        m.hull(METAL, [(cx + math.cos(math.tau * k / 6) * 0.26, 0.60 + dy, math.sin(math.tau * k / 6) * 0.26) for k in range(6) for dy in (-0.05, 0.05)], tint=(0.6, 0.46, 0.38))
        heap(cx - 0.95, cx + 0.95, -0.95, 0.95, lambda x, z, cx=cx: 0.10 * max(0.0, 1.0 - math.hypot(x - cx, z) / 0.95) + 0.03 * fbm(x * 3, z * 3, 2.0) - 0.03, 12, 12, SOIL)
    loop, turns = [], 5                                                       # a slack coil of barbed wire between them
    for k in range(turns * 14 + 1):
        a = math.tau * k / 14
        loop.append((-1.3 + 2.6 * k / (turns * 14), 0.36 + math.sin(a) * 0.33, 0.30 + math.cos(a) * 0.33))
    for a, b in zip(loop, loop[1:]):
        m.pipe(METAL, a, b, 0.012, 3, tint=(0.7, 0.6, 0.52))
elif VAR == "atDitch":
    def f(x, z):
        y = max(bump(z, -1.25, 0.55, 0.95, 0.78), bump(z, 1.28, 0.45, 0.60, 0.26))
        return y + (0.10 * fbm(x * 1.3, z * 1.6, 5.0) + 0.06 * fbm(x * 4.0, z * 4.0, 1.0)) * min(1.0, y * 5.0) - 0.03
    heap(-2.42, 2.42, -2.3, 1.95, f, 34, 32, SOIL)
    m.box("earth", (-2.4, 0.02, -0.95), (2.4, 0.055, 0.95), tint=WET)
    m.box("earth", (-2.4, 0.03, -0.45), (2.4, 0.065, 0.4), tint=(0.12, 0.14, 0.15))
    for k in range(26):                                                       # clods and stones thrown up by the digger
        x, z = rng.uniform(-2.3, 2.3), rng.choice((rng.uniform(-2.1, -0.7), rng.uniform(0.9, 1.7)))
        r = rng.uniform(0.05, 0.14)
        m.dome("stone" if k % 4 == 0 else "earth", (x, max(0.0, f(x, z)) - r * 0.2, z), r, r * 0.9, 6, 2, tint=(0.36, 0.41, 0.42))
    for k in range(6):                                                        # sharpened stakes in the far bank
        x = -2.0 + k * 0.8
        m.pipe("wood", (x, 0.25, -0.95), (x + rng.uniform(-0.08, 0.08), 0.95, -0.25), 0.045, 6, r2=0.012, tint=(0.58, 0.48, 0.38))
else:
    spoil(0.62, 0.42)
    revet(0.56, 0.60)
    revet(-0.54, 0.45)
    boards()
    if VAR == "trench":
        for k in range(8):                                                    # two courses of bags, gaps left to fire through
            x = -1.78 + k * 0.51
            bag(x, 0.55, 0.92)
            if k % 3 != 1:
                bag(x + 0.2, 0.69, 0.90)
        for k in range(5):
            bag(-1.6 + k * 0.8, 0.37, -0.90)
        crate(-1.45, 0.12, -0.36, 0.1)
        crate(-1.42, 0.32, -0.35, -0.15)
        crate(1.3, 0.12, 0.38, 0.05)
        m.pipe("wood", (0.5, 0.1, -0.46), (0.62, 0.95, -0.52), 0.025, 5, tint=TIMBER)               # a spade left standing
        m.box(METAL, (0.52, 0.92, -0.56), (0.72, 1.16, -0.53), bevel=0.01, seg=1)
    else:
        for x in (-1.72, 0.0, 1.72):                                           # posts and sills
            for z in (-0.5, 0.52):
                m.pipe("wood", (x, 0.0, z), (x, 1.02, z), 0.075, 7, tint=(0.52, 0.44, 0.36))
        m.box("dark", (-1.7, 0.62, 0.60), (1.7, 0.98, 0.64))                    # the slit
        for x in (-1.72, -0.58, 0.58, 1.72):
            m.box("wood", (x - 0.08, 0.6, 0.58), (x + 0.08, 1.0, 0.72), tint=(0.55, 0.46, 0.38))
        for s in (-1, 1):                                                      # ends walled with bags
            for lv in range(6):
                for q in range(3):
                    bag(s * 1.9, 0.10 + lv * 0.155, -0.36 + q * 0.34 + (0.12 if lv % 2 else 0.0), math.pi / 2, 0.2)
        for k in range(8):
            bag(-1.78 + k * 0.51, 0.50, 0.98)
        for k in range(19):                                                    # the roof: logs, then earth, then a net
            z0 = rng.uniform(-0.98, -0.9)
            m.pipe("wood", (-2.0 + k * 0.222, 1.08, z0), (-2.0 + k * 0.222, 1.08, rng.uniform(0.98, 1.08)), 0.105, 7, tint=tuple(c * rng.uniform(0.75, 1.0) for c in TIMBER))
        top = lambda x, z: 0.36 * max(0.0, 1.0 - (abs(x) / 2.12) ** 4) ** 0.6 * max(0.0, 1.0 - (abs(z - 0.03) / 0.98) ** 3) ** 0.6 + 0.05 * fbm(x * 2.4, z * 2.6, 6.0)
        m.grid("earth", -2.12, 2.12, -0.95, 1.01, top, 26, 14, tint=SOIL, base=1.12)
        m.grid("turf", -1.7, 1.3, -0.7, 0.6, lambda x, z: top(x, z) + 0.05 * fbm(x * 3.0, z * 3.0, 4.0), 20, 12, tint=(0.56, 0.62, 0.40), base=1.14)
        for k in range(8):
            bag(-1.8 + k * 0.515, 1.14, 0.99)
        m.grid("net", -1.2, 2.3, -1.35, 0.55, lambda x, z: 0.42 - 0.35 * max(0.0, x - 1.7) - 0.7 * max(0.0, -z - 0.85) + 0.07 * fbm(x * 2.2, z * 2.2, 9.0), 22, 14, base=1.16)
        m.pipe(METAL, (-1.3, 1.2, -0.5), (-1.3, 1.85, -0.5), 0.05, 8)           # the stove pipe
        m.cyl(DARK, (-1.3, 1.85, -0.5), 0.085, 0.05, 8)
        m.pipe(METAL, (1.6, 1.2, -0.6), (1.62, 2.9, -0.6), 0.012, 4)            # a whip aerial
m.finish(out)
