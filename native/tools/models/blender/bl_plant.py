"""Parts of industrial plant for the Blender-made buildings: storage tanks with stairs and rails, process columns with
platforms, pipe racks, conveyor galleries, steel towers, pumpjacks, stockpiles, and what stands on a flat roof.
Game coordinates in metres; the yard is at y 0.1."""
import math
from bl_kit import hexc
from bl_parts import fan, METAL, DARK

CONC, CLAD, GLASS, PAINT = "wall_concrete", "cladding", "glass", "paint"
WHITE, GREY, YELLOW = hexc("d6d8d4"), hexc("8f979b"), hexc("d0a02c")
RED, GREEN, BLUE = hexc("a8402f"), hexc("5d7a5c"), hexc("3f6f8c")


def rail(m, pts, y, h=0.95, r=0.022, post=0.9, tint=YELLOW):
    """A handrail along points (x, z) at floor height y: posts, a knee rail and a top rail."""
    for (ax, az), (bx, bz) in zip(pts, pts[1:]):
        length = math.hypot(bx - ax, bz - az)
        n = max(1, int(round(length / post)))
        for i in range(n):
            t = i / n
            px, pz = ax + (bx - ax) * t, az + (bz - az) * t
            m.pipe(PAINT, (px, y, pz), (px, y + h, pz), r, 4, tint=tint)
        for k in (0.5, 1.0):
            m.pipe(PAINT, (ax, y + h * k, az), (bx, y + h * k, bz), r, 4, tint=tint)
    m.pipe(PAINT, (pts[-1][0], y, pts[-1][1]), (pts[-1][0], y + h, pts[-1][1]), r, 4, tint=tint)


def ladder(m, x, z, y0, y1, yaw=0.0, cage=True):
    """A caged ladder up a wall that faces +z (turned by yaw about its own foot)."""
    with m.frame((x, 0, z), yaw=yaw):
        for sx in (-0.2, 0.2):
            m.pipe(METAL, (sx, y0, 0.12), (sx, y1 + 0.8, 0.12), 0.022, 4)
        for k in range(int((y1 - y0) / 0.42)):
            m.pipe(METAL, (-0.2, y0 + 0.3 + k * 0.42, 0.12), (0.2, y0 + 0.3 + k * 0.42, 0.12), 0.014, 3)
        if cage:
            y = y0 + 2.2
            while y < y1 + 0.6:
                hoop = [(math.cos(math.pi * k / 5) * 0.34, y, 0.14 + math.sin(math.pi * k / 5) * 0.55) for k in range(6)]
                for a, b in zip(hoop, hoop[1:]):
                    m.pipe(METAL, a, b, 0.014, 3)
                y += 0.95
            for sx in (-0.27, 0.0, 0.27):
                zz = 0.69 if sx == 0.0 else 0.47
                m.pipe(METAL, (sx, y0 + 2.2, zz), (sx, y1 + 0.6, zz), 0.012, 3)


