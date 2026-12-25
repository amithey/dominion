"""What makes a building look lived in and looked after: roofs with felt, parapets and machinery, gutters and downpipes, clipped
hedges, iron railings, earth-filled defences, camouflage netting, weathered rock. Game coordinates in metres; the yard is at y 0.1."""
import math
import random

import bmesh
from bl_kit import P, hexc
from bl_parts import METAL, DARK, lattice
from bl_plant import air_unit, ladder, parapet, rail, roof_gear, vent, CONC, CLAD, GLASS, PAINT, GREY, WHITE, YELLOW

FELT = (1.25, 1.22, 1.18)


def fbm(x, z, seed=0.0, octaves=4):
    """Smooth value noise in about -1..1, the same on every run."""
    def h(i, j):
        n = math.sin(i * 127.1 + j * 311.7 + seed * 74.7) * 43758.5453
        return n - math.floor(n)
    total, amp, norm = 0.0, 1.0, 0.0
    for _ in range(octaves):
        i, j = math.floor(x), math.floor(z)
        u, v = x - i, z - j
        u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
        total += amp * ((h(i, j) * (1 - u) + h(i + 1, j) * u) * (1 - v) + (h(i, j + 1) * (1 - u) + h(i + 1, j + 1) * u) * v)
        norm += amp
        amp *= 0.5
        x, z = x * 2.03 + 11.3, z * 2.03 + 5.7
    return total / norm * 2.0 - 1.0


def rock(m, x0, x1, z0, z1, f, nx, nz, role="stone", tint=(0.62, 0.58, 0.53), base=0.1, seed=0.0, facing=1.0):
    """A rock face as a height field f(x, z): broken triangles, ledges light on top, dark in the clefts. f under -0.4 is left out."""
    pts = [[(x0 + (x1 - x0) * i / nx + 0.32 * (x1 - x0) / nx * fbm(i * 0.9, j * 0.9, seed + 3), z0 + (z1 - z0) * j / nz + 0.32 * (z1 - z0) / nz * fbm(i * 0.9, j * 0.9, seed + 8)) for i in range(nx + 1)] for j in range(nz + 1)]
    ys = [[f(*p) for p in row] for row in pts]
    tones = {}
    for j in range(nz):
        for i in range(nx):
            c = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            if max(ys[b][a] for a, b in c) < -0.4:
                continue
            halves = ((0, 3, 2), (0, 2, 1)) if (i + j) % 2 else ((0, 3, 1), (1, 3, 2))
            for tri in halves:
                q = [P(pts[c[t][1]][c[t][0]][0], base + ys[c[t][1]][c[t][0]], pts[c[t][1]][c[t][0]][1]) for t in tri]
                n = (q[1] - q[0]).cross(q[2] - q[0])
                if n.length < 1e-7:
                    continue
                up = abs(n.normalized().z)
                k = 0.62 + 0.42 * up + 0.16 * fbm(i * 0.35, j * 0.5, seed + 20)
                if n.z < 0:
                    q.reverse()
                tones.setdefault(max(4, min(12, int(k * 10))), []).append(q)
    for tone, tris in tones.items():
        bm = bmesh.new()
        seen = {}
        for q in tris:
            vs = []
            for v in q:
                key = (round(v.x, 4), round(v.y, 4), round(v.z, 4))
                if key not in seen:
                    seen[key] = bm.verts.new(v)
                vs.append(seen[key])
            try:
                bm.faces.new(vs)
            except ValueError:
                pass
        m.add(role, bm, None, tuple(t * tone / 10.0 for t in tint))
        bm.free()


def boulder(m, x, z, r, seed=0.0, tint=(0.60, 0.56, 0.51), role="stone"):
    rock(m, x - r, x + r, z - r, z + r, lambda px, pz: (r * 0.85 * max(0.0, 1.0 - ((px - x) ** 2 + (pz - z) ** 2) / (r * r)) ** 0.45 * (1.0 + 0.3 * fbm(px * 2.2, pz * 2.2, seed)) if (px - x) ** 2 + (pz - z) ** 2 < r * r else -0.12), 7, 7, role, tint, 0.05, seed)


def deck(m, x0, x1, z0, z1, y, rng, units=2, vents=3, sky=0, hatch=True, par=0.42, role=CONC, tint=(1, 1, 1), duct=True):
    """A flat roof: bitumen felt in strips, a parapet with its coping, drains, and the machinery that gathers there."""
    n = max(2, int((x1 - x0) / 1.6))
    for k in range(n):
        s = 1.0 + 0.10 * ((k * 7) % 3 - 1)
        m.box("asphalt", (x0 + (x1 - x0) * k / n, y, z0), (x0 + (x1 - x0) * (k + 1) / n, y + 0.05 + 0.008 * (k % 2), z1), tint=tuple(c * s for c in FELT))
    if par:
        parapet(m, x0, x1, z0, z1, y, par, role, 0.18, tint)
    roof_gear(m, x0 + 0.35, x1 - 0.35, z0 + 0.35, z1 - 0.35, y + 0.05, rng, units, vents, hatch, sky, duct)


