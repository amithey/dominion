"""Parts for the Blender-made civic buildings: the hex plaza with lawns, paths, trees and lamps; window banks; columns, pediments,
steps, hipped roofs, a clock tower, flags. Game coordinates; the plaza top is y 0.1."""
import math
import random
import bmesh
from mathutils import Matrix, Vector
from bl_kit import P, hexc

CONC = "wall_concrete"
STONE, PLASTER, BRICK, SLATE, TILE, COPPER = "stone", "plaster", "brick", "roof_slate", "roof_tile", "copper"
GLASS, METAL, DARK = "glass", "metal", "steel_dark"


def ground(m, lawns=True, pave=hexc("d8d4c8")):
    """District ground and lawns are rendered seamlessly on the terrain-conforming pad by district.gdshader."""
    return


def tree(m, x, z, h=2.0, s=1.0):
    """A broadleaf tree: a leaning, forking trunk under a crown of ragged clumps, light on top and dark beneath."""
    r = math.hypot(x, z)
    if r > 8.3:
        x, z = x * 8.3 / r, z * 8.3 / r
    rng = random.Random(int(x * 91.0) * 7919 + int(z * 57.0) + 13)
    lean = (rng.uniform(-0.18, 0.18) * s, rng.uniform(-0.18, 0.18) * s)
    fork = (x + lean[0], 0.15 + h * 0.62, z + lean[1])
    m.pipe("wood", (x, -0.25, z), fork, 0.17 * s, 7, r2=0.11 * s, tint=(0.52, 0.45, 0.38))
    hue = rng.choice(((0.30, 0.42, 0.20), (0.36, 0.44, 0.18), (0.25, 0.38, 0.21), (0.42, 0.45, 0.20)))
    clumps = [(0.0, 0.55, 0.0, 0.80)]
    for k in range(6):
        a = math.tau * k / 6 + rng.uniform(-0.4, 0.4)
        d = rng.uniform(0.55, 0.85)
        clumps.append((math.cos(a) * d, rng.uniform(-0.15, 0.35), math.sin(a) * d, rng.uniform(0.48, 0.66)))
    clumps.append((rng.uniform(-0.3, 0.3), 1.05, rng.uniform(-0.3, 0.3), 0.55))
    for k, (cx, cy, cz, cr) in enumerate(clumps):
        c = (x + lean[0] + cx * s, 0.2 + h + cy * s, z + lean[1] + cz * s)
        if k in (1, 3, 5):
            m.pipe("wood", fork, (c[0], c[1] - cr * s * 0.4, c[2]), 0.075 * s, 5, r2=0.04 * s, tint=(0.52, 0.45, 0.38))
        clump(m, c, cr * s, rng, hue, 0.2 + h - 0.4 * s, 2.0 * s)