def storage_tank(m, x, z, r, h, tint=WHITE, band=None, stair=0.0, y0=0.1):
    """An oil-farm tank: welded courses, a shallow cone roof with a rail and hatches, a stair winding up its side."""
    m.cyl(CONC, (x, y0, z), r + 0.22, 0.14, 28)
    m.cyl(PAINT, (x, y0 + 0.14, z), r, h, 32, tint=tint)
    m.cyl(PAINT, (x, y0 + 0.14 + h, z), r + 0.04, r * 0.10, 32, r2=0.12, tint=tuple(t * 0.92 for t in tint))
    top = y0 + 0.14 + h
    n = max(2, int(h / 0.9))
    for k in range(1, n):
        m.tube(PAINT, (x, y0 + 0.14 + h * k / n, z), r + 0.018, r - 0.03, 0.035, 32, tint=tuple(t * 0.72 for t in tint))
    m.tube(PAINT, (x, top - 0.12, z), r + 0.07, r - 0.03, 0.12, 32, tint=tuple(t * 0.8 for t in tint))
    if band:
        m.tube(PAINT, (x, y0 + h * 0.74, z), r + 0.022, r - 0.03, h * 0.15, 32, tint=band)
    steps = int(h / 0.24)
    turn = steps * 0.27 / r
    for k in range(steps):
        a = stair + turn * k / steps
        with m.frame((x, y0 + 0.2 + k * 0.24, z), yaw=a):
            m.box(METAL, (r, 0.0, -0.15), (r + 0.5, 0.045, 0.15))
            if k % 2 == 0:
                m.pipe(PAINT, (r + 0.48, 0.0, 0.0), (r + 0.48, 0.95, 0.0), 0.02, 3, tint=YELLOW)
    ring = []
    for k in range(steps // 2 + 1):
        a = stair + turn * 2 * k / max(1, steps)
        ring.append((x + math.cos(a) * (r + 0.48), y0 + 0.2 + 2 * k * 0.24 + 0.95, z - math.sin(a) * (r + 0.48)))
    for a, b in zip(ring, ring[1:]):
        m.pipe(PAINT, a, b, 0.02, 3, tint=YELLOW)
    sides = 14
    rail(m, [(x + math.cos(math.tau * k / sides) * (r - 0.05), z + math.sin(math.tau * k / sides) * (r - 0.05)) for k in range(sides + 1)], top, 0.8, 0.018, 9.0)
    m.cyl(METAL, (x + r * 0.4, top + r * 0.04, z + r * 0.2), 0.2, 0.25, 10)
    m.cyl(METAL, (x - r * 0.3, top + r * 0.05, z - r * 0.3), 0.09, 0.5, 8)
    m.cyl(DARK, (x - r * 0.3, top + r * 0.05 + 0.5, z - r * 0.3), 0.16, 0.08, 8)
    with m.frame((x, y0 + 0.75, z), yaw=stair - 0.9):
        m.pipe(METAL, (r - 0.05, 0, 0), (r + 0.12, 0, 0), 0.32, 12)      # the manhole
        m.pipe(METAL, (r - 0.05, -0.35, 0.9), (r + 0.7, -0.35, 0.9), 0.09, 8)


def bullet(m, x, z, length, r, yaw=0.0, tint=WHITE, y=None, y0=0.1):
    """A pressure vessel lying on two saddles, with a walkway along its top."""
    y = y0 + r + 0.45 if y is None else y
    with m.frame((x, y, z), yaw=yaw):
        hl = length / 2
        m.pipe(PAINT, (-hl, 0, 0), (hl, 0, 0), r, 20, tint=tint)
        for sx in (-1, 1):
            for q, (d0, r0) in enumerate(((0.0, 1.0), (0.18, 0.93), (0.34, 0.72))):
                d1, r1 = ((0.18, 0.93), (0.34, 0.72), (0.45, 0.30))[q]
                m.pipe(PAINT, (sx * (hl + d0 * r), 0, 0), (sx * (hl + d1 * r), 0, 0), r * r0, 20, r2=r * r1, tint=tint)
            m.hull(CONC, [(sx * hl * 0.6 + a, b, c) for a in (-0.16, 0.16) for b, c in ((y0 - y, -r * 0.85), (y0 - y, r * 0.85), (-r * 0.35, -r * 0.93), (-r * 0.35, r * 0.93))])
            m.pipe(METAL, (sx * hl * 0.6 - 0.1, 0, 0), (sx * hl * 0.6 + 0.1, 0, 0), r + 0.025, 20)
        m.box(METAL, (-hl * 0.8, r + 0.08, -0.28), (hl * 0.8, r + 0.12, 0.28))
        rail(m, [(-hl * 0.8, 0.28), (hl * 0.8, 0.28)], r + 0.12, 0.7, 0.016, 1.2)
        m.cyl(METAL, (hl * 0.3, r + 0.05, 0), 0.12, 0.5, 8)
        m.cyl(PAINT, (hl * 0.3, r + 0.55, 0), 0.17, 0.06, 10, tint=RED)
        m.pipe(METAL, (-hl * 0.4, -r, 0), (-hl * 0.4, y0 - y + 0.2, 0), 0.07, 8)


def column(m, x, z, r, h, tint=WHITE, decks=3, turn=0.0):
    """A process column: a skirt, flanged courses, half-ring platforms with rails, a caged ladder and the overhead line."""
    m.cyl(CONC, (x, 0.1, z), r + 0.35, 0.35, 16)
    m.cyl(PAINT, (x, 0.45, z), r * 1.08, 0.9, 20, tint=tuple(t * 0.7 for t in tint))
    m.cyl(PAINT, (x, 1.3, z), r, h - 1.3, 24, tint=tint)
    m.dome(PAINT, (x, h, z), r, r * 0.6, 24, 4, tint=tint)
    n = max(2, int(h / 1.7))
    for k in range(1, n):
        m.tube(METAL, (x, 1.3 + (h - 1.3) * k / n, z), r + 0.05, r - 0.04, 0.07, 24)
    for d in range(decks):
        y = h * (0.36 + 0.60 * d / max(1, decks - 1)) - 0.2
        a0 = turn + d * 2.1
        R = r + 0.62
        pts = [(x + math.cos(a0 + math.pi * 1.15 * k / 7) * R, z + math.sin(a0 + math.pi * 1.15 * k / 7) * R) for k in range(8)]
        for (ax, az), (bx, bz) in zip(pts, pts[1:]):
            m.hull(METAL, [(px, yy, pz) for yy in (y, y + 0.05) for px, pz in ((ax, az), (bx, bz), (x + (ax - x) * r / R, z + (az - z) * r / R), (x + (bx - x) * r / R, z + (bz - z) * r / R))])
        rail(m, pts, y + 0.05, 0.85, 0.018, 2.0)
        for k in (1, 4, 6):
            m.pipe(DARK, (pts[k][0], y, pts[k][1]), (x + (pts[k][0] - x) * r / R, y - 0.6, z + (pts[k][1] - z) * r / R), 0.03, 4)
    ladder(m, x + math.sin(turn) * r, z + math.cos(turn) * r, 0.4, h * 0.93, yaw=turn)
    # the overhead line: up out of the head, over, and down the side
    dx, dz = math.cos(turn + 3.6), math.sin(turn + 3.6)
    ox, oz = x + dx * (r + 0.28), z + dz * (r + 0.28)
    m.pipe(METAL, (x, h + r * 0.5, z), (x, h + r * 0.6 + 0.45, z), r * 0.2, 10)
    m.pipe(METAL, (x, h + r * 0.6 + 0.4, z), (ox, h + r * 0.6 + 0.4, oz), r * 0.2, 10)
    m.pipe(METAL, (ox, h + r * 0.6 + 0.5, oz), (ox, 1.0, oz), r * 0.2, 10)
    return ox, oz


def pipe_rack(m, a, b, levels=(2.6, 3.5), w=1.7, bay=2.2, tints=None):
    """A pipe rack along z or x from a to b (x, z): portal frames, two decks of lines of different bores, a cable tray."""
    tints = tints or [GREY, WHITE, RED, GREY, YELLOW, GREEN, WHITE, BLUE]
    (ax, az), (bx, bz) = a, b
    length = math.hypot(bx - ax, bz - az)
    yaw = -math.atan2(bz - az, bx - ax)
    with m.frame((ax, 0, az), yaw=yaw):
        n = max(1, int(round(length / bay)))
        for i in range(n + 1):
            x = length * i / n
            for sz in (-1, 1):
                m.box(DARK, (x - 0.07, 0.1, sz * w / 2 - 0.07), (x + 0.07, levels[-1] + 0.1, sz * w / 2 + 0.07))
                m.box(CONC, (x - 0.2, 0.05, sz * w / 2 - 0.2), (x + 0.2, 0.3, sz * w / 2 + 0.2))
            for y in levels:
                m.box(DARK, (x - 0.06, y - 0.14, -w / 2), (x + 0.06, y, w / 2))
        for sz in (-1, 1):
            m.pipe(DARK, (0, 0.3, sz * w / 2), (length / n, levels[0] - 0.1, sz * w / 2), 0.03, 4)
        q = 0
        for y in levels:
            z = -w / 2 + 0.2
            while z < w / 2 - 0.12:
                r = (0.13, 0.07, 0.1, 0.055, 0.15, 0.08)[q % 6]
                m.pipe(PAINT, (-0.35, y + r, z + r * 0.5), (length + 0.35, y + r, z + r * 0.5), r, 8, tint=tints[q % len(tints)])
                z += r * 2 + 0.1
                q += 1
        m.box(METAL, (0, levels[-1] + 0.45, w / 2 - 0.3), (length, levels[-1] + 0.52, w / 2))


def gallery(m, a, b, w=0.9, h=0.95, tint=hexc("d6dcd6"), legs=3):
    """An enclosed conveyor climbing from a to b (game points) on steel trestles."""
    (ax, ay, az), (bx, by, bz) = a, b
    run = math.hypot(bx - ax, bz - az)
    nx, nz = -(bz - az) / run * w / 2, (bx - ax) / run * w / 2
    m.hull(CLAD, [(px + s * nx, py + up, pz + s * nz) for px, py, pz in (a, b) for s in (-1, 1) for up in (0.0, h)], tint=tint)
    m.hull(CLAD, [(px + s * nx * k, py + up, pz + s * nz * k) for px, py, pz in (a, b) for s in (-1, 1) for up, k in ((h, 1.2), (h + 0.22, 0.2))], tint=tuple(t * 0.75 for t in tint))
    for i in range(legs):
        t = (i + 0.7) / (legs + 0.2)
        px, py, pz = ax + (bx - ax) * t, ay + (by - ay) * t, az + (bz - az) * t
        foot = 1.0 + py * 0.10
        for s in (-1, 1):
            m.pipe(DARK, (px + s * nx * foot * 1.3, 0.1, pz + s * nz * foot * 1.3), (px + s * nx, py, pz + s * nz), 0.06, 5)
        k = 1
        while k * 1.4 < py:
            u0, u1 = (k - 1) * 1.4 / py, k * 1.4 / py
            f0, f1 = foot * 1.3 * (1 - u0) + u0, foot * 1.3 * (1 - u1) + u1
            m.pipe(DARK, (px - nx * f0, 0.1 + py * u0, pz - nz * f0), (px + nx * f1, 0.1 + py * u1, pz + nz * f1), 0.03, 4)
            m.pipe(DARK, (px + nx * f0, 0.1 + py * u0, pz + nz * f0), (px - nx * f1, 0.1 + py * u1, pz - nz * f1), 0.03, 4)
            k += 1


def steel_tower(m, x, z, h, w0, w1, tint=GREY, y0=0.1, bays=None, leg=0.10):
    """A tapering four-legged tower of angle iron with crossed bracing on every face."""
    bays = bays or max(2, int(h / 1.9))
    at = lambda sx, sz, t: (x + sx * (w0 + (w1 - w0) * t) / 2, y0 + h * t, z + sz * (w0 + (w1 - w0) * t) / 2)
    corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))
    for sx, sz in corners:
        m.pipe(PAINT, at(sx, sz, 0), at(sx, sz, 1), leg, 5, tint=tint)
        m.box(CONC, (at(sx, sz, 0)[0] - 0.28, 0.02, at(sx, sz, 0)[2] - 0.28), (at(sx, sz, 0)[0] + 0.28, y0 + 0.25, at(sx, sz, 0)[2] + 0.28))
    for i in range(bays):
        t0, t1 = i / bays, (i + 1) / bays
        for (ax, az), (bx, bz) in zip(corners, corners[1:] + corners[:1]):
            m.pipe(PAINT, at(ax, az, t1), at(bx, bz, t1), leg * 0.55, 4, tint=tint)
            m.pipe(PAINT, at(ax, az, t0), at(bx, bz, t1), leg * 0.42, 4, tint=tint)
            m.pipe(PAINT, at(bx, bz, t0), at(ax, az, t1), leg * 0.42, 4, tint=tint)