def drain(m, x, z, y0, y1, role=METAL):
    """A downpipe with its hopper and shoe."""
    m.pipe(role, (x, y0, z), (x, y1, z), 0.055, 6)
    m.box(role, (x - 0.12, y1 - 0.18, z - 0.1), (x + 0.12, y1 + 0.04, z + 0.1))
    m.pipe(role, (x, y0, z), (x, y0 - 0.08, z + 0.16), 0.055, 6)
    for k in range(1, int((y1 - y0) / 1.6) + 1):
        m.box(role, (x - 0.08, y0 + k * 1.6 - 0.03, z - 0.09), (x + 0.08, y0 + k * 1.6 + 0.03, z + 0.07))


def corners(m, x0, x1, z0, z1, y0, y1):
    """Downpipes at the four corners of a block."""
    for x in (x0 + 0.16, x1 - 0.16):
        drain(m, x, z1 + 0.08, y0, y1)
        with m.frame((x, 0, z0), yaw=math.pi):
            drain(m, 0.0, 0.08, y0, y1)


def split_ac(m, x, y, z, yaw=0.0):
    """The outdoor half of an air conditioner on brackets, on a wall facing +z before the turn."""
    with m.frame((x, y, z), yaw=yaw):
        m.box(PAINT, (-0.38, 0.0, 0.08), (0.38, 0.5, 0.36), bevel=0.02, seg=1, tint=hexc("c9cbc6"))
        with m.frame((-0.1, 0.25, 0.365), pitch=math.pi / 2):
            m.cyl("dark", (0, 0, 0), 0.19, 0.012, 14)
            m.tube(METAL, (0, 0.008, 0), 0.2, 0.17, 0.02, 14)
        for sx in (-0.28, 0.28):
            m.box(DARK, (sx - 0.025, -0.06, 0.0), (sx + 0.025, 0.0, 0.36))
        m.pipe(DARK, (0.34, 0.1, 0.05), (0.34, -0.8, 0.05), 0.025, 4)


def hedge(m, a, b, h=0.7, rng=None, w=0.42):
    """A hedge from a to b (x, z): leafy masses grown into one another and cut roughly level."""
    from bl_civic import clump
    rng = rng or random.Random(int(a[0] * 31 + a[1] * 17))
    (ax, az), (bx, bz) = a, b
    n = max(1, int(math.hypot(bx - ax, bz - az) / (w * 1.15)))
    for i in range(n + 1):
        t = i / n
        clump(m, (ax + (bx - ax) * t, 0.05 + h * 0.5, az + (bz - az) * t), w * rng.uniform(0.95, 1.15), rng, (0.27, 0.37, 0.19), 0.0, h)


def bed(m, x, z, w, d, rng, h=0.3):
    """A planted bed in a low kerb: soil, shrubs, a few flowers."""
    from bl_civic import clump
    m.box(CONC, (x - w / 2, 0.05, z - d / 2), (x + w / 2, 0.1 + h, z + d / 2), bevel=0.03, seg=1)
    m.box("earth", (x - w / 2 + 0.12, 0.1 + h, z - d / 2 + 0.12), (x + w / 2 - 0.12, 0.12 + h, z + d / 2 - 0.12), tint=(0.55, 0.5, 0.45))
    for i in range(max(1, int(w / 0.75))):
        for j in range(max(1, int(d / 0.75))):
            cx, cz = x - w / 2 + 0.38 + i * 0.75, z - d / 2 + 0.38 + j * 0.75
            clump(m, (cx, 0.22 + h, cz), rng.uniform(0.22, 0.36), rng, rng.choice(((0.27, 0.37, 0.19), (0.36, 0.42, 0.2), (0.4, 0.26, 0.2))), 0.1 + h, 0.6)


def iron_fence(m, pts, h=1.9, step=0.32, plinth=0.45, role="stone", pier=3.2):
    """Iron railings with spear heads on a stone plinth between piers, along points (x, z)."""
    for (ax, az), (bx, bz) in zip(pts, pts[1:]):
        length = math.hypot(bx - ax, bz - az)
        with m.frame((ax, 0, az), yaw=-math.atan2(bz - az, bx - ax)):
            m.box(role, (0, 0.0, -0.14), (length, 0.1 + plinth, 0.14), bevel=0.02, seg=1)
            for y in (0.1 + plinth + 0.12, h - 0.25):
                m.box(DARK, (0, y, -0.02), (length, y + 0.04, 0.02))
            for k in range(1, int(length / step)):
                m.pipe(DARK, (k * step, 0.1 + plinth, 0), (k * step, h - 0.08, 0), 0.016, 4)
                m.pipe(DARK, (k * step, h - 0.08, 0), (k * step, h + 0.08, 0), 0.028, 4, r2=0.002)
            n = max(1, int(round(length / pier)))
            for k in range(n + 1):
                x = length * k / n
                m.box(role, (x - 0.2, 0.0, -0.2), (x + 0.2, h + 0.1, 0.2), bevel=0.02, seg=1)
                m.box(role, (x - 0.26, h + 0.1, -0.26), (x + 0.26, h + 0.22, 0.26), bevel=0.03, seg=1)


