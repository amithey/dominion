"""The housing districts, modelled in Blender: each is one block of a town, its houses standing along the six streets round it with
yards and gardens behind them.   blender -b -P build_homes.py -- <out.glb> <variant> [style] [b]
(build_homes_all.py makes every variant, in every style.)

  cottage       detached cottages in gardens behind hedges and fences
  residential   terraced town houses round a courtyard, taller houses on the corners, gateways between them
  workerHouse   rows of small brick houses, back yards with sheds and washing, a shared wash-house
  luxuryVillas  villas with pools, terraces and clipped hedges
  housing       a closed block of four- and five-storey flats with shops at street level
  apartments    tower blocks over a row of shops, with a garden between them
  hamlet*       the farmhouses of a village, in the shape its country gives it: hamletGreen round a pond, hamletLane along a lane,
                hamletRing huts about a cattle pen, hamletHill spread over a slope behind dry-stone walls, hamletFarm one farm alone
  villageCenter a village green with a chapel and bell tower, a well, a market cross, an inn and cottages
"b" is a second block of the same kind, so that two neighbours are not twins.

Every wall has its windows: the player looks at a town from all sides. Trees and parked cars are not modelled here: empty nodes
(Tree_n, Car_n) say where they stand, and the game puts its own there (scripts/town.gd). One window in four has the role
glow_window: glass by day, lit at night. The block's street front is FRONT metres from its centre; districts.gd draws it at 0.76.

Every house is a house of its own: the alpha of its vertex colours says which one (1 - 8k / 255 for the k-th, 1 for the ground
they share), and an empty node House_k_height_width_depth_facing (centimetres, degrees) stands at its foot. By them the game lets
the houses of a block fall, rise and be mended one at a time (scripts/houses.gd).
"""
import math
import os
import sys
import random
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_kit import Model, P, Vector, hexc
from bl_civic import *
from bl_style import crown

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out = args[0] if args else "homes.glb"
VAR = args[1] if len(args) > 1 else "cottage"
STYLE = args[2] if len(args) > 2 else "euro"          # euro, med, asia, arab, us, india, africa
SECOND = len(args) > 3 and args[3] == "b"
m = Model("homes_" + VAR + "_" + STYLE)
rng = random.Random(zlib.crc32((VAR + STYLE + ("b" if SECOND else "")).encode()))      # (not hash(): that differs from run to run)
FRONT = 9.6
T30 = math.tan(math.radians(30))
WH = (0.92, 0.91, 0.87)
PALETTES = {
    "euro": ["e8dcc0", "e4c89c", "d8ae94", "f2ecdf", "c0cab4", "dcbcae", "c8a48c", "c0cacf", "e8dba0", "b8806e", "d8d4c8"],
    "med": ["f4ecdc", "f0dcb4", "e8c08a", "f3e6cf", "e2a87c", "f6f0e4"],                    # whitewash, lime and terracotta
    "asia": ["f0ece0", "dccdb0", "eee8dc", "c8c4b8", "e4cfa8", "b8a48c", "d8dcd8"],                   # pale plaster between dark timber
    "arab": ["e6d0a2", "dabf8c", "e2ca98", "cfae7c", "ead8ae", "d3bb8f"],                   # sand and ochre
    "us": ["e8e4d8", "a9c0ce", "e2cfa4", "a9bd9c", "cf9c8c", "f0eee4", "8c9aa4", "d8c06c"],                     # painted siding
    "india": ["e8a4b4", "ecca64", "7cbcc0", "e8986a", "b4ca7c", "f0e4cc", "a8a0d0"],                  # bright limewash
    "africa": ["c8845a", "d49a68", "b87850", "dcb078", "e4d0ac", "d8a070"],                 # rammed earth
}
WALLS = [hexc(c) for c in PALETTES[STYLE]]
ROOF = {"euro": "roof_tile", "med": "roof_tile", "asia": "roof_slate", "arab": "plaster", "us": "roof_slate", "india": "plaster", "africa": "wood"}[STYLE]
ROOF_TINTS = {"euro": [(1.0, 0.95, 0.9), (0.86, 0.72, 0.66), (0.66, 0.54, 0.5), (1.04, 0.84, 0.7)], "med": [(1.0, 0.98, 0.92), (0.95, 0.84, 0.74)], "asia": [(0.8, 0.84, 0.9), (0.62, 0.68, 0.74)],
              "us": [(0.95, 0.9, 0.86), (0.7, 0.68, 0.7), (0.6, 0.72, 0.66)], "africa": [(0.9, 0.8, 0.6)]}.get(STYLE, [(1, 1, 1)])
SHUTTER = {"euro": (0.30, 0.42, 0.32), "med": (0.16, 0.34, 0.5), "asia": (0.3, 0.2, 0.15), "arab": (0.35, 0.25, 0.18), "us": (0.16, 0.2, 0.24), "india": (0.1, 0.38, 0.42), "africa": (0.3, 0.2, 0.14)}[STYLE]
FLAT = STYLE in ("arab", "india")
SHUTTERED = STYLE in ("euro", "med", "us")
AWNINGS = [hexc(c) for c in ("a8372c", "2f5d7e", "3f6b46", "c08a2c", "7a3550")]
FLH = 2.75
DARK_GLASS = (0.45, 0.36, 0.34)


def roofrole(r):
    return {"euro": r, "med": "roof_tile", "asia": "roof_slate", "arab": r, "us": "roof_slate", "india": r, "africa": "wood"}[STYLE]


# ------------------------------------------------------------------ small parts, straight into the mesh (a town is mostly windows)
def quads(role, faces, tint=(1, 1, 1)):
    """Four-cornered faces given in game points (anticlockwise seen from the front), placed by the frames in force."""
    acc = m._acc(role)
    layer = acc.loops.layers.float_color.get("Color")
    for pts in faces:
        vs = []
        for p in pts:
            v = P(*p)
            for f in reversed(m.stack):
                v = f @ v
            vs.append(acc.verts.new(v))
        face = acc.faces.new(vs)
        face.normal_update()
        for l in face.loops:
            l[layer] = (tint[0], tint[1], tint[2], m.part)


HOUSES = []


class dwelling:
    """`with dwelling(x, z, w, d, h):` what is drawn inside is one house, `w` wide and `d` deep about (x, z), its front on +z.
    (A house inside a house is part of it.)"""

    def __init__(self, x, z, w, d, h):
        self.size = (x, z, w, d, h)

    def __enter__(self):
        self.outer = m.part
        if self.outer < 1.0:
            return
        x, z, w, d, h = self.size
        k = len(HOUSES) + 1
        assert k < 32, "too many houses in a block"
        a, b = P(x, 0, z), P(x, 0, z + 1)
        for f in reversed(m.stack):
            a, b = f @ a, f @ b
        facing = round(math.degrees(math.atan2(b.x - a.x, -(b.y - a.y)))) % 360
        HOUSES.append(k)
        m.markers.append(("House_%d_%d_%d_%d_%d" % (k, round(h * 100), round(w * 100), round(d * 100), facing), Vector((a.x, a.y, 0.0))))
        m.part = 1.0 - k * 8.0 / 255.0
        manner()

    def __exit__(self, *a):
        m.part = self.outer


LOOK = {}
_last = []


def pick(row):
    """One of a row, not one of the last two: neighbours are not twins."""
    left = [c for c in row if c not in _last] or row
    c = rng.choice(left)
    _last.append(c)
    del _last[:-2]
    return c


def manner():
    """The hand of the man who built this house: what its windows, its walls and its edges are like."""
    LOOK.clear()
    LOOK["head"] = rng.choice({"euro": ["flat", "hood", "hood", "arch", "flat"], "med": ["flat", "arch", "flat"], "arab": ["arch", "arch", "flat"], "us": ["flat", "hood", "flat"],
                               "india": ["arch", "hood", "flat"], "asia": ["flat"], "africa": ["flat", "flat", "arch"]}[STYLE])
    LOOK["trim"] = rng.choice([WH, WH, (0.80, 0.74, 0.64), (0.62, 0.60, 0.57)] if STYLE != "india" else [WH, hexc("3f7f8c"), hexc("b8583c")])
    LOOK["shutter"] = tuple(c * rng.uniform(0.7, 1.3) for c in rng.choice([SHUTTER, SHUTTER, (0.34, 0.12, 0.10), (0.18, 0.24, 0.34), (0.55, 0.52, 0.46)]))
    LOOK["tall"] = rng.uniform(0.92, 1.14)
    LOOK["boxes"] = 0.4 if STYLE in ("euro", "med", "us") and rng.random() < 0.5 else 0.0
    LOOK["ac"] = {"euro": 0.0, "med": 0.10, "asia": 0.16, "arab": 0.20, "us": 0.06, "india": 0.16, "africa": 0.05}[STYLE]
    LOOK["quoins"] = STYLE in ("euro", "med", "us") and rng.random() < 0.3
    LOOK["timber"] = STYLE == "euro" and rng.random() < 0.24
    LOOK["base"] = rng.choice([None, "stone", "tone", "tone"])


def panel(role, x0, y0, x1, y1, z, tint=(1, 1, 1)):
    quads(role, [[(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)]], tint)


def slab(role, lo, hi, tint=(1, 1, 1), back=False, top=True, bottom=False):
    """A box on a wall: no back face unless asked for."""
    (a, b, c), (x, y, z) = lo, hi
    f = [[(a, b, z), (x, b, z), (x, y, z), (a, y, z)], [(x, b, z), (x, b, c), (x, y, c), (x, y, z)], [(a, b, c), (a, b, z), (a, y, z), (a, y, c)]]
    if top:
        f.append([(a, y, z), (x, y, z), (x, y, c), (a, y, c)])
    if bottom:
        f.append([(a, b, c), (x, b, c), (x, b, z), (a, b, z)])
    if back:
        f.append([(x, b, c), (a, b, c), (a, y, c), (x, y, c)])
    quads(role, f, tint)


def win(x, y, z=0.0, w=0.8, h=1.25, shutters=False, balcony=False):
    """A window on a wall facing +z, in the manner of the house."""
    trim, head = LOOK.get("trim", WH), LOOK.get("head", "flat")
    h *= LOOK.get("tall", 1.0)
    lit = rng.random() < 0.26
    pane, tone = ("glow_window" if lit else GLASS), ((1, 1, 1) if lit else DARK_GLASS)
    if head == "arch" and not shutters:
        r, y1 = w / 2, y + h - w / 2
        bow = lambda q, zz: [(x + math.cos(a) * q, y1 + math.sin(a) * q, zz) for a in [math.pi * k / 6 for k in range(7)]]
        quads("wall_concrete", [[(x - r - 0.1, y - 0.08, z + 0.05), (x + r + 0.1, y - 0.08, z + 0.05)] + bow(r + 0.1, z + 0.05)], trim)
        quads(pane, [[(x - r, y, z + 0.056), (x + r, y, z + 0.056)] + bow(r, z + 0.056)], tone)
    else:
        slab("wall_concrete", (x - w / 2 - 0.08, y - 0.08, z), (x + w / 2 + 0.08, y + h + 0.1, z + 0.05), trim)
        panel(pane, x - w / 2, y, x + w / 2, y + h, z + 0.056, tone)
        if head == "hood":
            slab("wall_concrete", (x - w / 2 - 0.2, y + h + 0.12, z), (x + w / 2 + 0.2, y + h + 0.24, z + 0.17), trim, bottom=True)
    panel("wall_concrete", x - 0.03, y, x + 0.03, y + h, z + 0.066, WH)
    panel("wall_concrete", x - w / 2, y + h * 0.62, x + w / 2, y + h * 0.62 + 0.05, z + 0.064, WH)
    if balcony:
        slab("wall_concrete", (x - w / 2 - 0.35, y - 0.35, z), (x + w / 2 + 0.35, y - 0.22, z + 0.95), (0.8, 0.8, 0.78), bottom=True)
        if STYLE in ("arab", "india", "africa"):
            slab("plaster", (x - w / 2 - 0.35, y - 0.22, z + 0.86), (x + w / 2 + 0.35, y + 0.5, z + 0.95), WALLS[0], back=True)
        else:
            for k in range(6):
                xx = x - w / 2 - 0.33 + k * (w + 0.66) / 5
                slab("steel_dark", (xx - 0.02, y - 0.22, z + 0.88), (xx + 0.02, y + 0.55, z + 0.92), back=True, top=False)
            slab("steel_dark", (x - w / 2 - 0.35, y + 0.55, z + 0.86), (x + w / 2 + 0.35, y + 0.61, z + 0.94), back=True)
        what = rng.random()
        if what < 0.3:                                                                     # washing over the rail
            for k in range(2):
                a = x - w / 2 - 0.2 + k * 0.6
                panel("paint", a, y - 0.1, a + 0.45, y + 0.6, z + 0.97, hexc(rng.choice(["f0eee4", "a8483c", "3a688c", "d8b048", "e8e4dc"])))
        elif what < 0.55:
            slab("leaf", (x - w / 2 - 0.3, y - 0.2, z + 0.55), (x - w / 2 + 0.1, y + 0.45, z + 0.84), hexc("5a8a46"))
        return
    if shutters:
        for sx in (-1, 1):
            c = x + sx * (w / 2 + 0.27)
            slab("wood", (c - 0.17, y - 0.04, z), (c + 0.17, y + h + 0.04, z + 0.07), LOOK.get("shutter", SHUTTER), top=False)
    elif head != "arch":
        slab("wall_concrete", (x - w / 2 - 0.14, y - 0.16, z), (x + w / 2 + 0.14, y - 0.06, z + 0.16), trim)
    if y > 1.6 and rng.random() < LOOK.get("boxes", 0.0):                                   # flowers on the sill
        slab("wood", (x - w / 2, y - 0.24, z + 0.02), (x + w / 2, y - 0.02, z + 0.26), (0.36, 0.24, 0.18), bottom=True)
        slab("leaf", (x - w / 2 + 0.03, y - 0.04, z + 0.04), (x + w / 2 - 0.03, y + 0.14, z + 0.3), hexc(rng.choice(["5a8a46", "c8485a", "d8a040", "b05a90"])))
    elif rng.random() < LOOK.get("ac", 0.0):
        slab("metal", (x - 0.36, y - 0.66, z + 0.02), (x + 0.36, y - 0.18, z + 0.34), (1.0, 1.0, 0.98), bottom=True)
        panel("dark", x - 0.26, y - 0.6, x + 0.12, y - 0.24, z + 0.345, (1.6, 1.6, 1.6))