def headframe(m, x, z, h, tint=GREY, back=5.0):
    """A shaft headframe: a braced tower, raking back legs, two spoked sheaves with ropes to the winding house at -x... +x."""
    m.box(CLAD, (x - 1.7, 0.1, z - 1.5), (x + 1.7, 2.9, z + 1.5), bevel=0.03, seg=1, tint=hexc("d6dcd6"))       # the shaft house
    m.box(CLAD, (x - 1.85, 2.9, z - 1.65), (x + 1.85, 3.02, z + 1.65), tint=hexc("a8b0b4"))
    m.box("dark", (x - 0.8, 0.1, z + 1.48), (x + 0.8, 2.1, z + 1.53))
    m.box(DARK, (x - 0.95, 2.1, z + 1.45), (x + 0.95, 2.25, z + 1.6))
    steel_tower(m, x, z, h - 3.0, 2.0, 1.5, tint, y0=3.0, leg=0.09)
    for sz in (-0.75, 0.75):                                                                                     # the back legs
        m.pipe(PAINT, (x + back, 0.1, z + sz * 1.7), (x + 0.7, h, z + sz), 0.12, 6, tint=tint)
        m.box(CONC, (x + back - 0.35, 0.05, z + sz * 1.7 - 0.35), (x + back + 0.35, 0.4, z + sz * 1.7 + 0.35))
    for k in range(1, 6):
        t = k / 6
        px, py = x + back + (0.7 - back) * t, 0.1 + (h - 0.1) * t
        m.pipe(PAINT, (px, py, z - 0.75 * (1.7 - 0.7 * t)), (px, py, z + 0.75 * (1.7 - 0.7 * t)), 0.05, 4, tint=tint)
    m.box(METAL, (x - 1.15, h, z - 1.15), (x + 1.25, h + 0.08, z + 1.15))
    rail(m, [(x - 1.15, z - 1.15), (x + 1.25, z - 1.15), (x + 1.25, z + 1.15), (x - 1.15, z + 1.15), (x - 1.15, z - 1.15)], h + 0.08, 0.8, 0.02, 1.2)
    for sz in (-0.42, 0.42):
        with m.frame((x + 0.1, h + 1.05, z + sz), pitch=math.pi / 2):
            m.tube(DARK, (0, -0.06, 0), 0.95, 0.83, 0.12, 24)
            m.cyl(DARK, (0, -0.12, 0), 0.13, 0.24, 8)
            for k in range(6):
                a = math.tau * k / 6
                m.pipe(DARK, (0, 0, 0), (math.cos(a) * 0.86, 0, math.sin(a) * 0.86), 0.03, 4)
        m.pipe(DARK, (x + 0.75, h + 1.65, z + sz), (x + back + 1.5, 2.3, z + sz), 0.022, 4)                           # the winding ropes
        m.pipe(DARK, (x - 0.82, h + 1.0, z + sz), (x - 0.82, 3.0, z + sz), 0.022, 4)
    for sx in (-0.9, 1.1):
        m.pipe(PAINT, (x + sx, h, z - 0.9), (x + 0.1, h + 1.05, z - 0.65), 0.05, 4, tint=tint)
        m.pipe(PAINT, (x + sx, h, z + 0.9), (x + 0.1, h + 1.05, z + 0.65), 0.05, 4, tint=tint)
    hx = x + back + 2.4                                                                                          # the winding house
    m.box("brick", (hx - 1.5, 0.1, z - 1.7), (hx + 1.5, 3.0, z + 1.7), bevel=0.02, seg=1)
    m.hull(CLAD, [(hx - 1.75, 3.0, z - 1.95), (hx + 1.75, 3.0, z - 1.95), (hx - 1.75, 3.0, z + 1.95), (hx + 1.75, 3.0, z + 1.95), (hx, 3.95, z - 1.95), (hx, 3.95, z + 1.95)], tint=hexc("b4bcc0"))
    for sx in (-0.75, 0.75):
        m.box("dark", (hx + sx - 0.38, 1.1, z + 1.69), (hx + sx + 0.38, 2.4, z + 1.72))
        m.box(GLASS, (hx + sx - 0.33, 1.15, z + 1.7), (hx + sx + 0.33, 2.35, z + 1.74))
        m.box(CONC, (hx + sx - 0.45, 1.0, z + 1.68), (hx + sx + 0.45, 1.1, z + 1.82))
    m.cyl("glow_red", (x + 0.1, h + 2.05, z), 0.08, 0.18, 8)
    m.pipe(METAL, (x + 0.1, h + 1.1, z), (x + 0.1, h + 2.05, z), 0.025, 4)