def hesco(m, x, z, n, yaw=0.0, rows=1, rng=None):
    """Earth-filled wire baskets in a row along x from (x, z)."""
    rng = rng or random.Random(5)
    s = 0.95
    with m.frame((x, 0.05, z), yaw=yaw):
        for r_ in range(rows):
            for k in range(n - r_):
                bx = k * s + r_ * s / 2
                y, h = r_ * 1.0, 1.0 + rng.uniform(-0.04, 0.04)
                t = rng.uniform(0.88, 1.08)
                m.box("sandbag", (bx + 0.02, y, -0.46), (bx + s - 0.02, y + h, 0.46), bevel=0.07, seg=2, tint=(0.66 * t, 0.66 * t, 0.62 * t))
                m.box("earth", (bx + 0.12, y + h - 0.02, -0.36), (bx + s - 0.12, y + h + 0.05, 0.36), bevel=0.04, seg=1, tint=(0.62 * t, 0.6 * t, 0.57 * t))
                for f in (-1, 1):
                    for q in range(1, 4):
                        m.box(METAL, (bx, y + q * 0.25 - 0.008, f * 0.47 - 0.01), (bx + s, y + q * 0.25 + 0.008, f * 0.47 + 0.01))
                    for q in range(4):
                        m.box(METAL, (bx + q * s / 3 - 0.008, y, f * 0.47 - 0.01), (bx + q * s / 3 + 0.008, y + h, f * 0.47 + 0.01))


def barriers(m, x, z, n, yaw=0.0):
    """Precast concrete road barriers end to end along x."""
    with m.frame((x, 0.08, z), yaw=yaw):
        for k in range(n):
            a, b = k * 1.55 + 0.03, k * 1.55 + 1.5
            m.hull(CONC, [(px, y, s * w) for px in (a, b) for s in (-1, 1) for y, w in ((0.0, 0.3), (0.16, 0.28), (0.38, 0.13), (0.85, 0.09))], tint=(1.0 - 0.07 * (k % 2),) * 3)


def netting(m, x0, x1, z0, z1, h, seed=0.0, skirt=0.55):
    """Camouflage netting sagging between poles, its edges pulled down to pegs."""
    nx, nz = max(6, int((x1 - x0) * 2.2)), max(6, int((z1 - z0) * 2.2))
    e = skirt
    gx, gz = max(1, round((x1 - x0) / 2.6)), max(1, round((z1 - z0) / 2.6))

    def y(x, z):
        out = max(x0 - x, x - x1, z0 - z, z - z1, 0.0)
        cx, cz = min(max(x, x0), x1), min(max(z, z0), z1)
        sag = abs(math.sin(math.pi * gx * (cx - x0) / (x1 - x0))) * 0.5 + abs(math.sin(math.pi * gz * (cz - z0) / (z1 - z0))) * 0.5
        return h - 0.42 * sag - (out / e) * h * 0.42 + 0.05 * fbm(x * 2.4, z * 2.4, seed)
    m.grid("net", x0 - e, x1 + e, z0 - e, z1 + e, y, nx, nz)
    m.grid("net", x0 - e, x1 + e, z0 - e, z1 + e, lambda x, z: y(x, z) - 0.02, nx, nz, tint=(0.7, 0.7, 0.7))
    for i in range(gx + 1):
        for j in range(gz + 1):
            px, pz = x0 + (x1 - x0) * i / gx, z0 + (z1 - z0) * j / gz
            m.pipe(DARK, (px, 0.0, pz), (px, h + 0.05, pz), 0.035, 5)
    for i, sx in ((x0, -1), (x1, 1)):
        for j, sz in ((z0, -1), (z1, 1)):
            m.wire(DARK, [(i, h, j), (i + sx * 1.3, 0.08, j + sz * 1.3)], 0.01, 4)