def door(x, z=0.0, w=0.95, h=2.05, tint=None):
    tint = tint or rng.choice([(0.30, 0.18, 0.12), (0.12, 0.24, 0.2), (0.36, 0.1, 0.09), (0.12, 0.18, 0.32)])
    slab("wall_concrete", (x - w / 2 - 0.12, 0.1, z), (x + w / 2 + 0.12, 0.1 + h + 0.14, z + 0.07), WH)
    panel("wood", x - w / 2, 0.1, x + w / 2, 0.1 + h * 0.84, z + 0.08, tint)
    panel(GLASS, x - w / 2, 0.1 + h * 0.86, x + w / 2, 0.1 + h, z + 0.08, DARK_GLASS)
    slab(STONE, (x - w / 2 - 0.2, -0.3, z), (x + w / 2 + 0.2, 0.22, z + 0.45), (0.85, 0.85, 0.85))


def shop(x0, x1, z=0.0, h=2.5):
    """A shop at street level: a wide lit front, a painted board over it and an awning."""
    paint = rng.choice(AWNINGS)
    slab("paint", (x0 + 0.1, 0.1, z), (x1 - 0.1, h + 0.45, z + 0.08), tuple(c * 0.55 for c in paint))
    panel("glow_window", x0 + 0.25, 0.55, x1 - 0.25, h - 0.05, z + 0.09)
    panel("paint", x0 + 0.3, h + 0.05, x1 - 0.3, h + 0.36, z + 0.09, WH)
    for k in range(1, max(2, int((x1 - x0) / 1.1))):
        xx = x0 + 0.25 + k * (x1 - x0 - 0.5) / max(2, int((x1 - x0) / 1.1))
        panel("paint", xx - 0.04, 0.55, xx + 0.04, h - 0.05, z + 0.1, tuple(c * 0.55 for c in paint))
    if rng.random() < 0.7:                                                                 # striped
        n = max(3, int((x1 - x0) / 0.42))
        for k in range(n):
            a, b = x0 + 0.12 + k * (x1 - x0 - 0.24) / n, x0 + 0.12 + (k + 1) * (x1 - x0 - 0.24) / n
            t = paint if k % 2 == 0 else WH
            quads("paint", [[(a, h - 0.42, z + 1.05), (b, h - 0.42, z + 1.05), (b, h + 0.02, z + 0.08), (a, h + 0.02, z + 0.08)],
                            [(b, h - 0.42, z + 1.05), (a, h - 0.42, z + 1.05), (a, h + 0.02, z + 0.08), (b, h + 0.02, z + 0.08)]], t)
    side = rng.choice((-1, 1))
    xx = x1 - 0.25 if side > 0 else x0 + 0.25
    slab("paint", (xx - 0.04, h + 0.6, z + 0.1), (xx + 0.04, h + 1.3, z + 0.85), rng.choice(AWNINGS), back=True, bottom=True)      # a sign across the pavement
    what = rng.random()
    if what < 0.38 and x1 - x0 > 2.0:                                                       # tables on the pavement
        for k in range(2 if x1 - x0 > 3.2 else 1):
            cx = x0 + 0.8 + k * 1.7
            m.cyl("metal", (cx, 0.1, z + 0.95), 0.28, 0.72, 7, tint=WH)
            for sx in (-0.5, 0.5):
                slab("wood", (cx + sx - 0.14, 0.1, z + 0.8), (cx + sx + 0.14, 0.52, z + 1.1), (0.4, 0.28, 0.2), back=True)
            m.cyl("paint", (cx, 2.0, z + 0.95), 0.66, 0.36, 8, r2=0.05, tint=paint)
            m.pipe("steel_dark", (cx, 0.7, z + 0.95), (cx, 2.1, z + 0.95), 0.03, 4)
    elif what < 0.68 and x1 - x0 > 2.0:                                                     # crates of fruit
        for k in range(3):
            cx = x0 + 0.55 + k * 0.62
            slab("wood", (cx - 0.27, 0.1, z + 0.3), (cx + 0.27, 0.62, z + 0.8), (0.62, 0.48, 0.32))
            slab("leaf", (cx - 0.23, 0.6, z + 0.34), (cx + 0.23, 0.7, z + 0.76), hexc(rng.choice(["d86a28", "c83a2c", "7aa840", "e0b83c"])))


def chimney(x, y, z, h=1.4):
    slab("brick", (x - 0.24, y, z - 0.24), (x + 0.24, y + h, z + 0.24), (0.9, 0.85, 0.82), back=True)
    slab("wall_concrete", (x - 0.31, y + h, z - 0.31), (x + 0.31, y + h + 0.12, z + 0.31), back=True, bottom=True)
    for dx in (-0.1, 0.1):
        m.cyl("roof_tile", (x + dx, y + h + 0.1, z), 0.08, 0.28, 6)
    m.marker("Smoke_Home_%d" % len(m.markers), (x, y + h + 0.4, z))


def world_xz(x, z):
    v = P(x, 0, z)
    for f in reversed(m.stack):
        v = f @ v
    return v.x, -v.y


def plant(x, z, size=1.0):
    """Where one of the game's own trees stands."""
    x, z = world_xz(x, z)
    m.markers.append(("Tree_%d_%d" % (len(m.markers), round(size * 100)), Vector((x, -z, 0.13))))


def park(x, z, yaw=0.0):
    """Where a car is parked: two empties, its middle and a point ahead of it."""
    n = len(m.markers)
    a, b = world_xz(x, z), world_xz(x + math.sin(yaw), z + math.cos(yaw))
    m.markers.append(("Car_%d_%d" % (n, round(math.degrees(math.atan2(b[0] - a[0], b[1] - a[1])))), Vector((a[0], -a[1], 0.13))))


# ------------------------------------------------------------------ walls and roofs
def bay(x, floors, flh, base, role, wall):
    """A bay hung on the wall above the street: of the wall's own stuff, or in the south and east a latticed wooden one."""
    y0, y1 = base + 0.12 + flh + 0.12, base + 0.12 + floors * flh - 0.15
    lattice = STYLE in ("arab", "asia", "india")
    if lattice:
        role, wall = "wood", {"arab": (0.42, 0.27, 0.18), "asia": (0.30, 0.19, 0.13), "india": (0.30, 0.50, 0.50)}[STYLE]
    slab(role, (x - 0.72, y0, 0.0), (x + 0.72, y1, 0.6), wall, bottom=True)
    slab("wall_concrete", (x - 0.8, y0 - 0.12, 0.0), (x + 0.8, y0 + 0.02, 0.68), LOOK.get("trim", WH), bottom=True)
    m.hull("copper" if not lattice else "wood", [(x - 0.84, y1, 0.0), (x + 0.84, y1, 0.0), (x - 0.84, y1, 0.74), (x + 0.84, y1, 0.74), (x - 0.5, y1 + 0.5, 0.0), (x + 0.5, y1 + 0.5, 0.0)], tint=(1, 1, 1) if not lattice else wall)
    for fl in range(1, floors):
        y = base + 0.12 + fl * flh + 0.8
        win(x, y, 0.6, 0.95, 1.2)
        if lattice:
            for k in range(5):
                slab("wood", (x - 0.5 + k * 0.25 - 0.025, y - 0.1, 0.62), (x - 0.5 + k * 0.25 + 0.025, y + 1.3, 0.7), tuple(c * 0.8 for c in wall), top=False)
        for s_ in (-1, 1):
            with m.frame((x + s_ * 0.72, 0, 0.3), yaw=s_ * math.pi / 2):
                panel(GLASS, -0.2, y, 0.2, y + 1.15, 0.01, DARK_GLASS)


def timbering(length, floors, flh, base, n):
    """The oak frame of an old house, shown between its plaster."""
    oak = (0.24, 0.16, 0.11)
    top = base + 0.12 + floors * flh + 0.2
    for fl in range(1, floors + 1):
        y = base + 0.12 + fl * flh
        slab("wood", (-length / 2, y - 0.13, 0.0), (length / 2, y + 0.13, 0.05), oak, bottom=True)
        if fl < floors:
            slab("wood", (-length / 2, y + 0.62, 0.0), (length / 2, y + 0.72, 0.04), oak, bottom=True)
    y0 = base + 0.12 + flh
    for i in range(n + 1):
        x = max(-length / 2 + 0.09, min(length / 2 - 0.09, -length / 2 + i * length / n))
        slab("wood", (x - 0.09, y0, 0.0), (x + 0.09, top, 0.05), oak, top=False)
    for fl in range(1, floors):
        y = base + 0.12 + fl * flh + 0.1
        for s_ in (-1, 1):
            a, b = s_ * (length / 2 - 0.05), s_ * (length / 2 - length / n * 0.42)
            f = [(a, y + 0.02, 0.045), (a - s_ * 0.16, y + 0.02, 0.045), (b, y + flh - 0.25, 0.045), (b + s_ * 0.16, y + flh - 0.25, 0.045)]
            quads("wood", [f if s_ < 0 else f[::-1]], oak)


def facade(length, floors, flh=FLH, ground="door", base=0.0, w=0.8, h=1.25, balconies=0.0, shutters=None, pitch=1.55, wall=None, front=False, role="plaster"):
    """The openings of one wall, `length` wide about x = 0 on the plane z = 0, and its string courses. `front`: the show side."""
    n = max(1, int(length / pitch))
    shutters = SHUTTERED if shutters is None else shutters
    shutters = shutters and length / n > w + 0.72 and LOOK.get("head") != "arch"
    way = rng.randrange(n)
    col = rng.randrange(n) if rng.random() < balconies else -1
    top = base + 0.12 + floors * flh + 0.2
    hung = -1
    if front and wall is not None:
        dark = tuple(c * 0.78 for c in wall)
        if LOOK.get("base") and ground != "shop" and floors > 1:
            slab(STONE if LOOK["base"] == "stone" else role, (-length / 2, 0.1, 0.0), (length / 2, base + 0.12 + flh, 0.03), (0.86, 0.84, 0.8) if LOOK["base"] == "stone" else dark)
        if LOOK.get("timber") and floors > 1 and role == "plaster":
            shutters = False
            timbering(length, floors, flh, base, n)
        elif LOOK.get("quoins"):
            for k in range(int(top / 0.5)):
                q = 0.34 if k % 2 else 0.22
                for a, b in ((-length / 2, -length / 2 + q), (length / 2 - q, length / 2)):
                    slab(STONE, (a, 0.15 + k * 0.5, 0.0), (b, 0.56 + k * 0.5, 0.045), (0.9, 0.88, 0.84), bottom=True)
        if floors > 1 and n > 1 and balconies < 1.0 and rng.random() < {"euro": 0.3, "us": 0.4, "arab": 0.55, "india": 0.35, "asia": 0.3}.get(STYLE, 0.12):
            hung = rng.randrange(n)
            bay(-length / 2 + (hung + 0.5) * length / n, floors, flh, base, role, wall)
        slab("steel_dark", (length / 2 - 0.13, 0.1, 0.0), (length / 2 - 0.03, top, 0.12), (0.8, 0.8, 0.78), top=False)          # the rainwater
    for fl in range(floors):
        y = base + 0.12 + fl * flh + 0.85
        if fl == 0 and ground == "shop":
            shop(-length / 2, length / 2)
            continue
        for i in range(n):
            x = -length / 2 + (i + 0.5) * length / n
            if fl > 0 and i == hung:
                continue
            if fl == 0 and ground == "door" and i == way:
                door(x)
            elif fl == 0 and ground == "blank":
                continue
            else:
                win(x, y, 0.0, w, h, shutters, balcony=fl > 0 and (balconies >= 1.0 and i % 2 == 0 or i == col))