def pumpjack(m, x, z, yaw=0.0, s=1.0, tint=hexc("b5772a"), tip=0.12):
    """A pumping unit: skid, Samson post, walking beam with its horse head over the wellhead, cranks with counterweights."""
    v = lambda *p: tuple(c * s for c in p)
    with m.frame((x, 0.1, z), yaw=yaw):
        m.box(CONC, v(-2.4, -0.05, -0.7), v(2.6, 0.18, 0.7), bevel=0.02, seg=1)
        for sz in (-0.45, 0.45):
            m.box(DARK, v(-2.2, 0.18, sz - 0.09), v(2.4, 0.4, sz + 0.09))
        for sz in (-0.5, 0.5):
            m.pipe(PAINT, v(-0.95, 0.4, sz), v(0.0, 3.2, sz * 0.25), 0.085 * s, 6, tint=tint)
            m.pipe(PAINT, v(0.65, 0.4, sz), v(0.0, 3.2, sz * 0.25), 0.085 * s, 6, tint=tint)
            m.pipe(PAINT, v(-0.5, 1.7, sz * 0.62), v(0.35, 1.7, sz * 0.62), 0.045 * s, 5, tint=tint)
        by = lambda px: 3.3 - px * tip                                                                          # the beam, tipped towards the well
        pace, nod = 1.15, 0.27                                                                                 # the crank drives the beam, the beam the rods
        with m.moving("nod", v(0.0, 3.2, 0.0), (0, 0, 1), pace, nod):
            m.hull(PAINT, [v(px, by(px) + dy, dz) for px in (-2.1, 1.9) for dy in (-0.16, 0.2) for dz in (-0.12, 0.12)], tint=tint)
            head = [(-2.0, 0.55), (-2.35, 0.5), (-2.62, 0.2), (-2.72, -0.25), (-2.66, -0.75), (-2.5, -1.05), (-2.0, -0.35)]
            m.hull(PAINT, [v(px, by(-2.1) + dy, dz) for px, dy in head for dz in (-0.15, 0.15)], tint=tint)
        with m.moving("rod", v(-2.7, 1.3, 0.0), (0, 0, 1), pace, -2.7 * s * nod):
            for dz in (-0.07, 0.07):
                m.pipe(DARK, v(-2.7, by(-2.1) - 0.3, dz), v(-2.7, 1.25, dz), 0.016, 4)
            m.pipe(METAL, v(-2.7, 1.3, 0), v(-2.7, 0.5, 0), 0.035 * s, 6)
        m.cyl(PAINT, v(-2.7, 0.0, 0), 0.16 * s, 0.75 * s, 10, tint=RED)                                            # the wellhead
        m.pipe(PAINT, v(-3.0, 0.45, 0), v(-2.4, 0.45, 0), 0.07 * s, 8, tint=RED)
        for sz in (-0.38, 0.38):                                                                                 # cranks, counterweights, pitmans
            with m.moving("wheel", v(1.1, 1.05, sz), (0, 0, 1), pace):
                m.hull(PAINT, [v(1.1 + a, 1.05 + b, sz + c) for a, b in ((-0.15, 0.1), (0.05, 0.2), (0.75, -0.75), (0.45, -0.95)) for c in (-0.05, 0.05)], tint=tint)
                m.hull(DARK, [v(1.1 + a, 1.05 + b, sz * 1.25 + c) for a, b in ((0.2, -0.1), (0.55, -0.05), (0.95, -0.7), (0.6, -1.0), (0.2, -0.6)) for c in (-0.08, 0.08)])
            with m.moving("rod", v(1.55, 0.5, sz), (0, 0, 1), pace, 1.75 * s * nod):
                m.pipe(PAINT, v(1.1 + 0.45, 1.05 - 0.55, sz), v(1.75, by(1.75), sz * 0.6), 0.045 * s, 5, tint=tint)
        m.box(PAINT, v(0.8, 0.4, -0.28), v(1.45, 1.35, 0.28), bevel=0.04, seg=1, tint=GREY)                          # gearbox, motor, belt guard
        m.box(PAINT, v(1.75, 0.4, -0.3), v(2.35, 0.95, 0.3), bevel=0.04, seg=1, tint=BLUE)
        m.hull(METAL, [v(px, py, -0.42 + c) for px, py in ((0.95, 0.75), (1.3, 1.25), (2.2, 0.9), (2.0, 0.55)) for c in (0.0, 0.08)])