def bank(m, x0, x1, z0, z1, h, seed=0.0, side="+x", tint=(0.52, 0.62, 0.38), role="turf"):
    """Earth heaped against a wall. `side` is the way it slopes down; the far end corners round off."""
    along_x = side in ("+z", "-z")
    def f(x, z):
        u = (x - x0) / (x1 - x0)
        v = (z - z0) / (z1 - z0)
        if side == "+x":
            d, s = u, v
        elif side == "-x":
            d, s = 1 - u, v
        elif side == "+z":
            d, s = v, u
        else:
            d, s = 1 - v, u
        s = abs(2 * s - 1)
        e = 1.0 - max(d, 0.0) ** 1.15 - max(0.0, s - 0.55) ** 2 * 3.4
        return h * min(1.0, max(e, -0.35) * 1.25) + 0.12 * fbm(x * 1.3, z * 1.3, seed) * min(1.0, max(e, 0.0) * 4)
    m.grid(role, x0, x1, z0, z1, f, max(6, int((x1 - x0) * 3)), max(6, int((z1 - z0) * 3)), base=0.02, tint=tint)


def vault_end(m, cx, z, hw, y0, rise, role=CLAD, tint=(1, 1, 1), t=0.08):
    """The curved wall that closes the end of a barrel vault, with its glazed fan light."""
    arc = [(cx + hw * math.cos(math.pi * k / 16), y0 + rise * math.sin(math.pi * k / 16)) for k in range(17)]
    m.hull(role, [(x, y, z + s) for x, y in arc for s in (-t, t)], tint=tint)
    for k in range(-2, 3):
        x = cx + k * hw * 0.3
        top = y0 + rise * math.sqrt(max(0.0, 1 - (abs(k) * 0.3 + 0.13) ** 2)) - 0.16
        if top > y0 + 0.25:
            for s in (-1, 1):
                m.box("dark", (x - hw * 0.12, y0 + 0.12, z + s * (t + 0.005) - 0.01), (x + hw * 0.12, top, z + s * (t + 0.005) + 0.01))
                m.box(GLASS, (x - hw * 0.11, y0 + 0.15, z + s * (t + 0.02) - 0.01), (x + hw * 0.11, top - 0.03, z + s * (t + 0.02) + 0.01))


def seam_vault(m, cx, z0, z1, hw, y0, rise, step=0.45, role=CLAD, tint=(1, 1, 1), ribs=16, thick=0.12):
    """A barrel roof in standing-seam sheet: the sheets differ a little in tone, a seam stands between each."""
    n = max(2, int((z1 - z0) / step))
    for k in range(n):
        a, b = z0 + (z1 - z0) * k / n, z0 + (z1 - z0) * (k + 1) / n
        s = 1.0 - 0.07 * ((k * 5) % 3)
        m.vault(role, cx, a, b, hw, y0, rise, ribs, thick=thick, tint=tuple(c * s for c in tint))
        if k:
            pts = [(cx + (hw + 0.02) * math.cos(math.pi * j / ribs), y0 + (rise + 0.02) * math.sin(math.pi * j / ribs), a) for j in range(ribs + 1)]
            for p, q in zip(pts, pts[1:]):
                m.pipe(role, p, q, 0.028, 3, tint=tuple(c * 0.85 for c in tint))


def control_cab(m, x, z, h, r=1.45, shaft=0.85, y0=0.05, tint=(1.12, 1.10, 1.05)):
    """A control tower: an eight-sided shaft with a stair window, a flared head, a glass cab leaning outward, a gallery with a rail,
    aerials and a beacon on the roof."""
    n = 8
    ring = lambda rr, y: [(x + math.cos(math.tau * (k + 0.5) / n) * rr, y, z + math.sin(math.tau * (k + 0.5) / n) * rr) for k in range(n)]
    m.hull(CONC, ring(shaft * 1.15, y0) + ring(shaft, y0 + 0.9), tint=tint)
    m.hull(CONC, ring(shaft, y0 + 0.9) + ring(shaft * 0.94, h - 0.9), tint=tint)
    for k in range(1, int((h - 1.6) / 1.3) + 1):
        y = y0 + 0.9 + k * 1.3
        m.hull(CONC, ring(shaft + 0.03, y) + ring(shaft + 0.03, y + 0.05), tint=tuple(c * 0.7 for c in tint))
    m.box("dark", (x - 0.14, y0 + 2.2, z + shaft * 0.88), (x + 0.14, h - 1.1, z + shaft * 0.94))
    m.box(GLASS, (x - 0.11, y0 + 2.25, z + shaft * 0.92), (x + 0.11, h - 1.15, z + shaft * 0.96))
    m.box(DARK, (x - 0.4, y0, z + shaft), (x + 0.4, y0 + 2.0, z + shaft * 1.12))
    m.hull(CONC, ring(shaft * 0.94, h - 0.95) + ring(r * 1.02, h - 0.12), tint=tint)
    m.hull(METAL, ring(r * 1.42, h - 0.12) + ring(r * 1.42, h - 0.04))
    loop = ring(r * 1.38, 0)
    rail(m, [(p[0], p[2]) for p in loop + loop[:1]], h - 0.04, 0.85, 0.018, 0.7)
    m.hull(CONC, ring(r, h - 0.05) + ring(r * 1.02, h + 0.55), tint=tuple(c * 0.92 for c in tint))
    m.hull("dark", ring(r * 0.96, h + 0.55) + ring(r * 1.14, h + 1.75))
    a, b = ring(r * 1.0, h + 0.55), ring(r * 1.18, h + 1.75)
    for k in range(n):
        j = (k + 1) % n
        m.hull(GLASS, [a[k], a[j], b[k], b[j], *[(x + (p[0] - x) * 0.98, p[1], z + (p[2] - z) * 0.98) for p in (a[k], a[j], b[k], b[j])]])
        m.pipe(METAL, a[k], b[k], 0.045, 5)
    m.hull(CONC, ring(r * 1.34, h + 1.75) + ring(r * 1.34, h + 1.92) + ring(r * 1.1, h + 2.02), tint=tuple(c * 0.85 for c in tint))
    air_unit(m, x - r * 0.4, h + 2.0, z, 0.8, 0.6, 0.55)
    for k, hh in enumerate((1.6, 2.3, 1.1)):
        m.pipe(METAL, (x + 0.35 + k * 0.3, h + 2.0, z - 0.45), (x + 0.35 + k * 0.3, h + 2.0 + hh, z - 0.45), 0.018, 4)
    m.cyl(METAL, (x + 0.3, h + 2.0, z + 0.35), 0.1, 0.35, 8)
    m.dome(PAINT, (x + 0.3, h + 2.35, z + 0.35), 0.28, 0.24, 12, 4, tint=WHITE)
    m.cyl("glow_red", (x + 0.65, h + 4.3, z - 0.45), 0.06, 0.14, 8)