def clump(m, c, r, rng, hue, low=None, rise=2.0):
    """One ragged mass of leaves: a sphere pushed in and out, its faces lighter the higher and the more upward they look."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    a, b, e = rng.uniform(0, 6), rng.uniform(0, 6), rng.uniform(0, 6)
    for v in bm.verts:
        p = v.co.copy()
        k = 1.0 + 0.13 * math.sin(p.x * 5.1 + a) * math.cos(p.y * 4.7 + b) + 0.12 * math.sin(p.z * 6.3 + e + p.x * 2.0) + rng.uniform(-0.13, 0.13)
        v.co = Vector((p.x * r * k, p.y * r * k, p.z * r * k * 0.82))
    shades = {}
    for f in bm.faces:
        n = f.calc_center_median().normalized().z
        height = 0.0 if low is None else min(1.0, max(0.0, (c[1] + f.calc_center_median().z - low) / rise))
        shades.setdefault(min(4, int((0.35 + 0.35 * n + 0.45 * height + rng.uniform(-0.12, 0.12)) * 5)), []).append(f)
    # (one tone per part: the kit tints whole parts, so the crown goes in shade by shade)
    for tone, faces in shades.items():
        part = bmesh.new()
        seen = {}
        for f in faces:
            vs = []
            for v in f.verts:
                if v not in seen:
                    seen[v] = part.verts.new(v.co)
                vs.append(seen[v])
            part.faces.new(vs)
        k = 0.26 + 0.10 * max(0, tone)
        m.add("leaf", part, Matrix.Translation(P(*c)), tuple(q * k for q in hue))
        part.free()
    bm.free()


def lamp(m, x, z, h=3.6):
    if math.hypot(x, z) > 8.8:
        return
    m.pipe(DARK, (x, -0.25, z), (x, h, z), 0.04, 6)
    m.pipe(DARK, (x, h, z), (x + 0.4, h + 0.1, z), 0.03, 5)
    m.box("glow_warm", (x + 0.3, h - 0.04, z - 0.12), (x + 0.6, h, z + 0.12))
    m.cyl(DARK, (x, 0.08, z), 0.1, 0.28, 8)


def bench(m, x, z, yaw=0.0):
    m.box("wood", (x - 0.7, 0.45, z - 0.2), (x + 0.7, 0.5, z + 0.2), yaw=yaw, about=(x, 0, z))
    m.box("wood", (x - 0.7, 0.7, z - 0.22), (x + 0.7, 0.9, z - 0.18), yaw=yaw, about=(x, 0, z))
    for sx in (-0.6, 0.6):
        m.box(DARK, (x + sx - 0.03, 0.13, z - 0.18), (x + sx + 0.03, 0.5, z + 0.18), yaw=yaw, about=(x, 0, z))


def window(m, x, y, z, w=0.9, h=1.4, facing=1, frame="trim", arch=False):
    """A window on a wall facing +z (facing=1) or -z: a deep reveal, glass, glazing bars, a stone surround, and here and there a blind
    let down part of the way."""
    f = facing
    pale = (1.32, 1.30, 1.24)
    m.box("dark", (x - w / 2, y, z - 0.02 * f), (x + w / 2, y + h, z + 0.0))
    m.box(GLASS, (x - w / 2, y, z + 0.0), (x + w / 2, y + h, z + 0.03 * f))
    m.box("wall_concrete", (x - w / 2 - 0.16, y - 0.09, z), (x + w / 2 + 0.16, y, z + 0.2 * f), bevel=0.015, seg=1, tint=pale)          # sill
    m.box("wall_concrete", (x - w / 2 - 0.14, y + h, z), (x + w / 2 + 0.14, y + h + 0.15, z + 0.15 * f), bevel=0.015, seg=1, tint=pale)   # lintel
    m.box("wall_concrete", (x - 0.022, y, z + 0.0), (x + 0.022, y + h, z + 0.055 * f), tint=pale)
    m.box("wall_concrete", (x - w / 2, y + h * 0.62, z + 0.0), (x + w / 2, y + h * 0.62 + 0.04, z + 0.055 * f), tint=pale)
    if str(m.name).startswith("homes_"):
        return
    for s in (-1, 1):
        a, b = x + s * w / 2, x + s * (w / 2 + 0.1)
        m.box("wall_concrete", (min(a, b), y, z), (max(a, b), y + h, z + 0.1 * f), tint=pale)
    chance = math.sin(x * 12.9898 + y * 78.233 + z * 37.7 + m.matrix_seed()) * 43758.5453
    chance -= math.floor(chance)
    if chance < 0.42:
        drop = h * (0.2 + chance * 1.1)
        m.box("plaster", (x - w / 2 + 0.03, y + h - drop, z), (x + w / 2 - 0.03, y + h - 0.02, z + 0.036 * f), tint=(0.62, 0.60, 0.55))


def column(m, x, z, y0, y1, r=0.28, role=STONE):
    """A fluted column that swells a little and tapers, on a moulded base, under a capital with its scrolls and slab."""
    m.box(role, (x - r * 1.45, y0, z - r * 1.45), (x + r * 1.45, y0 + 0.14, z + r * 1.45), bevel=0.02, seg=1)
    H = y1 - y0
    m.lathe(role, (x, y0 + 0.14, z), [(0.0, 0.0), (r * 1.34, 0.0), (r * 1.38, 0.07), (r * 1.2, 0.13), (r * 1.22, 0.19), (r * 1.0, 0.26), (r * 1.0, H * 0.35), (r * 0.94, H * 0.62), (r * 0.84, H - 0.62),
                                    (r * 0.95, H - 0.58), (r * 0.86, H - 0.53), (r * 1.22, H - 0.30), (0.0, H - 0.30)], 14)
    for k in range(10):
        a = math.tau * k / 10
        m.pipe("dark", (x + math.cos(a) * r * 0.985, y0 + 0.5, z + math.sin(a) * r * 0.985), (x + math.cos(a) * r * 0.835, y1 - 0.6, z + math.sin(a) * r * 0.835), 0.014, 3)
    for s in (-1, 1):                                                                       # the scrolls, seen from the front
        m.pipe(role, (x + s * r * 1.08, y1 - 0.25, z - r * 1.1), (x + s * r * 1.08, y1 - 0.25, z + r * 1.2), 0.1, 8)
    m.box(role, (x - r * 1.4, y1 - 0.15, z - r * 1.4), (x + r * 1.4, y1, z + r * 1.4), bevel=0.02, seg=1)


def pediment(m, x0, x1, y, z, rise, depth, role=STONE):
    """A triangular pediment over a portico with a tympanum, on a wall facing +z."""
    xm = (x0 + x1) / 2
    m.hull(role, [(x0, y, z), (x1, y, z), (xm, y + rise, z), (x0, y, z - depth), (x1, y, z - depth), (xm, y + rise, z - depth)])
    m.hull(role, [(x0 + 0.25, y + 0.15, z + 0.05), (x1 - 0.25, y + 0.15, z + 0.05), (xm, y + rise - 0.2, z + 0.05), (x0 + 0.25, y + 0.15, z - 0.2), (x1 - 0.25, y + 0.15, z - 0.2), (xm, y + rise - 0.2, z - 0.2)], tint=(0.85, 0.85, 0.85))
    m.box(role, (x0 - 0.15, y - 0.25, z - depth), (x1 + 0.15, y, z + 0.25), bevel=0.03, seg=1)      # the entablature
    m.hull(role, [(x0 - 0.2, y, z + 0.25), (x1 + 0.2, y, z + 0.25), (xm, y + rise + 0.1, z + 0.25), (x0 - 0.2, y, z + 0.1), (x1 + 0.2, y, z + 0.1), (xm, y + rise + 0.1, z + 0.1)], tint=(1.1, 1.1, 1.1))
    n = max(4, int((x1 - x0) / 0.36))
    for k in range(n + 1):                                                                    # dentils under the cornice and up the two rakes
        x = x0 + 0.1 + (x1 - x0 - 0.2) * k / n
        m.box(role, (x - 0.075, y - 0.38, z + 0.02), (x + 0.075, y - 0.25, z + 0.17))
        up = rise * (1 - abs(2 * k / n - 1))
        if 0 < k < n and up > 0.3:
            m.box(role, (x - 0.06, y + up - 0.24, z + 0.06), (x + 0.06, y + up - 0.12, z + 0.2))


def steps(m, x0, x1, z, n=5, rise=0.16, run=0.4, role=STONE):
    """A flight of steps rising towards the building at z (+z is down the flight); each tread a little wider than the one above."""
    for i in range(n):
        top = 0.1 + rise * (n - i)
        m.box(role, (x0 - i * 0.12, 0.1, z + i * run), (x1 + i * 0.12, top, z + (i + 1) * run), bevel=0.015, seg=1)


def hip_roof(m, x0, x1, z0, z1, y, rise, overhang=0.4, role=SLATE, ridge_len=None):
    """A hipped roof over x0..x1 and z0..z1 at height y, ridge along x."""
    a, b = x0 - overhang, x1 + overhang
    c, d = z0 - overhang, z1 + overhang
    inset = (d - c) / 2
    rl = ridge_len if ridge_len is not None else 0.0
    m.hull(role, [(a, y, c), (b, y, c), (a, y, d), (b, y, d), (a + inset, y + rise, (c + d) / 2), (b - inset, y + rise, (c + d) / 2)])
    m.box("wall_concrete", (a, y - 0.12, c), (b, y, d), bevel=0.03, seg=1, tint=(1.2, 1.2, 1.2))     # the eaves
    zm = (c + d) / 2
    dark = (0.78, 0.76, 0.74)
    for sx, ex, px in ((-1, a, a + inset), (1, b, b - inset)):                                     # hip and ridge tiles
        for ez in (c, d):
            m.pipe(role, (ex, y + 0.02, ez), (px, y + rise + 0.02, zm), 0.075, 5, tint=dark)
    m.pipe(role, (a + inset, y + rise + 0.03, zm), (b - inset, y + rise + 0.03, zm), 0.09, 5, tint=dark)
    _rainwater(m, x0, x1, z0, z1, a, b, c, d, y)


def _rainwater(m, x0, x1, z0, z1, a, b, c, d, y):
    """Gutters under the eaves and a downpipe at each corner of the walls."""
    if str(m.name).startswith("homes_"):
        return
    for ez, wz, f in ((d, z1, 1), (c, z0, -1)):
        m.pipe(METAL, (a, y - 0.05, ez + f * 0.06), (b, y - 0.05, ez + f * 0.06), 0.075, 6)
        for wx in (x0 + 0.18, x1 - 0.18):
            m.pipe(METAL, (wx, y - 0.08, ez + f * 0.06), (wx, y - 0.45, wz + f * 0.08), 0.05, 5)
            m.pipe(METAL, (wx, y - 0.45, wz + f * 0.08), (wx, 0.2, wz + f * 0.08), 0.05, 6)


def gable_roof(m, x0, x1, z0, z1, y, rise, overhang=0.35, role=SLATE):
    a, b = x0 - overhang, x1 + overhang
    c, d = z0 - overhang, z1 + overhang
    zm = (c + d) / 2
    m.hull(role, [(a, y, c), (b, y, c), (a, y + rise, zm), (b, y + rise, zm), (a, y, zm), (b, y, zm)])
    m.hull(role, [(a, y, d), (b, y, d), (a, y + rise, zm), (b, y + rise, zm), (a, y, zm), (b, y, zm)])
    m.pipe("metal", (a, y + rise, zm), (b, y + rise, zm), 0.06, 6)
    _rainwater(m, x0, x1, z0, z1, a, b, c, d, y)


def flagpole(m, x, z, h=7.0):
    m.pipe(METAL, (x, 0.13, z), (x, h, z), 0.05, 8)
    m.cyl(DARK, (x, 0.13, z), 0.18, 0.2, 10)
    m.cyl("gold", (x, h, z), 0.08, 0.1, 8)
    m.box("banner", (x + 0.02, h - 1.3, z), (x + 0.04, h - 0.2, z + 1.5))