def stockpile(m, x, z, r, h, tint, role="earth", squash=1.0, seed=0.0):
    """Loose material as it falls from a belt: a cone at its angle of repose with a rough skin and a spread foot."""
    def f(px, pz):
        d = math.hypot((px - x) / r, (pz - z) / (r * squash))
        a = math.atan2(pz - z, px - x)
        d *= 1.0 + 0.07 * math.sin(a * 5 + seed) + 0.04 * math.sin(a * 11 + seed * 2)
        if d >= 1.0:
            return -0.6                                  # (under the yard, and left out: bl_kit grid)
        ripple = 0.06 * math.sin(px * 7.1 + seed) * math.cos(pz * 6.3 - seed) + 0.04 * math.sin(px * 15.0 + pz * 11.0)
        return h * (1.0 - d) ** 0.92 * (1.0 + ripple * 1.2) + 0.03 * (1.0 - d)
    k = max(12, int(r * 9))
    m.grid(role, x - r, x + r, z - r * squash, z + r * squash, f, k, k, base=0.1, tint=tint)


def thickener(m, x, z, r, h=1.5, liquor=(0.8, 0.85, 0.8)):
    """A settling tank: a concrete ring with its launder, a bridge with the rake drive over the middle."""
    m.tube(CONC, (x, 0.1, z), r, r - 0.16, h, 32)
    m.tube(METAL, (x, h - 0.05, z), r + 0.18, r - 0.02, 0.16, 32)
    m.cyl("glass", (x, 0.1, z), r - 0.16, h - 0.2, 32, tint=liquor)
    m.box(METAL, (x - r - 0.25, h + 0.32, z - 0.32), (x + r + 0.25, h + 0.4, z + 0.32))
    for sz in (-0.32, 0.32):
        rail(m, [(x - r - 0.25, z + sz), (x + r + 0.25, z + sz)], h + 0.4, 0.8, 0.018, 1.1)
    m.cyl(PAINT, (x, h + 0.4, z), 0.32, 0.55, 12, tint=BLUE)
    m.cyl(METAL, (x, 0.3, z), 0.12, h + 0.3, 8)
    for sx in (-1, 1):
        m.pipe(DARK, (x, h - 0.25, z), (x + sx * (r - 0.4), h - 0.12, z + sx * 0.5), 0.05, 5)