def floodlight(m, x, z, h=5.2, yaw=0.0):
    """A steel mast with a pair of lamp heads tipped to the yard."""
    m.pipe(METAL, (x, 0.0, z), (x, h, z), 0.07, 8, r2=0.045)
    m.cyl(CONC, (x, 0.0, z), 0.2, 0.3, 10)
    with m.frame((x, h, z), yaw=yaw):
        m.box(DARK, (-0.55, -0.02, -0.05), (0.55, 0.05, 0.05))
        for sx in (-0.38, 0.38):
            with m.frame((sx, 0.08, 0.02), pitch=0.55):
                m.box(DARK, (-0.17, 0.0, -0.12), (0.17, 0.26, 0.06), bevel=0.02, seg=1)
                m.box("glow_warm", (-0.14, 0.03, 0.06), (0.14, 0.23, 0.075))


def bins(m, x, z, n=2, yaw=0.0):
    """Wheeled refuse bins against a wall."""
    with m.frame((x, 0.08, z), yaw=yaw):
        for k in range(n):
            t = (hexc("4d5a50"), hexc("5a5f63"), hexc("4a5666"))[k % 3]
            m.hull(PAINT, [(k * 0.8 + a, y, b) for y, w in ((0.12, 0.26), (0.95, 0.33)) for a in (-w, w) for b in (-w, w)], tint=t)
            m.box(PAINT, (k * 0.8 - 0.36, 0.95, -0.36), (k * 0.8 + 0.36, 1.03, 0.38), bevel=0.02, seg=1, tint=tuple(c * 0.8 for c in t))


def dentils(m, x0, x1, y, z, step=0.42, role="stone", s=0.16):
    """The row of small blocks under a cornice on a wall facing +z."""
    n = int((x1 - x0) / step)
    for k in range(n + 1):
        x = x0 + (x1 - x0) * k / n
        m.box(role, (x - s / 2, y - s, z), (x + s / 2, y, z + s))


def rustic(m, x0, x1, y0, y1, z, step=0.55, role="dark"):
    """The deep joints of a rusticated stone wall facing +z."""
    n = max(1, int(round((y1 - y0) / step)))
    for k in range(1, n):
        y = y0 + (y1 - y0) * k / n
        m.box(role, (x0, y - 0.018, z - 0.02), (x1, y + 0.018, z + 0.008), tint=(1.6, 1.5, 1.4))


def pilaster(m, x, z, y0, y1, w=0.42, role="stone", tint=(1, 1, 1)):
    """A flat column on a wall facing +z, with a base and a capital."""
    m.box(role, (x - w / 2, y0, z), (x + w / 2, y1, z + 0.14), bevel=0.015, seg=1, tint=tint)
    m.box(role, (x - w * 0.62, y0, z), (x + w * 0.62, y0 + 0.3, z + 0.2), bevel=0.02, seg=1, tint=tint)
    m.box(role, (x - w * 0.62, y1 - 0.24, z), (x + w * 0.62, y1, z + 0.22), bevel=0.03, seg=1, tint=tint)