def wall_frame(a, b):
    """The frame of the wall from a to b, two (x, z) corners in the order that has the outside on the right hand of a -> b."""
    dx, dz = b[0] - a[0], b[1] - a[1]
    length = math.hypot(dx, dz)
    nx, nz = -dz / length, dx / length
    return m.frame(((a[0] + b[0]) / 2, 0, (a[1] + b[1]) / 2), yaw=math.atan2(nx, nz)), length


def roof_gable(x0, x1, z0, z1, y, rise, role, tint, wall_role, wall_tint, over=0.3, ends=(0.25, 0.25)):
    """Two slopes with their eaves over walls that go up to the ridge."""
    zm = (z0 + z1) / 2
    m.hull(wall_role, [(x0, y - 0.05, z0), (x1, y - 0.05, z0), (x0, y - 0.05, z1), (x1, y - 0.05, z1), (x0, y + rise, zm), (x1, y + rise, zm)], tint=wall_tint)
    a, b = x0 - ends[0], x1 + ends[1]
    k = rise / (z1 - zm)
    for s, zz in ((1, z1), (-1, z0)):
        e = zz + s * over
        m.hull(role, [(a, y - over * k + 0.02, e), (b, y - over * k + 0.02, e), (a, y + rise + 0.02, zm), (b, y + rise + 0.02, zm),
                      (a, y - over * k + 0.18, e), (b, y - over * k + 0.18, e), (a, y + rise + 0.2, zm), (b, y + rise + 0.2, zm)], tint=tint)


def dish(x, y, z, yaw=0.6):
    """A satellite dish on its foot."""
    with m.frame((x, y, z), yaw=yaw):
        m.pipe("steel_dark", (0, -0.2, -0.05), (0, 0.35, -0.05), 0.03, 4)
        ring = [(math.cos(math.tau * k / 8) * 0.34, 0.45 + math.sin(math.tau * k / 8) * 0.34, -0.12 * math.sin(math.tau * k / 8)) for k in range(8)]
        quads("metal", [ring, ring[::-1]], WH)


def aerial(x, y, z):
    m.pipe("steel_dark", (x, y - 0.3, z), (x, y + 1.3, z), 0.025, 4)
    for k, w in enumerate((0.5, 0.36, 0.24)):
        slab("steel_dark", (x - w, y + 0.8 + k * 0.2, z - 0.015), (x + w, y + 0.83 + k * 0.2, z + 0.015), back=True)


def terrace(x, z, y):
    """How a flat roof is lived on: washing, a pergola, pots, an umbrella, a dish."""
    what = rng.random()
    if what < 0.32:
        with m.frame((x, y, z), yaw=rng.uniform(-0.5, 0.5)):
            for xx in (-0.95, 0.95):
                slab("steel_dark", (xx - 0.03, 0, -0.03), (xx + 0.03, 1.5, 0.03), back=True)
            for k in range(3):
                slab("paint", (-0.85 + k * 0.6, 0.55, -0.015), (-0.4 + k * 0.6, 1.42, 0.015), hexc(rng.choice(["f0eee4", "a8483c", "3a688c", "d8b048"])), back=True)
    elif what < 0.6:
        for sx in (-0.8, 0.8):
            for sz in (-0.7, 0.7):
                slab("wood", (x + sx - 0.05, y, z + sz - 0.05), (x + sx + 0.05, y + 1.8, z + sz + 0.05), (0.6, 0.48, 0.36), back=True)
        for k in range(6):
            slab("wood", (x - 0.95, y + 1.8, z - 0.8 + k * 0.32 - 0.04), (x + 0.95, y + 1.88, z - 0.8 + k * 0.32 + 0.04), (0.6, 0.48, 0.36), back=True, bottom=True)
        slab("leaf", (x - 0.7, y + 1.86, z - 0.6), (x + 0.3, y + 2.02, z + 0.5), hexc("5a8a46"), back=True)
    elif what < 0.8:
        m.cyl("paint", (x, y + 1.6, z), 0.85, 0.4, 8, r2=0.05, tint=rng.choice(AWNINGS))
        m.pipe("steel_dark", (x, y, z), (x, y + 1.7, z), 0.03, 4)
        slab("wood", (x - 0.35, y, z - 0.35), (x + 0.35, y + 0.55, z + 0.35), (0.6, 0.48, 0.36), back=True)
    dish(x + rng.uniform(-0.5, 0.5), y + 0.3, z - 0.95, rng.uniform(-0.6, 0.6))


def flat_top(poly, y, wall, clutter=True, high=0.55, role="plaster"):
    """A flat roof behind a parapet with what stands on one: tanks, a stair head, dishes, air conditioners."""
    high += rng.uniform(0.0, 0.16)                                                         # (no two neighbours' parapets level: their tops would flicker)
    cx, cz = sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)
    r = min(math.hypot(p[0] - cx, p[1] - cz) for p in poly)
    for i, a in enumerate(poly):
        b = poly[(i + 1) % len(poly)]
        fr, length = wall_frame(a, b)
        with fr:
            slab(role, (-length / 2, y - 0.02, -0.2), (length / 2, y + high, 0.06), wall, back=True)
    m.hull("gravel", [(p[0], y + 0.06, p[1]) for p in poly] + [(p[0], y - 0.04, p[1]) for p in poly], tint=(0.9, 0.88, 0.84))
    if not clutter:
        return
    kind = rng.random()
    x, z = cx + rng.uniform(-0.25, 0.25) * r, cz + rng.uniform(-0.25, 0.25) * r
    if r > 1.7 and STYLE != "us" or rng.random() < 0.3:
        terrace(cx + r * 0.32, cz, y)
    if STYLE in ("arab", "india", "africa", "med") and kind < 0.75:
        m.cyl("paint", (x, y + 0.45, z), 0.42, 0.75, 10, tint=hexc("2a2f33") if STYLE != "med" else WH)
        slab("steel_dark", (x - 0.35, y, z - 0.35), (x + 0.35, y + 0.45, z + 0.35), back=True)
    elif kind < 0.85:
        slab("metal", (x - 0.55, y, z - 0.4), (x + 0.55, y + 0.65, z + 0.4), back=True)
        m.cyl("steel_dark", (x, y + 0.65, z), 0.3, 0.06, 10)
    if r > 1.7:
        slab(role, (cx - r * 0.55 - 0.6, y, cz - 0.7), (cx - r * 0.55 + 0.6, y + 1.7, cz + 0.7), wall, back=True)
        with m.frame((cx - r * 0.55 + 0.6, 0, cz), yaw=math.pi / 2):
            panel("wood", -0.35, y + 0.05, 0.35, y + 1.5, 0.02, (0.3, 0.3, 0.3))


def body(poly, height, wall, role="plaster", plinth=0.5, trims=()):
    """The mass of a building on a convex outline, on a stone foot that goes into the ground, with a cornice and string courses."""
    m.hull(role, [(p[0], -0.55, p[1]) for p in poly] + [(p[0], height, p[1]) for p in poly], tint=wall)
    for i, a in enumerate(poly):
        fr, length = wall_frame(a, poly[(i + 1) % len(poly)])
        with fr:
            slab(STONE, (-length / 2 - 0.05, -0.55, 0.0), (length / 2 + 0.05, plinth, 0.06), (0.75, 0.74, 0.72))
            for y in trims:
                slab("wall_concrete", (-length / 2 - 0.04, y - 0.07, 0.0), (length / 2 + 0.04, y + 0.07, 0.07), WH, bottom=True)
            slab("wall_concrete", (-length / 2 - 0.12, height - 0.2, 0.0), (length / 2 + 0.12, height, 0.14), WH, bottom=True)


def wall_role():
    """American towns are half brick; elsewhere a house is rendered."""
    return "brick" if STYLE == "us" and VAR in ("residential", "housing") and rng.random() < 0.6 else "plaster"


BRICKS = [(1.0, 0.95, 0.92), (0.84, 0.74, 0.7), (0.98, 1.06, 1.04), (0.7, 0.6, 0.58)]


def upper_windows(length, floors, flh=FLH):
    """Windows in the top of a wall that stands against a neighbour: they show where the neighbour is lower."""
    n = 1 if length < 3.4 else 2
    for f in range(max(2, floors - 2), floors):
        for i in range(n):
            win((i - (n - 1) / 2) * length * 0.45, 0.12 + f * flh + 0.75, w=0.65, h=1.05)


def slope(xa, xb, ta, tb, H, rise, z, d, lift):
    """A rectangle lying on the front slope of a gable roof: x from xa to xb, ta and tb from the eaves (0) to the ridge (1)."""
    at = lambda xx, t: (xx, H + rise * t + lift, z - d / 2 * t)
    return [[at(xa, ta), at(xb, ta), at(xb, tb), at(xa, tb)]]


def dormers(x, w, z, H, rise, role, wall, cover, tint, setback=0.35):
    n = max(1, int(w / 1.9))
    with m.frame((x, 0, z)):
        for i in range(n):
            c = -w / 2 + (i + 0.5) * w / n
            y = H + rise * 0.18
            slab(role, (c - 0.5, y, -1.3), (c + 0.5, y + 1.05, -setback), wall)
            win(c, y + 0.15, -setback, 0.56, 0.72)
            m.hull(cover, [(c - 0.66, y + 1.03, 0.15 - setback), (c + 0.66, y + 1.03, 0.15 - setback), (c, y + 1.45, 0.15 - setback), (c - 0.66, y + 1.03, -1.9), (c + 0.66, y + 1.03, -1.9), (c, y + 1.45, -1.9)], tint=tint)


def mansard(x0, x1, zb, z, H, role, wall, tint):
    """The steep slate roof of a town house with a whole storey of rooms in it."""
    m.hull("roof_slate", [(xx, H, zz) for xx in (x0, x1) for zz in (z + 0.12, zb - 0.12)] + [(xx, H + 1.95, zz) for xx in (x0, x1) for zz in (z - 0.75, zb + 0.75)], tint=tint)
    m.hull("metal", [(xx, H + 1.95, zz) for xx in (x0, x1) for zz in (z - 0.7, zb + 0.7)] + [(xx, H + 2.5, (z + zb) / 2) for xx in (x0, x1)], tint=(0.7, 0.74, 0.76))
    w = x1 - x0
    n = max(1, int(w / 1.55))
    for zz, yaw in ((z, 0.0), (zb, math.pi)):
        with m.frame(((x0 + x1) / 2, 0, zz), yaw=yaw):
            for i in range(n):
                c = -w / 2 + (i + 0.5) * w / n
                slab(role, (c - 0.48, H + 0.1, -0.9), (c + 0.48, H + 1.5, -0.12), wall)
                win(c, H + 0.35, -0.12, 0.6, 0.85)
                slab("metal", (c - 0.58, H + 1.48, -0.95), (c + 0.58, H + 1.6, 0.02), (0.7, 0.74, 0.76), bottom=True)
    for xx in (x0 + 0.12, x1 - 0.12):                                                       # the fire walls, and their row of pots
        slab(role, (xx - 0.14, H, (z + zb) / 2 - 0.9), (xx + 0.14, H + 3.0, (z + zb) / 2 + 0.9), wall, back=True)
        for k in range(3):
            m.cyl("roof_tile", (xx, H + 3.0, (z + zb) / 2 - 0.55 + k * 0.5), 0.08, 0.26, 5)
    m.marker("Smoke_Home_%d" % len(m.markers), (x0 + 0.12, H + 3.4, (z + zb) / 2))