def shed(m, x0, x1, z0, z1, h, wall=GREY, roof=hexc("b4bcc0"), rise=0.9, door=None, windows=True, along="x"):
    """An industrial shed: a concrete plinth, sheeted walls, a pitched roof with a ridge vent, a strip of windows, a roller door."""
    m.box(CONC, (x0 - 0.08, 0.05, z0 - 0.08), (x1 + 0.08, 0.7, z1 + 0.08), bevel=0.02, seg=1)
    m.box(CLAD, (x0, 0.7, z0), (x1, h, z1), bevel=0.02, seg=1, tint=wall)
    e = 0.22
    if along == "x":
        zm = (z0 + z1) / 2
        m.hull(CLAD, [(x, y, z) for x in (x0 - e, x1 + e) for y, z in ((h, z0 - e), (h, z1 + e), (h + 0.08, z0 - e), (h + 0.08, z1 + e), (h + rise, zm))], tint=roof)
        m.box(CLAD, (x0 + 0.6, h + rise - 0.08, zm - 0.28), (x1 - 0.6, h + rise + 0.25, zm + 0.28), tint=tuple(t * 0.8 for t in roof))
    else:
        xm = (x0 + x1) / 2
        m.hull(CLAD, [(x, y, z) for z in (z0 - e, z1 + e) for y, x in ((h, x0 - e), (h, x1 + e), (h + 0.08, x0 - e), (h + 0.08, x1 + e), (h + rise, xm))], tint=roof)
        m.box(CLAD, (xm - 0.28, h + rise - 0.08, z0 + 0.6), (xm + 0.28, h + rise + 0.25, z1 - 0.6), tint=tuple(t * 0.8 for t in roof))
    if windows:
        y = h - 1.0
        n = max(1, int((x1 - x0 - 0.6) / 1.05))
        for k in range(n):
            c = x0 + 0.3 + (x1 - x0 - 0.6) * (k + 0.5) / n
            for zz, f in ((z1, 1), (z0, -1)):
                m.box("dark", (c - 0.42, y, min(zz, zz + f * 0.03)), (c + 0.42, y + 0.62, max(zz, zz + f * 0.03)))
                m.box(GLASS, (c - 0.38, y + 0.04, min(zz, zz + f * 0.045)), (c + 0.38, y + 0.58, max(zz, zz + f * 0.045)))
                m.box(METAL, (c - 0.015, y, min(zz, zz + f * 0.06)), (c + 0.015, y + 0.62, max(zz, zz + f * 0.06)))
    if door is not None:
        w, dh = 1.1, min(2.5, h - 1.1)
        m.box("dark", (door - w, 0.1, z1), (door + w, dh, z1 + 0.09))
        for k in range(int(dh / 0.24)):
            m.box(METAL, (door - w + 0.05, 0.14 + k * 0.24, z1 + 0.08), (door + w - 0.05, 0.33 + k * 0.24, z1 + 0.13))
        m.box("hazard", (door - w - 0.16, 0.1, z1), (door - w, dh + 0.12, z1 + 0.16))
        m.box("hazard", (door + w, 0.1, z1), (door + w + 0.16, dh + 0.12, z1 + 0.16))
        m.box(DARK, (door - w - 0.2, dh, z1), (door + w + 0.2, dh + 0.3, z1 + 0.3), bevel=0.02, seg=1)
        m.box("glow_warm", (door - 0.2, dh + 0.42, z1 + 0.02), (door + 0.2, dh + 0.5, z1 + 0.22))
    for x in (x0, x1):                                                                                              # downpipes
        m.pipe(METAL, (x, 0.2, z1 + 0.06), (x, h, z1 + 0.06), 0.045, 6)