def chimney(m, x, z, y0, y1, role="brick", pots=2):
    m.box(role, (x - 0.38, y0, z - 0.28), (x + 0.38, y1, z + 0.28), bevel=0.015, seg=1)
    m.box("stone", (x - 0.46, y1, z - 0.36), (x + 0.46, y1 + 0.12, z + 0.36), bevel=0.02, seg=1)
    for k in range(pots):
        m.cyl("roof_tile", (x - 0.18 + k * 0.36, y1 + 0.12, z), 0.11, 0.35, 8, r2=0.085)


def paved(m, x0, x1, z0, z1, rng, y=0.1, size=1.1, role="pavers"):
    """Paving in slabs, no two quite the same tone, a few sunk."""
    nx, nz = max(1, int((x1 - x0) / size)), max(1, int((z1 - z0) / size))
    for i in range(nx):
        for j in range(nz):
            t = rng.uniform(0.86, 1.02)
            m.box(role, (x0 + (x1 - x0) * i / nx + 0.012, y - 0.05, z0 + (z1 - z0) * j / nz + 0.012), (x0 + (x1 - x0) * (i + 1) / nx - 0.012, y + 0.05 + rng.uniform(-0.01, 0.006), z0 + (z1 - z0) * (j + 1) / nz - 0.012), tint=(t, t, t * 0.98))


def sides(m, x0, x1, z0, z1, which="flrb"):
    """Each wanted side of a block in turn (front, left, right, back) as (frame, length): inside the frame the wall faces +z at z 0
    and runs from -length/2 to length/2."""
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    for s in which:
        if s == "f":
            yield m.frame((cx, 0, z1)), x1 - x0
        elif s == "b":
            yield m.frame((cx, 0, z0), yaw=math.pi), x1 - x0
        elif s == "r":
            yield m.frame((x1, 0, cz), yaw=math.pi / 2), z1 - z0
        else:
            yield m.frame((x0, 0, cz), yaw=-math.pi / 2), z1 - z0


def quoins(m, x0, x1, z0, z1, y0, y1, role="stone", tint=(1, 1, 1), h=0.46):
    """Dressed blocks, long and short in turn, up the four corners of a wall."""
    n = max(1, int((y1 - y0) / (h + 0.05)))
    step = (y1 - y0) / n
    for x, sx in ((x0, -1), (x1, 1)):
        for z, sz in ((z0, -1), (z1, 1)):
            for k in range(n):
                a, b = (0.56, 0.34) if k % 2 else (0.34, 0.56)
                xs, zs = sorted((x + sx * 0.055, x - sx * a)), sorted((z + sz * 0.055, z - sz * b))
                t = 0.94 + 0.09 * ((k * 5 + sx) % 3) / 2
                m.box(role, (xs[0], y0 + k * step + 0.02, zs[0]), (xs[1], y0 + (k + 1) * step - 0.02, zs[1]), bevel=0.02, seg=1, tint=tuple(c * t for c in tint))


def cornice(m, x0, x1, z0, z1, y, role="stone", tint=(1, 1, 1), which="flrb", step=0.42, out=0.0):
    """Dentils and a thin moulding under the eaves on the wanted sides."""
    for fr, length in sides(m, x0, x1, z0, z1, which):
        with fr:
            dentils(m, -length / 2 + 0.12, length / 2 - 0.12, y, out, step, role)
            m.box(role, (-length / 2, y - 0.3, 0.0), (length / 2, y - 0.2, out + 0.09), tint=tint)


def windows(m, x0, x1, z0, z1, ys, w=0.9, h=1.5, step=1.8, which="lrb", inset=0.7):
    """Rows of windows on the wanted sides, evenly spread."""
    from bl_civic import window
    for fr, length in sides(m, x0, x1, z0, z1, which):
        n = max(1, int((length - 2 * inset) / step) + 1)
        with fr:
            for k in range(n):
                x = 0.0 if n == 1 else -length / 2 + inset + (length - 2 * inset) * k / (n - 1)
                for y in ys:
                    window(m, x, y, 0.0, w, h)


def curtain(m, length, y0, y1, storey, bay, glass, frame, rng, blinds=0.22, role=CLAD):
    """A curtain wall on a side facing +z (length centred on 0): spandrels, slim mullions, a transom, panes that differ a little as
    real glass does, blinds down behind some of them."""
    rows, cols = max(1, int(round((y1 - y0) / storey))), max(1, int(round(length / bay)))
    rh, cw = (y1 - y0) / rows, length / cols
    for r in range(rows):
        y = y0 + r * rh
        m.box(role, (-length / 2, y, 0.0), (length / 2, y + rh * 0.24, 0.05), tint=tuple(c * 0.86 for c in frame))
        m.box(role, (-length / 2, y + rh * 0.24, 0.0), (length / 2, y + rh * 0.27, 0.13), tint=frame)
        m.box("dark", (-length / 2, y + rh * 0.27, -0.01), (length / 2, y + rh, 0.012))
        for c in range(cols):
            x = -length / 2 + c * cw
            t = rng.uniform(0.72, 1.16)
            m.box(GLASS, (x + 0.05, y + rh * 0.28, 0.012), (x + cw - 0.05, y + rh - 0.03, 0.03), tint=tuple(g * t for g in glass))
            if rng.random() < blinds:
                m.box("plaster", (x + 0.06, y + rh * rng.uniform(0.45, 0.8), 0.03), (x + cw - 0.06, y + rh - 0.04, 0.036), tint=(0.5, 0.5, 0.48))
        m.box(METAL, (-length / 2, y + rh * 0.78, 0.0), (length / 2, y + rh * 0.8, 0.07))
    for c in range(cols + 1):
        x = -length / 2 + c * cw
        m.box(role, (x - 0.035, y0, 0.0), (x + 0.035, y1, 0.11), tint=frame)