def front_gable(x, w, d, z, H, role, wall, cover, tint):
    """A roof with its gable to the street, sometimes behind a stepped or a curved front."""
    rise = w * rng.uniform(0.46, 0.6)
    with m.frame((x, 0, z - d / 2), yaw=math.pi / 2):
        roof_gable(-d / 2, d / 2, -w / 2, w / 2, H, rise, cover, tint, role, wall, over=0.0, ends=(0.2, 0.2))
    with m.frame((x, 0, z)):
        if STYLE == "euro" and rng.random() < 0.6:
            steps_ = 5
            for k in range(steps_):
                hw = w / 2 * (1 - k / steps_) + 0.05
                slab(role, (-hw, H + rise * k / steps_ - 0.05, -0.22), (hw, H + rise * (k + 1) / steps_ + 0.28, 0.06), wall, back=True)
                for s_ in (-1, 1):
                    a, b = sorted((s_ * hw, s_ * (hw - w / 2 / steps_ - 0.05)))
                    slab("wall_concrete", (a - 0.03, H + rise * (k + 1) / steps_ + 0.26, -0.26), (b + 0.03, H + rise * (k + 1) / steps_ + 0.36, 0.11), WH, back=True, bottom=True)
            off = 0.06
        else:
            off = 0.0
        win(0.0, H + rise * 0.22, off, 0.62, 0.95)
    return rise


def firewall(d, floors, flh, wall):
    """The bare side of a house that looks over a lower neighbour: a few windows, or an old painted advertisement."""
    if rng.random() < 0.3 and floors > 2:
        y0, y1 = 0.12 + (floors - 1) * flh + 0.2, 0.12 + floors * flh - 0.1
        c, a = rng.choice(AWNINGS), rng.choice(AWNINGS)
        fade = lambda t: tuple(0.45 * q + 0.42 for q in t)
        panel("plaster", -d * 0.36, y0, d * 0.36, y1, 0.02, fade(c))
        panel("plaster", -d * 0.3, y0 + 0.9, d * 0.3, y1 - 0.35, 0.03, (0.92, 0.88, 0.78))
        for k in range(4):
            panel("plaster", -d * 0.24 + k * d * 0.125, y0 + 1.05, -d * 0.24 + k * d * 0.125 + d * 0.08, y1 - 0.5, 0.04, fade(a))
        panel("plaster", -d * 0.26, y0 + 0.3, d * 0.26, y0 + 0.55, 0.03, (0.92, 0.88, 0.78))
    else:
        upper_windows(d, floors, flh)


def row_house(x, w, d, floors, wall=None, ground="door", role=None, z=0.0, ends=(False, False), rise=None, chim=True, balconies=0.25, dormer=0.35, flh=FLH, top=None):
    """A house in a row, front on z, `w` wide and `d` deep behind it. top: "mansard", "front" (its gable to the street), "flat"."""
    role = role or wall_role()
    wall = wall or (rng.choice(BRICKS) if role == "brick" else pick(WALLS))
    H = 0.12 + floors * flh + 0.25
    with dwelling(x, z - d / 2, w, d, H + 1.5):
        _row_house(x, w, d, floors, wall, ground, role, z, ends, rise, chim, balconies, dormer, flh, top, H)


def _row_house(x, w, d, floors, wall, ground, role, z, ends, rise, chim, balconies, dormer, flh, top, H):
    x0, x1, zb = x - w / 2, x + w / 2, z - d
    poly = [(x0, z), (x1, z), (x1, zb), (x0, zb)][::-1]
    body(poly, H, wall, role, trims=(0.12 + flh,) if floors > 1 and not LOOK.get("timber") else ())
    with m.frame((x, 0, z)):
        facade(w, floors, flh, ground, balconies=balconies, wall=wall, front=True, role=role)
    with m.frame((x, 0, zb), yaw=math.pi):
        facade(w, floors, flh, "door", shutters=False, w=0.7, h=1.1)
        if floors > 1 and rng.random() < 0.3:                                              # an iron stair or a back porch
            slab("wood", (-w / 2 + 0.2, flh - 0.1, 0.0), (w / 2 - 0.3, flh + 0.05, 0.95), (0.6, 0.5, 0.4), bottom=True)
            for k in range(3):
                xx = -w / 2 + 0.25 + k * (w - 0.6) / 2
                slab("wood", (xx - 0.05, 0.0, 0.85), (xx + 0.05, flh + 0.9, 0.95), (0.6, 0.5, 0.4), back=True)
            slab("wood", (-w / 2 + 0.2, flh + 0.82, 0.87), (w / 2 - 0.3, flh + 0.92, 0.95), (0.6, 0.5, 0.4), back=True)
    for side, on in zip((-1, 1), ends):
        with m.frame((x + side * w / 2, 0, z - d / 2), yaw=side * math.pi / 2):
            if on:
                facade(d, floors, flh, "none", shutters=False, w=0.7, h=1.1, pitch=1.9)
            elif floors > 2:
                firewall(d, floors, flh, wall)
    if STYLE == "asia":
        for zz, yaw in ((z, 0.0), (zb, math.pi)):
            with m.frame((x, 0, zz), yaw=yaw):
                for k in range(int(w / 1.6) + 1):
                    xx = -w / 2 + k * w / max(1, int(w / 1.6))
                    slab("wood", (xx - 0.07, 0.4, 0.0), (xx + 0.07, H - 0.1, 0.05), (0.26, 0.17, 0.12), top=False)
    if FLAT or top == "flat" or rng.random() < {"africa": 0.6, "us": 0.7 if role == "brick" else 0.0, "med": 0.22}.get(STYLE, 0.0):
        flat_top(poly, H, wall, role=role)
        return
    rise = rise if rise is not None else d * {"med": 0.2, "asia": 0.3, "us": 0.34, "africa": 0.24}.get(STYLE, 0.42)
    tint = pick(ROOF_TINTS)
    cover = ROOF
    if STYLE == "euro" and rng.random() < 0.22:                                             # a slate roof among the tiles
        cover, tint = "roof_slate", (0.9, 0.9, 0.92)
    if top == "mansard" and STYLE in ("euro", "us"):
        mansard(x0, x1, zb, z, H, role, wall, rng.choice([(0.8, 0.84, 0.9), (0.6, 0.64, 0.7)]))
        return
    if top == "front" and w < 5.2:
        rise = front_gable(x, w, d, z, H, role, wall, cover, tint)
        if chim and STYLE in ("euro", "us", "med"):
            chimney(x0 + 0.35, H + rise * 0.1, z - d * 0.6, rise * 0.9 + 0.5)
        return
    roof_gable(x0, x1, zb, z, H, rise, cover, tint, role, wall, over=0.7 if STYLE == "asia" else 0.32, ends=tuple(0.3 if e else -0.01 for e in ends))
    if dormer and STYLE in ("euro", "us") and rng.random() < dormer:
        dormers(x, w, z, H, rise, role, wall, cover, tint)
    elif rng.random() < 0.4 and STYLE != "africa":
        what = "solar" if rng.random() < 0.45 else GLASS                                    # skylights, or panels in the sun
        n = 2 if w > 3 else 1
        for i in range(n):
            c = x - w / 2 + (i + 0.5) * w / n
            hw, ta, tb = (0.62, 0.3, 0.78) if what == "solar" else (0.3, 0.42, 0.68)
            quads("metal", slope(c - hw - 0.06, c + hw + 0.06, ta - 0.03, tb + 0.03, H, rise, z, d, 0.25), (0.8, 0.8, 0.8))
            quads(what, slope(c - hw, c + hw, ta, tb, H, rise, z, d, 0.27), (1, 1, 1) if what == "solar" else (0.8, 0.85, 0.9))
    if chim and STYLE in ("euro", "us", "med"):
        cx = x0 + 0.4 + rng.random() * (w - 0.8)
        chimney(cx, H + rise * 0.5, z - d * rng.choice((0.36, 0.64)), rise * 0.5 + 0.8)
    what = rng.random()
    if what < 0.3:
        aerial(x + rng.uniform(-0.3, 0.3) * w, H + rise + 0.2, z - d / 2)
    elif what < 0.55:
        dish(x + rng.uniform(-0.3, 0.3) * w, H + rise * 0.6 + 0.2, z - d * 0.3 + 0.1, rng.uniform(-0.6, 0.6))


def villa(x, z, yaw, w, d, floors, wall=None, chim=True, flh=FLH, ridge_across=False):
    """A house standing alone, windows on all four sides; (x, z) is its middle, its front looks along yaw."""
    with m.frame((x, 0, z), yaw=yaw), dwelling(0, 0, w, d, floors * flh + 1.9):
        if ridge_across:
            with m.frame((0, 0, 0), yaw=math.pi / 2):
                row_house(0, d, w, floors, wall, "none", z=w / 2, ends=(True, True), chim=chim, dormer=0, flh=flh, balconies=0)
            with m.frame((0, 0, d / 2)):
                door(rng.choice((-1, 1)) * w * 0.22)
        else:
            row_house(0, w, d, floors, wall, "door", z=d / 2, ends=(True, True), chim=chim, flh=flh, balconies=0.4 if floors > 1 else 0)
        if STYLE in ("us", "euro", "africa"):                                               # a porch
            slab(ROOF if not FLAT else "plaster", (-1.0, 2.45, d / 2), (1.0, 2.58, d / 2 + 1.1), rng.choice(ROOF_TINTS), bottom=True)
            for sx in (-0.9, 0.9):
                slab("wood", (sx - 0.05, 0.1, d / 2 + 0.95), (sx + 0.05, 2.45, d / 2 + 1.05), WH, back=True, top=False)


def house(x, z, yaw, w=4.4, d=3.6, floors=2, wall=None, roof="roof_tile", chim=True, porch=True, flh=2.7):
    villa(x, z, yaw, w, d, floors, wall, chim)


# ------------------------------------------------------------------ the block: six sides, six corners
def side(k, set_back=0.0):
    """The frame of the block's side k: x along the street, z = 0 on the street front, +z towards the street."""
    a = math.radians(60 * k)
    n = (math.cos(a), math.sin(a))
    return m.frame((n[0] * (FRONT - set_back), 0, n[1] * (FRONT - set_back)), yaw=math.atan2(n[0], n[1]))


def room(depth):
    """How wide a building `depth` deep can be on a side before it meets the one on the next side."""
    return 2 * (FRONT - depth) * T30


def corner_house(k, d, floors, wall=None, ground="shop", cut=1.15, role=None):
    """The house between sides k and k + 1: its corner is cut off, and that is where its door is."""
    role = role or wall_role()
    wall = wall or (rng.choice(BRICKS) if role == "brick" else pick(WALLS))
    a0, a1 = math.radians(60 * k), math.radians(60 * k + 60)
    n0, n1 = (math.cos(a0), math.sin(a0)), (math.cos(a1), math.sin(a1))
    t0, t1 = (-n0[1], n0[0]), (-n1[1], n1[0])
    s = (FRONT - d) * T30
    L = FRONT * T30 - cut
    at = lambda n, t, r, along: (n[0] * r + t[0] * along, n[1] * r + t[1] * along)
    poly = [at(n0, t0, FRONT - d, s), at(n0, t0, FRONT, s), at(n0, t0, FRONT, L), at(n1, t1, FRONT, -L), at(n1, t1, FRONT, -s)]
    poly = poly[::-1]                                                                       # outside on the right hand
    H = 0.12 + floors * FLH + 0.25
    am = math.radians(60 * k + 30)
    rm = (FRONT - d / 2) / math.cos(math.radians(30)) - 0.25
    with m.frame((math.cos(am) * rm, 0, math.sin(am) * rm), yaw=math.pi / 2 - am):
        home = dwelling(0, 0, 3.6, d, H + 2.0)
        home.__enter__()
    try:
        _corner_house(poly, floors, wall, ground, role, H)
    finally:
        home.__exit__()