def parapet(m, x0, x1, z0, z1, y, h=0.45, role=CONC, t=0.16, tint=(1, 1, 1)):
    """A low wall round a flat roof, with a coping."""
    for a, b in (((x0, z0), (x1, z0 + t)), ((x0, z1 - t), (x1, z1)), ((x0, z0 + t), (x0 + t, z1 - t)), ((x1 - t, z0 + t), (x1, z1 - t))):
        m.box(role, (a[0], y - 0.02, a[1]), (b[0], y + h, b[1]), tint=tint)
        m.box(METAL, (a[0] - 0.04, y + h, a[1] - 0.04), (b[0] + 0.04, y + h + 0.05, b[1] + 0.04))


def air_unit(m, x, y, z, w=1.3, d=1.0, h=0.9, fans=1, tint=hexc("b4b8b4")):
    """An air handler on a roof: a sheet-metal case on rails with louvred sides and fans on top."""
    for sz in (-1, 1):
        m.box(DARK, (x - w / 2 - 0.05, y, z + sz * d * 0.35 - 0.05), (x + w / 2 + 0.05, y + 0.14, z + sz * d * 0.35 + 0.05))
    m.box(PAINT, (x - w / 2, y + 0.14, z - d / 2), (x + w / 2, y + h, z + d / 2), bevel=0.02, seg=1, tint=tint)
    for f in (-1, 1):
        for k in range(int((h - 0.4) / 0.11)):
            yy = y + 0.26 + k * 0.11
            zf = z + f * d / 2
            m.box("dark", (x - w * 0.42, yy, min(zf, zf + f * 0.015)), (x + w * 0.42, yy + 0.055, max(zf, zf + f * 0.015)))
    for k in range(fans):
        fan(m, (x + (k - (fans - 1) / 2) * w / fans, y + h, z), min(d, w / fans) * 0.36)


def vent(m, x, y, z, h=0.6, r=0.11):
    m.cyl(METAL, (x, y, z), r, h, 8)
    m.cyl(METAL, (x, y + h, z), r * 2.0, 0.14, 10, r2=r * 0.5)


def roof_gear(m, x0, x1, z0, z1, y, rng, units=2, vents=3, hatch=True, skylights=0, duct=True):
    """What gathers on a flat roof, laid out in a loose grid so nothing stands in anything else."""
    w, d = x1 - x0, z1 - z0
    cols = max(2, int(w / 1.9))
    rows = max(1, int(d / 1.7))
    cells = [(x0 + w * (i + 0.5) / cols, z0 + d * (j + 0.5) / rows) for i in range(cols) for j in range(rows)]
    rng.shuffle(cells)
    placed = []
    for k in range(min(units, len(cells))):
        cx, cz = cells.pop()
        air_unit(m, cx, y, cz, w=min(1.5, w / cols * 0.82), d=min(1.15, d / rows * 0.72), h=rng.uniform(0.75, 1.05), fans=1)
        placed.append((cx, cz))
    if duct and len(placed) > 1:
        (ax, az), (bx, bz) = placed[0], placed[1]
        m.box(METAL, (min(ax, bx), y + 0.2, az - 0.17), (max(ax, bx), y + 0.52, az + 0.17))
        m.box(METAL, (bx - 0.17, y + 0.2, min(az, bz)), (bx + 0.17, y + 0.52, max(az, bz)))
    if hatch and cells:
        cx, cz = cells.pop()
        m.box(CONC, (cx - 0.5, y, cz - 0.45), (cx + 0.5, y + 1.15, cz + 0.45), bevel=0.02, seg=1)
        m.hull(METAL, [(cx + a, y + 1.15 + b, cz + c) for a in (-0.58, 0.58) for b, c in ((0, -0.53), (0, 0.53), (0.3, -0.53))])
        m.box(DARK, (cx - 0.28, y + 0.02, cz + 0.44), (cx + 0.28, y + 1.0, cz + 0.48))
    for k in range(min(skylights, len(cells))):
        cx, cz = cells.pop()
        m.box(METAL, (cx - 0.62, y, cz - 0.42), (cx + 0.62, y + 0.16, cz + 0.42))
        m.hull(GLASS, [(cx + a, y + b, cz + c) for a in (-0.57, 0.57) for b, c in ((0.16, -0.37), (0.16, 0.37), (0.4, 0.0))])
    for k in range(min(vents, len(cells))):
        cx, cz = cells.pop()
        vent(m, cx + rng.uniform(-0.3, 0.3), y, cz + rng.uniform(-0.3, 0.3), rng.uniform(0.4, 0.8))