# letters as strokes on a 2 wide x 4 high grid, y up
_S = {"A": "00-04 04-24 24-20 02-22", "B": "00-04 04-14 14-13 13-12 02-12 12-21 21-20 00-20", "C": "24-04 04-00 00-20", "D": "00-04 04-14 14-23 23-21 21-10 10-00", "E": "24-04 04-00 00-20 02-12",
      "F": "24-04 04-00 02-12", "G": "24-04 04-00 00-20 20-22 22-12", "H": "00-04 20-24 02-22", "I": "10-14", "K": "00-04 02-24 02-20", "L": "04-00 00-20", "M": "00-04 04-12 12-24 24-20",
      "N": "00-04 04-20 20-24", "O": "00-04 04-24 24-20 20-00", "P": "00-04 04-24 24-22 22-02", "R": "00-04 04-24 24-22 22-02 12-20", "S": "24-04 04-02 02-22 22-20 20-00", "T": "04-24 14-10",
      "U": "04-00 00-20 20-24", "V": "04-10 10-24", "W": "04-00 00-12 12-20 20-24", "Y": "04-12 24-12 12-10", "9": "20-24 24-04 04-02 02-22"}


def sign(m, x0, x1, y0, y1, z, tint=(0.2, 0.24, 0.28), text="OFFICE", glow="glow_warm"):
    """A name board: a dark panel in a frame with raised letters, lit."""
    m.box(DARK, (x0, y0, z), (x1, y1, z + 0.07), bevel=0.015, seg=1)
    m.box(PAINT, (x0 + 0.05, y0 + 0.05, z + 0.07), (x1 - 0.05, y1 - 0.05, z + 0.085), tint=tint)
    n = len(text)
    h = min((y1 - y0) * 0.52, (x1 - x0 - 0.3) / n * 1.35)
    w = h * 0.52
    pitch = min((x1 - x0 - 0.3) / n, h * 0.92)
    y, t = (y0 + y1) / 2 - h / 2, h * 0.075
    for k, ch in enumerate(text):
        x = (x0 + x1) / 2 + (k - (n - 1) / 2) * pitch - w / 2
        for stroke in _S.get(ch, "").split():
            a, b = stroke.split("-")
            m.pipe(glow, (x + int(a[0]) / 2 * w, y + int(a[1]) / 4 * h, z + 0.1), (x + int(b[0]) / 2 * w, y + int(b[1]) / 4 * h, z + 0.1), t, 4, tint=(0.75, 0.75, 0.75))


def canopy(m, x0, x1, z0, z1, y, tint=(0.9, 0.92, 0.94), posts=True):
    """A steel and glass canopy on slim posts, falling a little to the front."""
    n = max(1, int((x1 - x0) / 1.0))
    for k in range(n + 1):
        x = x0 + (x1 - x0) * k / n
        m.box(METAL, (x - 0.035, y, z0), (x + 0.035, y + 0.14, z1))
    m.box(GLASS, (x0, y + 0.14, z0), (x1, y + 0.17, z1), tint=(0.8, 0.9, 0.95))
    for z in (z0 + 0.05, z1 - 0.05):
        m.box(CLAD, (x0 - 0.05, y - 0.06, z - 0.05), (x1 + 0.05, y + 0.18, z + 0.05), tint=tint)
    if posts:
        for x in (x0 + 0.15, x1 - 0.15):
            m.pipe(METAL, (x, 0.0, z1 - 0.1), (x, y, z1 - 0.1), 0.055, 8)