def _corner_house(poly, floors, wall, ground, role, H):
    body(poly, H, wall, role, trims=(0.12 + FLH,))
    for i, a in enumerate(poly):
        b = poly[(i + 1) % len(poly)]
        fr, length = wall_frame(a, b)
        if length < 0.9:
            continue
        if length > 3.5:                                                                    # the party walls against its neighbours
            with fr:
                firewall(length, floors, FLH, wall)
            continue
        with fr:
            facade(length, floors, FLH, "shop" if ground == "shop" and length < 2.3 else "door", shutters=False, w=min(0.8, length - 0.5), balconies=0.0, wall=wall, front=True, role=role)
    cx, cz = sum(p[0] for p in poly) / 5, sum(p[1] for p in poly) / 5
    if FLAT or (STYLE == "us" and role == "brick"):
        flat_top(poly, H, wall, clutter=False, role=role)
        if STYLE == "arab" and rng.random() < 0.5:
            m.lathe("copper", (cx, H, cz), [(0.0, 0.0), (1.3, 0.0), (1.2, 0.6), (0.75, 1.25), (0.25, 1.6), (0.0, 1.7)], 14)
        return
    over = 0.65 if STYLE == "asia" else 0.3
    eaves = [(cx + (p[0] - cx) * (1 + over / math.hypot(p[0] - cx, p[1] - cz)), cz + (p[1] - cz) * (1 + over / math.hypot(p[0] - cx, p[1] - cz))) for p in poly]
    rise = {"med": 1.0, "asia": 1.5, "us": 1.5, "africa": 1.1}.get(STYLE, 2.1)
    tint = pick(ROOF_TINTS)
    if STYLE == "euro" and rng.random() < 0.16:                                             # a corner turret under a copper cap
        fx, fz = (poly[2][0] + poly[1][0]) / 2 * 0.98, (poly[2][1] + poly[1][1]) / 2 * 0.98
        m.cyl(role, (fx, 0.12 + FLH, fz), 0.95, H - FLH + 1.3, 10, tint=wall)
        m.lathe("copper", (fx, H + 1.4, fz), [(0.0, 0.0), (1.12, 0.0), (0.95, 0.4), (0.7, 1.1), (0.3, 1.6), (0.08, 2.1), (0.0, 2.6)], 10)
        ang = math.atan2(fx, fz)
        for q in (-0.75, 0.0, 0.75):
            with m.frame((fx, 0, fz), yaw=ang + q):
                for f in range(1, floors + 1):
                    if 0.12 + f * FLH + 2.0 < H + 1.4:
                        win(0.0, 0.12 + f * FLH + 0.6, 0.93, 0.5, 1.15)
    m.hull(ROOF, [(p[0], H - 0.02, p[1]) for p in eaves] + [(p[0], H + 0.14, p[1]) for p in eaves] + [(cx, H + rise, cz)], tint=tint)
    if STYLE == "euro":
        m.pipe("metal", (cx, H + rise - 0.1, cz), (cx, H + rise + 0.7, cz), 0.04, 5)


def hexagon(r):
    return [(math.cos(math.radians(30 + 60 * k)) * r, math.sin(math.radians(30 + 60 * k)) * r) for k in range(6)]


def court(r, role="pavers", tint=(0.8, 0.78, 0.74), y=0.17):
    """The ground of the courtyard: a six-sided floor, `r` to its flat sides."""
    m.hull(role, [(x, y + 0.03, z) for x, z in hexagon(r / math.cos(math.radians(30)))] + [(x, y - 0.3, z) for x, z in hexagon(r / math.cos(math.radians(30)))], tint=tint)


def lawn(x, z, w, d, yaw=0.0, y=0.2):
    with m.frame((x, 0, z), yaw=yaw):
        slab("wall_concrete", (-w / 2 - 0.1, -0.2, -d / 2 - 0.1), (w / 2 + 0.1, y + 0.03, d / 2 + 0.1), (0.7, 0.7, 0.68), back=True)
        slab("turf", (-w / 2, -0.2, -d / 2), (w / 2, y + 0.06, d / 2), hexc("7fa05a"), back=True)


def hedge(x0, x1, z, h=0.75, gap=None):
    for a, b in ([(x0, x1)] if gap is None else [(x0, gap[0]), (gap[1], x1)]):
        if b - a > 0.2:
            m.box("leaf", (a, -0.2, z - 0.2), (b, h, z + 0.2), bevel=0.12, seg=1, tint=hexc(rng.choice(["3f6236", "4a6b3a", "395a34"])))


def fence(x0, x1, z, gap=None, tint=None, h=0.85):
    tint = tint or {"us": hexc("f0ebe0"), "euro": (0.5, 0.42, 0.34), "asia": (0.3, 0.22, 0.16)}.get(STYLE, (0.6, 0.5, 0.4))
    n = int((x1 - x0) / 0.4)
    if FLAT or STYLE in ("med", "africa"):                                                  # a garden wall
        for a, b in ([(x0, x1)] if gap is None else [(x0, gap[0]), (gap[1], x1)]):
            if b - a > 0.2:
                slab("plaster", (a, -0.3, z - 0.1), (b, h + 0.15, z + 0.1), WALLS[1], back=True)
        return
    for k in range(n + 1):
        xx = x0 + k * (x1 - x0) / n
        if gap and gap[0] < xx < gap[1]:
            continue
        slab("wood", (xx - 0.05, 0.0, z - 0.02), (xx + 0.05, h, z + 0.02), tint, back=True)
    for a, b in ([(x0, x1)] if gap is None else [(x0, gap[0]), (gap[1], x1)]):
        slab("wood", (a, h * 0.6, z - 0.03), (b, h * 0.6 + 0.08, z - 0.0), tint, back=True)


def shed(x, z, yaw=0.0, w=1.7, d=1.3):
    with m.frame((x, 0, z), yaw=yaw):
        slab("wood", (-w / 2, -0.3, -d / 2), (w / 2, 1.7, d / 2), (0.55, 0.45, 0.36), back=True)
        m.hull("roof_slate", [(-w / 2 - 0.12, 1.7, d / 2 + 0.15), (w / 2 + 0.12, 1.7, d / 2 + 0.15), (-w / 2 - 0.12, 2.15, -d / 2 - 0.1), (w / 2 + 0.12, 2.15, -d / 2 - 0.1), (-w / 2, 1.65, -d / 2), (w / 2, 1.65, -d / 2)])
        panel("wood", -0.35, 0.1, 0.35, 1.5, d / 2 + 0.02, (0.3, 0.24, 0.2))


def veg_plot(x, z, w=2.2, d=1.5, yaw=0.0):
    with m.frame((x, 0, z), yaw=yaw):
        slab("earth", (-w / 2, -0.2, -d / 2), (w / 2, 0.24, d / 2), (0.75, 0.62, 0.5), back=True)
        for r in range(3):
            for k in range(5):
                m.dome("leaf", (-w / 2 + 0.25 + k * (w - 0.5) / 4, 0.24, -d / 2 + 0.3 + r * (d - 0.6) / 2), 0.15, 0.22, 5, 2, tint=hexc(["5a8a46", "7aa850", "8a6a30"][r]))


def garden(k):
    """What stands behind a cottage: a glass house, a pool, a swing, a trampoline, a table under an umbrella."""
    what = rng.random()
    x, z = rng.choice((-1.4, 1.4)), -6.5
    if what < 0.2 and STYLE in ("euro", "us", "asia"):
        slab(GLASS, (x - 0.9, 0.0, z - 0.5), (x + 0.9, 1.5, z + 0.5), (0.9, 1.0, 0.95), back=True)
        m.hull(GLASS, [(sx, 1.5, sz) for sx in (x - 0.95, x + 0.95) for sz in (z - 0.55, z + 0.55)] + [(x - 0.95, 2.0, z), (x + 0.95, 2.0, z)], tint=(0.9, 1.0, 0.95))
    elif what < 0.4 and STYLE in ("us", "med", "euro"):
        m.cyl("paint", (x, 0.0, z), 0.95, 0.42, 14, tint=hexc("4fb0c4"))
        m.tube("wall_concrete", (x, 0.0, z), 1.05, 0.93, 0.5, 14, tint=WH)
    elif what < 0.6:
        for sx in (-0.8, 0.8):
            m.pipe("paint", (x + sx, 0.0, z - 0.5), (x + sx, 1.8, z), 0.04, 4, tint=hexc("b8402e"))
            m.pipe("paint", (x + sx, 0.0, z + 0.5), (x + sx, 1.8, z), 0.04, 4, tint=hexc("b8402e"))
        m.pipe("paint", (x - 0.8, 1.8, z), (x + 0.8, 1.8, z), 0.04, 4, tint=hexc("b8402e"))
        slab("wood", (x - 0.25, 0.5, z - 0.12), (x + 0.25, 0.56, z + 0.12), (0.5, 0.4, 0.3), back=True)
    elif what < 0.85:
        m.cyl("paint", (x, 1.7, z), 1.0, 0.4, 8, r2=0.05, tint=rng.choice(AWNINGS))
        m.pipe("steel_dark", (x, 0.0, z), (x, 1.9, z), 0.03, 4)
        m.cyl("wood", (x, 0.1, z), 0.45, 0.6, 8, tint=(0.6, 0.48, 0.36))


def washing(x0, x1, z):
    for xx in (x0, x1):
        slab("wood", (xx - 0.05, -0.2, z - 0.05), (xx + 0.05, 2.2, z + 0.05), (0.5, 0.42, 0.34), back=True)
    n = int((x1 - x0) / 0.62)
    for k in range(n):
        a = x0 + 0.2 + k * 0.62
        for zz in (z,):
            slab("paint", (a, 2.1 - rng.uniform(0.6, 1.0), zz - 0.015), (a + 0.46, 2.1, zz + 0.015), hexc(rng.choice(["f0eee4", "e8e4dc", "a8483c", "3a688c", "d8b048"])), back=True)


# ------------------------------------------------------------------ the variants
if VAR == "cottage":
    D = 4.0
    empty = {5} if not SECOND else {1, 4}
    for k in range(6):
        with side(k):
            gate = rng.uniform(-1.6, 0.6)
            (hedge if (k + SECOND) % 2 else fence)(-4.7, 4.7, -0.35, gap=(gate, gate + 1.1))
            slab("pavers", (gate + 0.1, -0.2, -2.0), (gate + 1.0, 0.2, 0.0), (0.8, 0.76, 0.7))
            if k in empty:
                veg_plot(-1.8, -2.6)
                veg_plot(1.4, -2.8, 2.0, 1.7)
                shed(0.2, -5.4)
                plant(3.4, -2.2, 0.8)
            else:
                w = rng.uniform(4.1, 4.7)
                if STYLE == "africa" and k in (1, 4):                                       # a compound of round thatched huts
                    with dwelling(0.0, -3.2, 5.0, 3.4, 3.8):
                        for hx, hz, hr in ((-1.4, -3.0, 1.5), (1.5, -3.6, 1.2)):
                            m.cyl("plaster", (hx, -0.4, hz), hr, 2.6, 12, tint=pick(WALLS))
                            m.tube("plaster", (hx, 1.0, hz), hr + 0.03, hr - 0.05, 0.35, 12, tint=hexc("7a4030"))
                            panel("dark", hx - 0.35, 0.1, hx + 0.35, 1.6, hz + hr + 0.04)
                            m.cyl("wood", (hx, 2.1, hz), hr + 0.5, 1.6, 12, r2=0.05, tint=hexc("b89a50"))
                else:
                    villa(rng.uniform(-0.3, 0.3), -1.5 - D / 2, rng.uniform(-0.06, 0.06), w, D, 2 if rng.random() < 0.45 else 1, ridge_across=rng.random() < 0.35 and STYLE in ("euro", "us"))
                    garden(k)
        a = math.radians(60 * k + 30)
        plant(math.cos(a) * 8.9, math.sin(a) * 8.9, rng.uniform(0.75, 1.05))
    with side(2 if not SECOND else 0):
        park(4.0, -1.8, 0.0)
    shed(0.8, 0.9, 0.7)
    veg_plot(-1.6, -0.6, yaw=0.5)
    plant(1.6, -1.9, 0.7)