def pallets(m, x, z, rng, n=3, tints=("7a6a42", "6f7a58", "8a8f92")):
    """Pallets of goods stacked in a yard, no two alike."""
    for k in range(n):
        px, yaw = x + k * 1.25, rng.uniform(-0.12, 0.12)
        with m.frame((px, 0.1, z), yaw=yaw):
            for q in range(3):
                m.box("wood", (-0.5, 0.0, -0.42 + q * 0.38), (0.5, 0.12, -0.34 + q * 0.38))
            m.box("wood", (-0.52, 0.12, -0.45), (0.52, 0.16, 0.45))
            h = rng.uniform(0.5, 1.15)
            kind = rng.randrange(3)
            if kind == 0:
                for i in (-0.24, 0.24):
                    for j in (-0.21, 0.21):
                        m.cyl(PAINT, (i, 0.16, j), 0.2, 0.62, 10, tint=hexc(rng.choice(["4f6b7d", "7d3f34", "59654a"])))
            elif kind == 1:
                m.box("wood", (-0.46, 0.16, -0.4), (0.46, 0.16 + h, 0.4), bevel=0.02, seg=1, tint=hexc(rng.choice(tints)))
                for i in (-0.3, 0.3):
                    m.box(DARK, (i - 0.025, 0.16, -0.41), (i + 0.025, 0.17 + h, 0.41))
            else:
                for q in range(int(h / 0.17)):
                    m.box("sandbag", (-0.46, 0.16 + q * 0.17, -0.4), (0.46, 0.31 + q * 0.17, 0.4), bevel=0.05, seg=1, tint=hexc("cfcabb"))


def gate_house(m, x=0.0, z=7.2):
    """A gatekeeper's cabin with glass on three sides, its barrier and bollards."""
    m.box(CONC, (x - 1.0, 0.05, z - 0.8), (x + 1.0, 0.28, z + 0.8), bevel=0.02, seg=1)
    m.box("plaster", (x - 0.85, 0.28, z - 0.62), (x + 0.85, 1.2, z + 0.62), bevel=0.02, seg=1, tint=hexc("d0ccc0"))
    m.box("plaster", (x - 0.85, 1.2, z - 0.62), (x + 0.85, 2.4, z - 0.4), tint=hexc("d0ccc0"))
    m.box(GLASS, (x - 0.81, 1.2, z - 0.4), (x + 0.81, 2.3, z + 0.58))
    for sx in (-0.83, -0.28, 0.28, 0.83):
        m.box(METAL, (x + sx - 0.03, 1.2, z + 0.55), (x + sx + 0.03, 2.35, z + 0.62))
    for sx in (-0.83, 0.83):
        m.box(METAL, (x + sx - 0.03, 1.2, z + 0.05), (x + sx + 0.03, 2.35, z + 0.11))
    m.box(CONC, (x - 1.1, 2.35, z - 0.85), (x + 1.1, 2.52, z + 0.95), bevel=0.02, seg=1)
    m.box("glow_warm", (x - 0.4, 2.3, z + 0.7), (x + 0.4, 2.35, z + 0.8))
    air_unit(m, x - 0.3, 2.52, z - 0.1, 0.7, 0.5, 0.45, 1)
    m.box(PAINT, (x + 1.25, 0.1, z - 0.2), (x + 1.55, 1.05, z + 0.12), bevel=0.02, seg=1, tint=YELLOW)
    for k in range(6):
        m.pipe(PAINT, (x + 1.5 + k * 0.42, 0.95, z), (x + 1.92 + k * 0.42, 0.95, z), 0.05, 6, tint=RED if k % 2 else WHITE)
    m.pipe(METAL, (x + 3.95, 0.1, z), (x + 3.95, 0.9, z), 0.04, 5)
    for k in range(3):
        m.cyl(PAINT, (x - 1.4 - k * 0.55, 0.05, z + 0.5), 0.08, 0.75, 8, tint=YELLOW)


def bund(m, x0, x1, z0, z1, h=0.55):
    """The low wall that would hold what a tank farm spills."""
    parapet(m, x0, x1, z0, z1, 0.08, h, CONC, 0.18)