def newsstand(m, x, z, tint=(0.20, 0.28, 0.24)):
    """An eight-sided street kiosk with a hipped roof, a counter hatch and papers on show."""
    ring = lambda r, y: [(x + math.cos(math.tau * (k + 0.5) / 8) * r, y, z + math.sin(math.tau * (k + 0.5) / 8) * r) for k in range(8)]
    m.hull(CONC, ring(1.0, 0.0) + ring(1.0, 0.25))
    m.hull(PAINT, ring(0.9, 0.25) + ring(0.9, 2.2), tint=tint)
    m.hull(PAINT, ring(1.35, 2.2) + ring(1.35, 2.3) + ring(0.3, 2.9), tint=tuple(c * 0.8 for c in tint))
    m.box("dark", (x - 0.34, 1.1, z + 0.8), (x + 0.34, 2.0, z + 0.86))
    m.box("wood", (x - 0.42, 1.02, z + 0.8), (x + 0.42, 1.08, z + 1.1))
    for k in range(4):
        m.box(PAINT, (x - 0.34 + k * 0.18, 0.55, z + 0.835), (x - 0.2 + k * 0.18, 0.92, z + 0.86), tint=(hexc("d8d4c6"), hexc("a8564a"), hexc("7d93a6"), hexc("cfc08e"))[k])


def razor(m, pts, y, r=0.24, step=0.16):
    """A coil of razor wire along the top of a wall, through points (x, z)."""
    for (ax, az), (bx, bz) in zip(pts, pts[1:]):
        length = math.hypot(bx - ax, bz - az)
        n = max(6, int(length / step) * 3)
        ux, uz = (bx - ax) / length, (bz - az) / length
        turns = length / 0.5
        loop = []
        for k in range(n + 1):
            a = math.tau * turns * k / n
            d = length * k / n
            loop.append((ax + ux * d - uz * math.cos(a) * r, y + r + math.sin(a) * r, az + uz * d + ux * math.cos(a) * r))
        for p, q in zip(loop, loop[1:]):
            m.pipe(METAL, p, q, 0.012, 3)
        for k in range(int(length / 2.4) + 1):
            d = min(length, k * 2.4)
            m.pipe(DARK, (ax + ux * d, y, az + uz * d), (ax + ux * d, y + 2 * r, az + uz * d), 0.02, 4)


def swept_roof(m, cx, cz, e, y, rise, lift, role="roof_tile", tint=(1, 1, 1), top=0.0, ez=None, rafters=True):
    """A tiled roof that sweeps down in a curve and turns up at the corners: ridges on the hips, rafters under the eaves. `e` is the
    reach along x, `ez` along z; `top` is how much of the middle is flat (a storey or a dome stands there)."""
    ez = ez or e
    lo = min(e, ez)
    def f(x, z):
        ax, az = max(0.0, (abs(x - cx) - (e - lo)) / lo), max(0.0, (abs(z - cz) - (ez - lo)) / lo)
        d = min(1.0, max(ax, az))
        return rise * max(0.0, 1.0 - max(0.0, d - top) / (1.0 - top)) ** 1.55 + lift * min(ax, az) ** 5 * d ** 3
    nx, nz = int(18 * e / lo), int(18 * ez / lo)
    m.grid(role, cx - e, cx + e, cz - ez, cz + ez, f, nx, nz, base=y, tint=tint)
    m.grid("wood", cx - e, cx + e, cz - ez, cz + ez, lambda x, z: f(x, z) - 0.09, nx, nz, base=y, tint=(0.5, 0.42, 0.36))
    for sx in (-1, 1):
        for sz in (-1, 1):
            pts = []
            for k in range(1 if top <= 0 else int(8 * top), 9):
                px, pz = cx + sx * (e - lo + lo * k / 8), cz + sz * (ez - lo + lo * k / 8)
                pts.append((px, y + f(px, pz) + 0.05, pz))
            for a, b in zip(pts, pts[1:]):
                m.pipe(role, a, b, 0.085, 6, tint=tuple(c * 0.78 for c in tint))
            m.cyl("gold", pts[-1], 0.05, 0.16, 6, r2=0.01)
    if abs(e - ez) > 0.2 and top <= 0:
        a, b = ((cx - e + lo, cz), (cx + e - lo, cz)) if e > ez else ((cx, cz - ez + lo), (cx, cz + ez - lo))
        m.pipe(role, (a[0], y + rise + 0.06, a[1]), (b[0], y + rise + 0.06, b[1]), 0.12, 6, tint=tuple(c * 0.78 for c in tint))
    if not rafters:
        return
    for half, other, along_x in ((e, ez, True), (ez, e, False)):
        n = int(half * 2 / 0.4)
        for k in range(n + 1):
            q = -half + 0.06 + (2 * half - 0.12) * k / n
            for s in (-1, 1):
                yy = y - 0.12 + (f(cx + q, cz + other) if along_x else f(cx + other, cz + q))
                lohi = sorted((s * other, s * (other - 0.7)))
                if along_x:
                    m.box("wood", (cx + q - 0.04, yy - 0.06, cz + lohi[0]), (cx + q + 0.04, yy + 0.02, cz + lohi[1]), tint=(0.62, 0.36, 0.28))
                else:
                    m.box("wood", (cx + lohi[0], yy - 0.06, cz + q - 0.04), (cx + lohi[1], yy + 0.02, cz + q + 0.04), tint=(0.62, 0.36, 0.28))