elif VAR == "residential":
    D = 4.3
    W = room(D)
    court(FRONT - D)
    lawn(0.2, 0.3, 5.2, 4.6, 0.52)
    open_corners = {1, 4} if not SECOND else {0, 2, 4}
    for k in range(6):
        with side(k):
            low = SECOND and k % 3 == 2
            if low:                                                                         # a pair of lower houses behind front gardens
                hedge(-W / 2, W / 2, -0.3, gap=(-0.5, 0.5))
                for s in (-1, 1):
                    row_house(s * W * 0.23, W * 0.44, D - 1.3, 2, z=-1.3, ends=(s < 0, s > 0))
                plant(0.0, -0.8, 0.6)
            else:
                f = rng.choice((2, 3, 3))
                cut = rng.uniform(-0.25, 0.25)
                wide = (W / 2 + cut, W / 2 - cut)
                g = [k in ((2, 3) if not SECOND else (4,)), False]
                tops = [rng.choice((None, "mansard", "front", "front", "flat" if STYLE != "euro" else None)) for _ in range(2)]
                row_house(-W / 2 + wide[0] / 2, wide[0], D, f, ground="shop" if g[0] else "door", ends=((k + 5) % 6 in open_corners, False), top=tops[0])
                row_house(W / 2 - wide[1] / 2, wide[1], D, f if rng.random() < 0.5 else 5 - f, ends=(False, k in open_corners), top=tops[1])
        a = math.radians(60 * k + 30)
        if k in open_corners:
            plant(math.cos(a) * 8.8, math.sin(a) * 8.8, 0.95)
            park(math.cos(a) * 6.6, math.sin(a) * 6.6, math.pi / 2 - a)
        else:
            corner_house(k, D, rng.choice((3, 3, 4)) if k % 2 else 3)
    for x, z, s in ((-1.6, -1.2, 0.8), (1.9, 1.4, 0.7)):
        plant(x, z, s)
    shed(3.7, -1.6, 0.6)
    shed(-3.6, 1.8, -1.0)
    washing(-1.2, 1.4, 2.2)
elif VAR == "workerHouse":
    D = 3.9
    W = room(D) + 1.4
    court(FRONT - D, "gravel", (0.8, 0.76, 0.7))
    brick = "brick" if STYLE in ("euro", "us") else None
    for k in range(6):
        with side(k):
            w = W / 3
            tone = rng.uniform(0.82, 1.0)
            for i in range(3):
                row_house((i - 1) * w, w, D, 2, wall=(tone, tone * 0.94, tone * 0.9) if brick else rng.choice(WALLS), role=brick, ends=(i == 0, i == 2), balconies=0, dormer=0, chim=i != 1, flh=2.5)
                slab("brick" if brick else "plaster", ((i - 1) * w + w / 2 - 0.08, -0.3, -D - 1.7), ((i - 1) * w + w / 2 + 0.08, 1.2, -D), (0.8, 0.75, 0.7) if brick else WALLS[1], back=True) if i < 2 else None
            if k % 2:
                washing(-1.6, 1.3, -D - 1.2)
            else:
                shed(-W / 2 + 1.5, -D - 1.0, 0.0, 1.3, 1.1)
    villa(0.0, 0.0, 0.4, 3.0, 2.4, 1, wall=(0.85, 0.8, 0.76) if brick else WALLS[2])         # the wash-house, and its stack
    m.cyl("brick", (1.9, -0.3, -0.9), 0.36, 6.6, 10, r2=0.26)
    for k in (0, 2, 3, 5):
        a = math.radians(60 * k + 30)
        plant(math.cos(a) * 9.4, math.sin(a) * 9.4, 0.7)
elif VAR == "luxuryVillas":
    for k in range(6):
        with side(k):
            hedge(-5.0, 5.0, -0.35, 0.95, gap=(-0.7, 0.9) if k % 2 == 0 else None)
            if k % 2 == 0:
                villa(0.0, -4.4, 0.0, 5.6, 4.4, 2, wall=WALLS[k // 2 if STYLE != "euro" else (0, 3, 7)[k // 2]], flh=3.0)
                slab(STONE, (-1.2, -0.2, -2.2), (1.2, 0.3, -0.9), (0.95, 0.95, 0.95))
                slab("pavers", (-0.6, -0.2, -0.9), (0.8, 0.2, 0.0), (0.9, 0.86, 0.8))
                with m.frame((3.7, 0, -4.0)):                                                # the garage
                    slab("plaster", (-0.95, -0.4, -1.7), (1.1, 2.5, 1.5), WALLS[0], back=True)
                    panel("wood", -0.7, 0.1, 0.85, 2.1, 1.52, (0.5, 0.46, 0.42))
                park(3.8, -1.2, 0.0)
                plant(-4.0, -1.5, 1.0)
            else:                                                                            # a garden with a pool on a terrace
                slab("pavers", (-2.7, -0.2, -4.4), (2.7, 0.22, -1.0), (0.95, 0.9, 0.82), back=True)
                slab("wall_concrete", (-1.9, 0.0, -3.7), (1.9, 0.3, -1.7), WH, back=True)
                slab("paint", (-1.7, 0.0, -3.5), (1.7, 0.33, -1.9), hexc("4fb0c4"), back=True)
                for x in (-1.2, 0.0, 1.2):
                    slab("wood", (x - 0.28, 0.2, -1.6), (x + 0.28, 0.5, -1.05), WH, back=True)
                plant(3.6, -1.6, 0.8)
                plant(-3.7, -2.4, 0.9)
    lawn(0, 0, 2.4, 2.4, 0.3)
    plant(0, 0, 1.0)
elif VAR == "housing":
    D = 4.8
    W = room(D)
    court(FRONT - D)
    lawn(0, 0, 4.6, 3.6, 0.0)
    gate = {5} if not SECOND else {0, 3}
    tall = 4 if not SECOND else 5
    for k in range(6):
        with side(k):
            if k in gate and not SECOND:                                                    # the way in: a passage under two storeys of flats
                for s in (-1, 1):
                    row_house(s * W * 0.34, W * 0.32, D, tall - 1, ends=(True, True), dormer=0)
            else:
                high = tall - (k % 2 if not SECOND else (k % 3 == 1) * 2)
                cut = rng.uniform(-0.35, 0.35)
                wide = (W / 2 + cut, W / 2 - cut)
                for i in range(2):
                    row_house((-W / 2 + wide[0] / 2, W / 2 - wide[1] / 2)[i], wide[i], D, high - (rng.random() < 0.3 and i == k % 2), ground="shop" if k % 2 == 0 or i else "door", balconies=1.0 if i == k % 2 else 0.4, dormer=0.5,
                              ends=((k + 5) % 6 in gate and i == 0, k in gate and i == 1), top=rng.choice(("mansard", None, "front", "mansard")))
        if k in gate:
            a = math.radians(60 * k + 30)
            plant(math.cos(a) * 8.9, math.sin(a) * 8.9, 1.0)
            plant(math.cos(a) * 6.0, math.sin(a) * 6.0, 0.8)
        else:
            corner_house(k, D, tall)
    slab("sandbag", (0.4, 0.0, -1.2), (2.0, 0.3, 0.6), hexc("e0d0a0"), back=True)            # a playground
    for x in (0.7, 1.7):
        m.pipe("paint", (x, 0.2, -0.3), (x, 1.9, -0.3), 0.05, 5, tint=hexc("b8402e"))
    m.pipe("paint", (0.7, 1.9, -0.3), (1.7, 1.9, -0.3), 0.05, 5, tint=hexc("b8402e"))
    plant(-1.5, 0.6, 0.85)
    plant(-0.4, -1.1, 0.6)
    plant(1.2, 1.4, 0.7)
elif VAR == "apartments":
    glassy = STYLE in ("us", "euro", "asia", "arab")

    def tower(x, z, yaw, w, d, floors, wall, role):
        flh = 2.85
        H = 0.12 + floors * flh + 0.4
        with m.frame((x, 0, z), yaw=yaw), dwelling(0, 0, w, d, H + 1.0):
            LOOK["head"], LOOK["ac"] = "flat", LOOK["ac"] * 0.5
            poly = [(-w / 2, d / 2), (w / 2, d / 2), (w / 2, -d / 2), (-w / 2, -d / 2)][::-1]
            body(poly, H, wall, role, trims=tuple(0.12 + flh * k for k in range(1, floors, 1 if STYLE != "us" else 3)))
            for yaw2, length, off in ((0.0, w, d / 2), (math.pi, w, d / 2), (math.pi / 2, d, w / 2), (-math.pi / 2, d, w / 2)):
                with m.frame((math.sin(yaw2) * off, 0, math.cos(yaw2) * off), yaw=yaw2):
                    long = abs(math.sin(yaw2)) < 0.5
                    if glassy and long:                                                     # a glazed bay up the middle, with the stairs behind it
                        slab(GLASS, (-0.75, flh, 0.0), (0.75, H - 0.4, 0.12), (0.7, 0.62, 0.6))
                        for k in range(1, floors):
                            slab("metal", (-0.8, 0.1 + k * flh, 0.0), (0.8, 0.22 + k * flh, 0.16), top=True, bottom=True)
                        for s in (-1, 1):
                            with m.frame((s * (length / 4 + 0.4), 0, 0)):
                                facade(length / 2 - 0.8, floors, flh, "shop", shutters=False, w=1.05, h=1.35, balconies=1.0, pitch=1.6)
                        door(0.0, 0.0, 1.3, 2.2, (0.2, 0.22, 0.25))
                    else:
                        facade(length, floors, flh, "shop" if long else "none", shutters=False, w=1.0, h=1.35, balconies=1.0 if long else 0, pitch=1.75)
            flat_top(poly, H, wall, high=0.7, role=role)
            slab("metal", (w * 0.1, H, -d * 0.3), (w * 0.38, H + 1.1, d * 0.05), (0.9, 0.9, 0.9), back=True)
            if STYLE == "asia":
                m.hull("roof_slate", [(sx * (w / 2 + 0.7), H + 0.6, sz * (d / 2 + 0.7)) for sx in (-1, 1) for sz in (-1, 1)] + [(sx * w * 0.3, H + 1.7, 0) for sx in (-1, 1)])
            m.pipe("steel_dark", (-w * 0.3, H, d * 0.3), (-w * 0.3, H + 3.0, d * 0.3), 0.04, 5)

    role = "brick" if STYLE == "us" else "plaster"
    tone = [(1.0, 0.95, 0.92), (0.8, 0.74, 0.7), (0.9, 0.9, 0.9)] if STYLE == "us" else [WALLS[0], WALLS[3 % len(WALLS)], WALLS[1]]
    if not SECOND:
        tower(-3.7, -3.6, 0.0, 7.4, 5.4, 8, tone[0], role)
        tower(3.9, 3.4, 0.0, 6.4, 5.4, 6, tone[1], role)
        lawn(-4.0, 4.2, 5.0, 3.6)
        lawn(5.0, -3.8, 3.4, 4.4)
        for x, z, s in ((-5.4, 4.8, 1.0), (-2.8, 3.6, 0.8), (5.6, -5.0, 1.0), (4.6, -2.6, 0.8), (-0.6, 7.6, 0.9), (0.9, -7.8, 0.9)):
            plant(x, z, s)
        for k in range(3):
            park(-7.4 + k * 0.0 + 1.9 * k, 0.5, 0.0)
    else:
        tower(0.0, -3.9, 0.0, 12.0, 5.2, 7, tone[2], role)
        with m.frame((0, 0, 8.6)):
            for i in range(3):
                row_house(-3.6 + i * 3.6, 3.5, 4.0, 2, ground="shop", ends=(i == 0, i == 2), dormer=0)
        lawn(-3.4, 1.7, 4.8, 2.6)
        for x, z, s in ((-4.4, 1.7, 0.9), (-2.4, 1.9, 0.7), (8.0, 1.6, 1.0), (-8.0, 3.0, 1.0), (7.4, 5.0, 0.8), (-7.0, 5.4, 0.8)):
            plant(x, z, s)
        for k in range(3):
            park(1.2 + 1.9 * k, 1.6, 0.0)
elif VAR.startswith("hamlet"):
    EARTH = (0.86, 0.72, 0.56)

    def yard(x, z, w, d, yaw=0.0):
        """Trodden earth."""
        with m.frame((x, 0, z), yaw=yaw):
            pts = [(math.cos(math.tau * k / 14) * w / 2 * rng.uniform(0.86, 1.08), math.sin(math.tau * k / 14) * d / 2 * rng.uniform(0.86, 1.08)) for k in range(14)]
            m.hull("earth", [(a, 0.17, b) for a, b in pts] + [(a * 1.06, -0.2, b * 1.06) for a, b in pts], tint=EARTH)

    def home(x, z, yaw, w=None, d=None, floors=None):
        w, d = w or rng.uniform(3.1, 4.1), d or rng.uniform(2.8, 3.3)
        villa(x, z, yaw, w, d, floors or (2 if rng.random() < 0.28 else 1), ridge_across=rng.random() < 0.25 and STYLE in ("euro", "us"), flh=2.55)

    def barn(x, z, yaw, w=4.2, d=5.2, h=2.7, red=False):
        """Boards on a stone foot, big doors, hay in the loft."""
        tone = hexc("9a3326") if red else {"arab": WALLS[1], "india": WALLS[5], "africa": WALLS[1], "med": WALLS[1]}.get(STYLE, (0.46, 0.36, 0.28))
        role = "wood" if STYLE in ("euro", "us", "asia") else "plaster"
        with m.frame((x, 0, z), yaw=yaw), dwelling(0, 0, w, d, h + 1.8):
            slab(role, (-w / 2, -0.5, -d / 2), (w / 2, h, d / 2), tone, back=True)
            slab(STONE, (-w / 2 - 0.05, -0.55, -d / 2 - 0.05), (w / 2 + 0.05, 0.4, d / 2 + 0.05), (0.8, 0.78, 0.74), back=True)
            with m.frame((0, 0, 0), yaw=math.pi / 2):
                roof_gable(-d / 2, d / 2, -w / 2, w / 2, h, w * (0.18 if FLAT else 0.42), "roof_slate" if STYLE in ("euro", "asia", "us") else ROOF, (0.8, 0.76, 0.72), role, tone, over=0.35)
            for sx in (-1, 1):
                a, b = sorted((sx * 0.05, sx * 1.15))
                slab("wood", (a, 0.1, d / 2), (b, 2.15, d / 2 + 0.08), (0.3, 0.22, 0.17) if not red else WH)
                if red:
                    slab("wood", (a + 0.12, 0.25, d / 2 + 0.05), (b - 0.12, 2.0, d / 2 + 0.1), tone)
            if not FLAT:
                panel("dark", -0.45, h + 0.15, 0.45, h + 0.95, d / 2 + 0.02)
                slab("sandbag", (-0.4, h + 0.15, d / 2 - 0.3), (0.4, h + 0.55, d / 2 + 0.05), hexc("d8b860"))

    def stack(x, z, r=0.75):
        if STYLE in ("us", "euro") and rng.random() < 0.6:                                   # round bales
            for k in range(3):
                with m.frame((x + (k % 2) * 1.0, 0, z + (k // 2) * 0.9), yaw=rng.uniform(0, 3)):
                    m.pipe("sandbag", (-0.4, 0.5, 0), (0.4, 0.5, 0), 0.46, 10, tint=hexc("d8b860"))
        else:
            m.cyl("sandbag", (x, 0.0, z), r, 0.7, 10, r2=r * 1.12, tint=hexc("cda850"))
            m.cyl("sandbag", (x, 0.7, z), r * 1.12, 1.1, 10, r2=0.06, tint=hexc("d8b860"))

    def drystone(pts, h=0.62):
        """A wall of field stones from point to point."""
        for (ax, az), (bx, bz) in zip(pts, pts[1:]):
            L = math.hypot(bx - ax, bz - az)
            with m.frame(((ax + bx) / 2, 0, (az + bz) / 2), yaw=math.atan2(-(bz - az), bx - ax)):
                n = max(1, int(L / 0.8))
                for k in range(n):
                    slab("stone", (-L / 2 + k * L / n, -0.4, -0.17), (-L / 2 + (k + 1) * L / n, h * rng.uniform(0.82, 1.12), 0.17), (rng.uniform(0.62, 0.86),) * 3, back=True)

    def rail(pts, h=0.95):
        """A paddock's fence."""
        for (ax, az), (bx, bz) in zip(pts, pts[1:]):
            L = math.hypot(bx - ax, bz - az)
            with m.frame(((ax + bx) / 2, 0, (az + bz) / 2), yaw=math.atan2(-(bz - az), bx - ax)):
                n = max(1, round(L / 1.5))
                tone = WH if STYLE == "us" else (0.5, 0.4, 0.32)
                for k in range(n + 1):
                    xx = -L / 2 + k * L / n
                    slab("wood", (xx - 0.05, -0.2, -0.05), (xx + 0.05, h, 0.05), tone, back=True)
                for y in (0.42, 0.78):
                    slab("wood", (-L / 2, y, -0.025), (L / 2, y + 0.09, 0.025), tone, back=True, bottom=True)

    def beast(x, z, yaw, cow=True):
        """A cow, or a sheep or goat."""
        k = 1.0 if cow else 0.6
        tone = rng.choice([hexc("5a3a26"), hexc("e8e2d6"), hexc("2a2522"), hexc("a8744a")]) if cow else hexc("e6dfd0")
        with m.frame((x, 0.12, z), yaw=yaw):
            m.box("leaf", (-0.24 * k, 0.45 * k, -0.55 * k), (0.24 * k, 1.0 * k, 0.5 * k), bevel=0.1 * k, seg=1, tint=tone)
            m.box("leaf", (-0.13 * k, 0.72 * k, 0.5 * k), (0.13 * k, 1.08 * k, 0.9 * k), bevel=0.05 * k, seg=1, tint=tuple(c * 0.85 for c in tone))
            for sx in (-0.16, 0.16):
                for sz in (-0.42, 0.36):
                    slab("leaf", ((sx - 0.05) * k, 0, (sz - 0.05) * k), ((sx + 0.05) * k, 0.5 * k, (sz + 0.05) * k), tuple(c * 0.7 for c in tone), back=True)

    def well(x, z):
        m.cyl(STONE, (x, 0.0, z), 0.6, 0.75, 12)
        m.cyl("dark", (x, 0.74, z), 0.46, 0.03, 12)
        for sx in (-0.5, 0.5):
            m.pipe("wood", (x + sx, 0.6, z), (x + sx, 1.9, z), 0.05, 6)
        m.hull(ROOF if not FLAT else "wood", [(x - 0.75, 1.85, z - 0.55), (x + 0.75, 1.85, z - 0.55), (x - 0.75, 1.85, z + 0.55), (x + 0.75, 1.85, z + 0.55), (x - 0.75, 2.35, z), (x + 0.75, 2.35, z)])

    def cart(x, z, yaw):
        with m.frame((x, 0, z), yaw=yaw):
            slab("wood", (-0.5, 0.55, -0.9), (0.5, 0.7, 0.9), (0.5, 0.4, 0.3), back=True, bottom=True)
            for sx in (-0.5, 0.5):
                slab("wood", (sx - 0.04, 0.7, -0.9), (sx + 0.04, 1.0, 0.9), (0.45, 0.35, 0.27), back=True)
                m.pipe("wood", (sx * 1.24 - 0.04, 0.42, 0.0), (sx * 1.24 + 0.04, 0.42, 0.0), 0.42, 10, tint=(0.35, 0.27, 0.2))
            slab("sandbag", (-0.42, 0.7, -0.8), (0.42, 1.15, 0.7), hexc("d8b860"), back=True)

    def orchard(x, z, nx, nz, gap=1.7, size=0.5):
        for i in range(nx):
            for j in range(nz):
                plant(x + (i - (nx - 1) / 2) * gap, z + (j - (nz - 1) / 2) * gap, size * rng.uniform(0.9, 1.15))

    def hut(x, z, r, face):
        with m.frame((x, 0, z), yaw=face), dwelling(0, 0, r * 2, r * 2, 3.2):
            m.cyl("plaster", (0, -0.4, 0), r, 2.2, 14, tint=pick(WALLS))
            m.tube("plaster", (0, 0.75, 0), r + 0.03, r - 0.05, 0.3, 14, tint=hexc("7a4030"))
            panel("dark", -0.34, 0.1, 0.34, 1.5, r + 0.05)
            m.cyl("sandbag", (0, 1.65, 0), r + 0.45, 1.5, 14, r2=0.05, tint=hexc("a88c4c"))
            m.cyl("wood", (0, 3.05, 0), 0.1, 0.25, 6, tint=(0.4, 0.3, 0.2))

    shape = VAR[6:]
    if shape == "Green":                                                                    # houses about a green with its pond
        m.polygon("turf", [(math.cos(math.tau * k / 18) * 3.7, math.sin(math.tau * k / 18) * 3.0) for k in range(18)], 0.19, tint=hexc("7fa05a"))
        yard(0, 0, 11.5, 10.5)
        m.polygon("turf", [(math.cos(math.tau * k / 18) * 3.7, math.sin(math.tau * k / 18) * 3.0) for k in range(18)], 0.24, thick=0.04, tint=hexc("7fa05a"))
        m.polygon("paint", [(-0.9 + math.cos(math.tau * k / 14) * 1.6, 0.2 + math.sin(math.tau * k / 14) * 1.1) for k in range(14)], 0.28, thick=0.03, tint=hexc("3f7f8c"))
        well(1.9, -0.6)
        for i, a in enumerate((20, 75, 128, 180, 232, 300)):
            t = math.radians(a + rng.uniform(-5, 5))
            r = rng.uniform(6.5, 7.1)
            x, z = math.cos(t) * r, math.sin(t) * r
            face = math.atan2(-x, -z) + rng.uniform(-0.2, 0.2)
            (barn if i == 4 else home)(x, z, face, *((3.4, 4.0, 2.5) if i == 4 else ()))
        stack(4.6, -7.6)
        cart(3.4, 3.2, 0.7)
        veg_plot(-8.4, 3.6, 1.8, 2.4, 0.4)
        washing(-2.0, 0.6, 9.2)
        for x, z, s in ((2.4, 1.5, 0.95), (-8.6, -3.6, 0.8), (8.8, -1.8, 0.75), (1.0, -8.6, 0.8), (5.8, 7.4, 0.7), (-4.8, 8.2, 0.7)):
            plant(x, z, s)
        beast(-3.0, 2.0, 1.0, False)
        beast(-2.2, 2.6, 2.4, False)
    elif shape == "Lane":                                                                   # one lane, a house and a long yard behind each gate
        m.box("earth", (-10.2, -0.2, -1.1), (10.2, 0.17, 1.1), tint=EARTH)
        for s in (-1, 1):
            x = -7.6
            for i in range(4):
                w = rng.uniform(3.2, 3.9)
                if s > 0 and i == 3:
                    barn(x + 1.0, 4.6, math.pi, 3.4, 4.4, 2.5)
                else:
                    home(x + w / 2 - 1.0, s * rng.uniform(3.1, 3.5), 0.0 if s < 0 else math.pi, w, 2.9)
                    if i % 2 == 0:
                        veg_plot(x + w / 2 - 1.0, s * 6.6, 2.4, 1.8)
                x += w + rng.uniform(0.6, 1.1)
            drystone([(-6.6, s * 8.0), (-2.2, s * 8.2), (2.4, s * 8.1), (6.4, s * 8.0)], 0.5)
        well(0.2, -1.9)
        stack(-3.0, 6.5)
        washing(1.4, 4.0, -6.6)
        cart(5.0, 0.5, 1.5)
        beast(3.6, 7.0, 0.4)
        for x, z, s in ((-8.9, 1.9, 0.8), (8.9, -2.0, 0.8), (-4.8, -6.8, 0.7), (5.4, -7.0, 0.7), (0.0, 6.6, 0.65), (-6.6, 6.8, 0.7)):
            plant(x, z, s)
    elif shape == "Ring":                                                                   # a family's huts about the night pen of its cattle
        yard(0, 0, 15.5, 15.0)
        n = 22
        for k in range(n):
            if k in (4, 5):
                continue                                                                    # the way in
            t = math.tau * k / n
            m.pipe("wood", (math.cos(t) * 3.1, -0.2, math.sin(t) * 3.1), (math.cos(t) * 3.2, rng.uniform(1.0, 1.35), math.sin(t) * 3.2), 0.07, 5, tint=(0.5, 0.4, 0.3))
            if k not in (3,):
                t2 = math.tau * (k + 1) / n
                for y in (0.45, 0.85):
                    m.pipe("wood", (math.cos(t) * 3.15, y, math.sin(t) * 3.15), (math.cos(t2) * 3.15, y + 0.05, math.sin(t2) * 3.15), 0.05, 4, tint=(0.5, 0.4, 0.3))
        for x, z, a in ((-1.2, 0.4, 0.4), (0.8, -1.0, 2.0), (0.4, 1.2, 4.0), (-0.8, -1.6, 5.2)):
            beast(x, z, a)
        for i in range(8):
            t = math.radians(18 + 45 * i + rng.uniform(-5, 5))
            r = rng.uniform(6.6, 7.4)
            hut(math.cos(t) * r, math.sin(t) * r, rng.uniform(1.15, 1.55), math.atan2(-math.cos(t), -math.sin(t)))
        for k in range(3):                                                                  # granaries on legs
            t = math.radians(62 + 118 * k)
            x, z = math.cos(t) * 4.9, math.sin(t) * 4.9
            for sx, sz in ((-0.3, -0.3), (0.3, -0.3), (-0.3, 0.3), (0.3, 0.3)):
                m.pipe("wood", (x + sx, -0.2, z + sz), (x + sx, 0.6, z + sz), 0.05, 4)
            m.cyl("plaster", (x, 0.6, z), 0.55, 1.0, 10, tint=WALLS[2])
            m.cyl("sandbag", (x, 1.55, z), 0.8, 0.8, 10, r2=0.04, tint=hexc("a88c4c"))
        for x, z, s in ((0.3, -9.0, 1.1), (-8.8, 4.2, 0.9), (8.4, 4.4, 0.8), (4.4, 0.4, 0.8)):
            plant(x, z, s)
    elif shape == "Hill":                                                                   # few houses, each on its own terrace
        for i, (x, z, a) in enumerate(((-4.8, -4.6, 0.5), (4.4, -5.2, -0.35), (5.6, 3.6, -1.3), (-5.4, 4.2, 1.1), (0.2, 0.0, 0.2))):
            yard(x, z + 0.3, 5.8, 5.2, a)
            (barn if i == 2 else home)(x, z, a, *((3.4, 4.2, 2.4) if i == 2 else ()))
        drystone([(-9.2, -1.6), (-6.0, -1.0), (-2.6, -2.2), (0.6, -3.4), (3.2, -2.2), (8.8, -1.2)])
        drystone([(-8.6, 7.0), (-4.6, 7.6), (-0.6, 6.0), (2.8, 7.2), (7.0, 7.6)])
        drystone([(-0.6, 6.0), (-1.4, 3.4), (-3.0, 1.6)])
        veg_plot(1.4, 4.6, 2.8, 1.8, 0.3)
        stack(8.2, 0.8)
        orchard(-1.0, -7.4, 3, 2, 1.6, 0.5)
        for x, z, a in ((2.2, 8.4, 0.5), (3.4, 8.2, 2.0), (0.8, 8.6, 1.1), (-8.0, 0.4, 0.9)):
            beast(x, z, a, False)
        for x, z, s in ((-8.8, -3.2, 0.9), (8.8, -3.4, 0.8), (-2.2, 8.4, 0.8), (3.0, 1.6, 0.7)):
            plant(x, z, s)
    else:                                                                                   # Farm: a house, a red barn, silos, a wind pump, a paddock
        yard(0.8, 0.6, 12.5, 9.0)
        villa(-5.4, 3.8, 0.5, 4.8, 3.9, 2)
        barn(3.6, -4.4, 0.0, 5.2, 6.6, 3.3, red=True)
        for x, z, h in ((7.6, -5.2, 6.4), (7.7, -2.6, 5.2)):
            m.cyl("metal", (x, -0.3, z), 1.1, h, 14, tint=(0.95, 0.95, 0.95))
            m.dome("metal", (x, h - 0.3, z), 1.12, 0.75, 14, 4, tint=(0.8, 0.82, 0.84))
        shed(-1.6, -5.8, 0.2, 2.8, 2.2)
        for sx in (-0.6, 0.6):                                                               # the wind pump
            for sz in (-0.6, 0.6):
                m.pipe("steel_dark", (-6.6 + sx, -0.2, -3.6 + sz), (-6.6, 6.4, -3.6), 0.05, 4)
        for k in range(12):
            t = math.tau * k / 12
            quads("metal", [q for q in ([(-6.6 + math.cos(t + u) * r, 6.5 + math.sin(t + u) * r, -3.2) for u, r in ((-0.1, 0.25), (-0.16, 1.15), (0.16, 1.15), (0.1, 0.25))],)] +
                  [[(-6.6 + math.cos(t + u) * r, 6.5 + math.sin(t + u) * r, -3.21) for u, r in ((0.1, 0.25), (0.16, 1.15), (-0.16, 1.15), (-0.1, 0.25))]], WH)
        slab("metal", (-6.62, 6.2, -5.0), (-6.58, 6.9, -3.9), hexc("a8372c"), back=True)
        m.cyl("metal", (-4.9, 0.0, -3.4), 0.9, 0.55, 14, tint=(0.8, 0.8, 0.8))
        m.cyl("paint", (-4.9, 0.5, -3.4), 0.8, 0.06, 14, tint=hexc("4a8a98"))
        rail([(0.4, 3.2), (8.4, 2.4), (7.2, 7.4), (1.0, 8.4), (0.4, 3.2)])
        for x, z, a in ((2.6, 5.0, 0.4), (4.8, 4.2, 2.2), (5.8, 6.0, 3.6), (3.4, 6.8, 5.0)):
            beast(x, z, a)
        stack(-0.6, -8.0)
        veg_plot(-8.4, 1.0, 1.8, 2.6, 0.2)
        fence(-8.0, -2.4, 7.4, gap=(-5.4, -4.4))
        park(-1.4, 2.4, 0.6)
        for x, z, s in ((-8.4, 5.4, 1.0), (-2.4, 5.8, 0.8), (-8.8, -1.0, 0.7), (0.2, -8.9, 0.6)):
            plant(x, z, s)
elif VAR == "villageCenter":
    m.cyl("turf", (0.0, 0.13, 2.0), 5.0, 0.04, 28, tint=hexc("6a9a50"))                                    # the village green
    chapel = dwelling(-0.4, -6.0, 6.6, 5.0, 8.0)
    chapel.__enter__()
    if STYLE in ("euro", "med", "us"):
        # the chapel with a bell tower
        m.box(STONE, (-3.4, 0.13, -8.4), (1.6, 4.0, -3.4), bevel=0.03, seg=1)
        gable_roof(m, -3.4, 1.6, -8.4, -3.4, 4.0, 2.2, overhang=0.35, role=roofrole("roof_slate"))
        for k in range(3):
            pts = [(math.cos(math.pi * j / 8) * 0.4, 2.1 + math.sin(math.pi * j / 8) * 0.4) for j in range(9)]
            wx = -2.8 + k * 1.5
            m.box("dark", (wx - 0.4, 1.0, -3.43), (wx + 0.4, 2.1, -3.4))
            m.hull("dark", [(wx + a, b, -3.43) for a, b in pts] + [(wx + a, b, -3.4) for a, b in pts])
            m.box(GLASS, (wx - 0.4, 1.0, -3.4), (wx + 0.4, 2.1, -3.37), tint=(1.8, 1.6, 1.2))
        door(-0.9, -3.4, 1.2, 2.2)
        m.box(STONE, (1.6, 0.13, -8.4), (3.6, 7.0, -6.4), bevel=0.03, seg=1)                                 # the tower
        for f in range(2):
            m.box("dark", (2.2, 5.0 + f * 0.0, -6.43), (3.0, 6.4, -6.4))
        m.hull(roofrole("roof_slate"), [(1.4, 7.0, -8.6), (3.8, 7.0, -8.6), (1.4, 7.0, -6.2), (3.8, 7.0, -6.2), (2.6, 9.4, -7.4)])
        m.pipe("gold", (2.6, 9.4, -7.4), (2.6, 10.2, -7.4), 0.04, 6)
        m.pipe("gold", (2.3, 10.0, -7.4), (2.9, 10.0, -7.4), 0.03, 5)
    elif STYLE == "asia":                                                                                       # a shrine with a torii gate and a stone lantern
        m.box(STONE, (-3.2, 0.13, -8.2), (1.2, 0.9, -3.8), bevel=0.03, seg=1)
        m.box("plaster", (-2.6, 0.9, -7.6), (0.6, 3.6, -4.4), bevel=0.03, seg=1, tint=hexc("f0ece0"))
        hip_roof(m, -2.6, 0.6, -7.6, -4.4, 3.6, 1.8, overhang=0.9, role="roof_slate")
        for k in range(4):
            m.pipe("paint", (-2.5 + k * 1.05, 0.9, -4.45), (-2.5 + k * 1.05, 3.5, -4.45), 0.09, 8, tint=hexc("a8322a"))
        m.box("dark", (-1.2, 0.9, -4.42), (-0.2, 2.6, -4.38))
        for sx in (-1, 1):
            m.pipe("paint", (-1.0 + sx * 1.6, 0.13, -2.4), (-1.0 + sx * 1.6, 3.0, -2.4), 0.14, 10, tint=hexc("a8322a"))
        m.box("paint", (-3.0, 3.0, -2.55), (1.0, 3.3, -2.25), tint=hexc("a8322a"))
        m.box("paint", (-3.3, 3.3, -2.6), (1.3, 3.5, -2.2), tint=hexc("1d252a"))
        m.cyl(STONE, (2.6, 0.13, -3.0), 0.2, 1.0, 8)
        m.box(STONE, (2.35, 1.13, -3.25), (2.85, 1.55, -2.75), bevel=0.03, seg=1)
        m.box("glow_warm", (2.45, 1.2, -3.15), (2.75, 1.5, -2.85))
        hip_roof(m, 2.3, 2.9, -3.3, -2.7, 1.55, 0.35, overhang=0.15, role="roof_slate")
    else:                                                                                                         # a small mosque: a dome and a minaret
        m.box("plaster", (-3.4, 0.13, -8.4), (1.2, 3.8, -4.2), bevel=0.03, seg=1, tint=hexc("f0e8d8"))
        m.lathe("copper", (-1.1, 3.8, -6.3), [(0.0, 0.0), (2.0, 0.0), (1.9, 0.7), (1.3, 1.5), (0.6, 2.0), (0.0, 2.2)], 24)
        m.pipe("gold", (-1.1, 6.0, -6.3), (-1.1, 6.7, -6.3), 0.04, 6, r2=0.012)
        m.box("dark", (-1.6, 0.13, -4.22), (-0.6, 2.6, -4.18))
        for k in range(3):
            m.box("dark", (-3.0 + k * 1.6 - 0.35, 1.2, -4.22), (-3.0 + k * 1.6 + 0.35, 2.6, -4.18))
        m.cyl("plaster", (2.4, 0.13, -4.6), 0.55, 6.0, 14, tint=hexc("f0e8d8"), r2=0.45)
        m.tube(STONE, (2.4, 6.1, -4.6), 0.8, 0.45, 0.2, 14)
        m.cyl("copper", (2.4, 6.3, -4.6), 0.5, 1.8, 14, r2=0.0)
        m.pipe("gold", (2.4, 8.1, -4.6), (2.4, 8.7, -4.6), 0.03, 5, r2=0.01)
    chapel.__exit__()
    # the inn
    house(6.0, -4.6, -0.3, 5.0, 3.8, 2, wall=hexc("d8c4a8"), roof="roof_tile", flh=2.8)
    m.box("paint", (4.4, 2.8, -2.5), (6.6, 3.5, -2.45), tint=hexc("c0392b"))
    for p in ((-7.2, -1.0, 0.5), (-6.6, 4.2, math.pi / 2 + 0.2)):
        house(p[0], p[1], p[2], 4.0, 3.4, 1, roof="roof_tile")
    house(7.0, 3.6, -math.pi / 2 - 0.2, 4.0, 3.4, 2, roof="roof_tile")
    m.cyl(STONE, (0.0, 0.13, 1.6), 0.7, 0.7, 14)                                                          # the well
    for sx in (-0.6, 0.6):
        m.pipe("wood", (sx, 0.83, 1.6), (sx, 2.0, 1.6), 0.05, 6)
    m.hull(roofrole("roof_tile"), [(-0.9, 2.0, 1.1), (0.9, 2.0, 1.1), (-0.9, 2.0, 2.1), (0.9, 2.0, 2.1), (0.0, 2.6, 1.1), (0.0, 2.6, 2.1)])
    if STYLE in ("euro", "med", "us"):
        m.box(STONE, (-0.5, 0.13, 4.6), (0.5, 0.4, 5.6), bevel=0.02, seg=1)                                  # a market cross
        m.box(STONE, (-0.35, 0.4, 4.75), (0.35, 0.7, 5.45), bevel=0.02, seg=1)
        m.pipe(STONE, (0.0, 0.7, 5.1), (0.0, 2.4, 5.1), 0.12, 8)
        m.box(STONE, (-0.5, 1.7, 5.02), (0.5, 1.9, 5.18), bevel=0.02, seg=1)
    for k in range(6):
        a = math.radians(30 + 60 * k)
        lamp(m, math.cos(a) * 9.6, math.sin(a) * 9.6)
    for p in ((-3.4, 7.6), (3.4, 7.8), (-8.0, 6.6), (8.0, 6.6), (-8.0, -5.6), (3.9, 0.2)):
        plant(p[0], p[1])
    for sx in (-1, 1):
        bench(m, sx * 3.0, 2.0, math.pi / 2)
    flagpole(m, 4.6, 3.4, 8.0)
m.finish(out)
