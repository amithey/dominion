"""Leaf clusters and the tall grass field, modelled and rendered in Blender (Cycles).

    python build_foliage_textures.py <out_dir>        (Python with the `bpy` module)  or
    blender -b -P build_foliage_textures.py -- <out_dir>

leaf_clusters.png   4 x 2 cells of 512 px: oak, birch, pine, spruce bough; above them the same branches in leaf, below them the
                    same branches bare and frosted (the crowns drop their leaves in winter, shaders/tree_cards.gdshader). The
                    branch grows up from the middle of the cell's lower edge. Leaves are near white: the tree gives the colour.
field_color.jpg     10 m of waist-high grass from above, leaning in swathes with the wind; seamless.
field_normal.jpg    its normals; green runs down the image, as shaders/terrain.gdshader reads it (+z).
A last argument of `clusters` or `field` makes only that half.
"""
import math
import os
import random
import sys

import bpy
import numpy as np

out_dir = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else sys.argv[1]
os.makedirs(out_dir, exist_ok=True)


def scene(size_x, size_y, ortho, samples, transparent):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.samples = samples
    s.cycles.use_denoising = False
    s.cycles.max_bounces = 2
    s.render.resolution_x, s.render.resolution_y = size_x, size_y
    s.render.film_transparent = transparent
    s.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
    s.world = world
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = ortho
    cam.data.clip_end = 100
    cam.location = (0, 0, 20)
    s.collection.objects.link(cam)
    s.camera = cam
    return s


def material(normals=False):
    m = bpy.data.materials.new("m")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    if normals:
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        mul = nt.nodes.new("ShaderNodeVectorMath")
        mul.operation = "MULTIPLY_ADD"
        mul.inputs[1].default_value = (0.5, -0.5, 0.5)
        mul.inputs[2].default_value = (0.5, 0.5, 0.5)
        em = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(geo.outputs["Normal"], mul.inputs[0])
        nt.links.new(mul.outputs[0], em.inputs[0])
        nt.links.new(em.outputs[0], out.inputs[0])
    else:
        att = nt.nodes.new("ShaderNodeAttribute")
        att.attribute_name = "tone"
        dif = nt.nodes.new("ShaderNodeBsdfDiffuse")
        nt.links.new(att.outputs["Color"], dif.inputs[0])
        nt.links.new(dif.outputs[0], out.inputs[0])
    return m


def mesh_object(verts, faces, colours, mat):
    """Triangles from numpy arrays; one colour per vertex."""
    me = bpy.data.meshes.new("mesh")
    nv, nf = len(verts), len(faces)
    me.vertices.add(nv)
    me.vertices.foreach_set("co", np.asarray(verts, np.float32).ravel())
    me.loops.add(nf * 3)
    me.loops.foreach_set("vertex_index", np.asarray(faces, np.int32).ravel())
    me.polygons.add(nf)
    me.polygons.foreach_set("loop_start", np.arange(0, nf * 3, 3, dtype=np.int32))
    at = me.color_attributes.new("tone", "FLOAT_COLOR", "POINT")
    c = np.ones((nv, 4), np.float32)
    c[:, :3] = colours
    at.data.foreach_set("color", c.ravel())
    me.update(calc_edges=True)
    ob = bpy.data.objects.new("mesh", me)
    ob.data.materials.append(mat)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ------------------------------------------------------------------ clusters
class Builder:
    def __init__(self):
        self.v, self.f, self.c = [], [], []

    def tri(self, pts, col):
        n = len(self.v)
        self.v += pts
        self.c += [col] * 3
        self.f.append((n, n + 1, n + 2))

    def stick(self, a, b, r0, r1, col):
        d = b - a
        side = np.array([-d[1], d[0], 0.0])
        side /= max(np.linalg.norm(side), 1e-6)
        up = np.array([0, 0, 1.0])
        ring = [side, up, -side]
        for i in range(2):
            p, q = ring[i], ring[i + 1]
            self.tri([a + p * r0, b + p * r1, b + q * r1], col)
            self.tri([a + p * r0, b + q * r1, a + q * r0], col)

    def leaf(self, at, direction, length, width, rng, col, lobes=0):
        """A folded leaf: half a dozen triangles round a midrib, turned about its own axis."""
        d = direction / np.linalg.norm(direction)
        roll = rng.gauss(0, 0.75)
        flat = np.cross(d, [0, 0, 1.0])
        flat /= max(np.linalg.norm(flat), 1e-6)
        side = flat * math.cos(roll) + np.cross(d, flat) * math.sin(roll)
        n = np.cross(side, d)
        steps = 6 if lobes else 4
        rib, l, r = [], [], []
        for i in range(steps + 1):
            t = i / steps
            w = math.sin(math.pi * min(1, t * 0.9 + 0.08)) ** 0.8 * width
            if lobes and i % 2 == 0:
                w *= 0.55
            if i == steps:
                w = 0.0
            p = at + d * length * t - n * 0.12 * length * t * t
            rib.append(p)
            l.append(p + side * w + n * w * 0.35)
            r.append(p - side * w + n * w * 0.35)
        for i in range(steps):
            shade = [x * rng.uniform(0.96, 1.04) for x in col]
            for s in (l, r):
                self.tri([rib[i], rib[i + 1], s[i]], shade)
                self.tri([rib[i + 1], s[i + 1], s[i]], shade)


def twig_paths(rng, kind):
    """The branch inside one cell (x -1..1, y 0..2): a main stem and side shoots, [(a, b, r0, r1)], and where leaves sit."""
    sticks, tips = [], []

    def shoot(at, ang, length, r, depth):
        p = at
        n = 5
        for i in range(n):
            ang += rng.uniform(-0.16, 0.16)
            q = p + np.array([math.sin(ang), math.cos(ang), rng.uniform(-0.1, 0.12)]) * length / n
            sticks.append((p, q, r * (1 - i / n * 0.6), r * (1 - (i + 1) / n * 0.6)))
            if depth <= 1 or i > 1:
                tips.append((q, ang))
            if depth > 0:
                for s in (-1, 1):
                    if rng.random() < 0.86:
                        shoot(q, ang + s * rng.uniform(0.5, 1.05), length * rng.uniform(0.42, 0.62) * (1.12 - i / n * 0.5), r * 0.55, depth - 1)
            p = q

    shoot(np.array([0.0, 0.0, 0.0]), 0.0, 1.42, 0.02, 2)
    return sticks, tips


def bough(rng):
    """A spruce bough: a spine with drooping side twigs, seen from above."""
    sticks = [(np.array([0, 0.0, 0.0]), np.array([0, 1.9, 0.0]), 0.03, 0.008)]
    needles = []
    y = 0.08

    def side(a, b, r, count):
        sticks.append((a, b, r, 0.003))
        for k in range(count):
            t = (k + rng.random()) / count
            needles.append((a + (b - a) * t, b - a))

    while y < 1.86:
        for s in (-1, 1):
            L = 0.88 * math.sin(math.pi * min(1, 0.16 + (1.9 - y) / 1.9 * 0.68)) * rng.uniform(0.55, 1.1)
            a = np.array([0, y + rng.uniform(-0.04, 0.04), 0.0])
            b = a + np.array([s * L, L * rng.uniform(0.35, 0.95), rng.uniform(-0.2, 0.05)])
            side(a, b, 0.01, 46)
            for k in range(rng.randint(1, 3)):                  # each side twig forks again, unevenly
                f = rng.uniform(0.25, 0.75)
                c = a + (b - a) * f
                turn = rng.choice((-1, 1)) * rng.uniform(0.4, 0.9)
                d = (b - a) * rng.uniform(0.3, 0.55)
                e = np.array([d[0] * math.cos(turn) - d[1] * math.sin(turn), d[0] * math.sin(turn) + d[1] * math.cos(turn), rng.uniform(-0.1, 0.1)])
                side(c, c + e, 0.006, 22)
        y += rng.uniform(0.07, 0.13)
    for k in range(60):
        needles.append((np.array([0, 1.9 * (k + rng.random()) / 60, 0.0]), np.array([0, 1.0, 0])))
    return sticks, needles


def cluster(kind, bare):
    rng = random.Random({"oak": 11, "birch": 23, "pine": 37, "spruce": 41}[kind])
    b = Builder()
    bark = (0.62, 0.62, 0.66) if bare else (0.17, 0.14, 0.11)
    if kind == "spruce":
        sticks, needles = bough(rng)
        for a, q, r0, r1 in sticks:
            b.stick(a, q, r0, r1, bark)
        for at, d in needles:
            d = d / np.linalg.norm(d)
            for s in (-1, 1):
                side = np.array([-d[1], d[0], 0.0]) * s
                dirn = d * rng.uniform(0.5, 0.9) + side * rng.uniform(0.5, 0.9) + np.array([0, 0, rng.uniform(-0.1, 0.4)])
                g = rng.uniform(0.35, 0.95)
                b.leaf(at, dirn, rng.uniform(0.06, 0.12), 0.0085, rng, (g, g, g))
    else:
        sticks, tips = twig_paths(rng, kind)
        if bare:   # the finest twigs, hidden while the branch is in leaf
            for at, ang in tips:
                for k in range(3):
                    a = ang + rng.uniform(-0.9, 0.9)
                    L = rng.uniform(0.09, 0.2)
                    sticks.append((at, at + np.array([math.sin(a) * L, math.cos(a) * L, 0.0]), 0.006, 0.004))
        for a, q, r0, r1 in sticks:
            b.stick(a, q, max(r0, 0.007 if bare else 0.005), max(r1, 0.005 if bare else 0.004), bark)
        if kind == "pine":
            for at, ang in tips:
                if rng.random() < 0.45:
                    continue
                for k in range(42):
                    a = ang + rng.gauss(0, 0.75)
                    g = rng.uniform(0.5, 0.95)
                    b.leaf(at, np.array([math.sin(a), math.cos(a), rng.uniform(-0.4, 0.6)]), rng.uniform(0.14, 0.24), 0.006, rng, (g, g, g))
        elif not bare:
            for at, ang in tips:
                for k in range(5 if kind == "birch" else 4):
                    a = ang + rng.uniform(-1.9, 1.9)
                    g = rng.uniform(0.55, 1.0)
                    z = rng.uniform(-0.15, 0.3)
                    if kind == "birch":
                        b.leaf(at + np.array([rng.uniform(-.06, .06), rng.uniform(-.06, .06), z]), np.array([math.sin(a), math.cos(a), rng.uniform(-0.5, 0.3)]), rng.uniform(0.085, 0.13), rng.uniform(0.03, 0.042), rng, (g, g, g))
                    else:
                        b.leaf(at + np.array([rng.uniform(-.06, .06), rng.uniform(-.06, .06), z]), np.array([math.sin(a), math.cos(a), rng.uniform(-0.5, 0.3)]), rng.uniform(0.13, 0.2), rng.uniform(0.045, 0.06), rng, (g, g, g), lobes=1)
    return b


def render_clusters():
    s = scene(2048, 1024, 8.0, 48, True)
    mat = material()
    for i, kind in enumerate(("oak", "birch", "pine", "spruce")):
        for row in (0, 1):
            b = cluster(kind, row == 1)
            v = np.array(b.v)
            # fit the cell in leaf and bare alike, root on the lower edge
            v[:, 1] = np.maximum(v[:, 1], 0.0)
            if row == 0:
                fit = np.array([0.95 / np.abs(v[:, 0]).max(), 1.93 / v[:, 1].max(), 1.0])
            v *= fit
            v[:, 0] += -3 + 2 * i
            v[:, 1] += 0.0 if row == 0 else -2.0
            mesh_object(v, b.f, np.array(b.c), mat)
    s.render.image_settings.color_mode = "RGBA"
    s.render.filepath = os.path.join(out_dir, "leaf_clusters.png")
    bpy.ops.render.render(write_still=True)


# --------------------------------------------------------------------- field
FIELD = 10.0


def waves(rng, x, y, lo, hi, n):
    """Seamless noise over the tile, roughly -1..1."""
    out = np.zeros_like(x)
    for _ in range(n):
        kx, ky = 0, 0
        while not lo <= math.hypot(kx, ky) <= hi:
            kx, ky = rng.integers(-hi, hi + 1), rng.integers(-hi, hi + 1)
        out += np.sin(math.tau * (kx * x + ky * y) / FIELD + rng.uniform(0, math.tau))
    return out / math.sqrt(n) * 1.0


def render_field():
    rng = np.random.default_rng(5)
    n = 150000
    x, y = rng.uniform(0, FIELD, n), rng.uniform(0, FIELD, n)
    tuft = waves(rng, x, y, 5, 16, 26)
    broad = waves(rng, x, y, 1, 4, 12)
    turn = waves(rng, x, y, 1, 5, 12)
    swathe = waves(rng, x, y, 3, 9, 18)
    height = np.clip(0.42 + 0.13 * tuft + 0.06 * broad + rng.normal(0, 0.09, n), 0.08, 0.95)
    ang = 0.6 + 0.55 * turn + 0.35 * swathe + rng.normal(0, 0.5, n)
    lean = np.clip(0.55 + 0.22 * swathe + rng.normal(0, 0.2, n), 0.1, 1.3)
    width = rng.uniform(0.006, 0.013, n)
    # straw with greener blades low down; the shader moves the whole to its own meadow tones
    straw = np.array([0.74, 0.60, 0.29])
    green = np.array([0.40, 0.42, 0.16])
    t = np.clip(0.62 + 0.20 * tuft + 0.10 * broad + rng.normal(0, 0.2, n), 0, 1)[:, None]
    col = (green * (1 - t) + straw * t) * rng.uniform(0.75, 1.2, n)[:, None]
    dx, dy = np.cos(ang), np.sin(ang)
    vs, cs, fs = [], [], []
    seg = 3
    base = 0
    for sx in (-FIELD, 0, FIELD):
        for sy in (-FIELD, 0, FIELD):
            keep = (x + sx > -1.2) & (x + sx < FIELD + 1.2) & (y + sy > -1.2) & (y + sy < FIELD + 1.2)
            m = int(keep.sum())
            if m == 0:
                continue
            px, py, h, l, w, c = x[keep] + sx, y[keep] + sy, height[keep], lean[keep], width[keep], col[keep]
            ux, uy = dx[keep], dy[keep]
            for k in range(seg + 1):
                u = k / seg
                out = h * l * u * u
                z = h * u * (1 - 0.35 * np.minimum(l, 1) * u)
                ww = w * (1 - u) ** 0.6
                for s in (-1, 1):
                    vs.append(np.stack([px + ux * out - uy * ww * s, py + uy * out + ux * ww * s, z], 1))
                    cs.append(c * (0.55 + 0.55 * u))
            idx = np.arange(m)
            for k in range(seg):
                a, b_, c_, d_ = [base + (2 * k + j) * m + idx for j in range(4)]
                fs.append(np.stack([a, b_, c_], 1))
                fs.append(np.stack([b_, d_, c_], 1))
            base += m * 2 * (seg + 1)
    verts, cols, faces = np.concatenate(vs), np.concatenate(cs), np.concatenate(fs)
    verts[:, :2] -= FIELD / 2
    for normals in (False, True):
        s = scene(2048, 2048, FIELD, 8 if normals else 40, False)
        if normals:
            s.view_settings.view_transform = "Raw"
        m = material(normals)
        mesh_object(verts, faces, cols, m)
        ground = np.array([[-9, -9, 0], [9, -9, 0], [9, 9, 0], [-9, 9, 0]], float)
        mesh_object(ground, [(0, 1, 2), (0, 2, 3)], np.array([[0.13, 0.10, 0.06]] * 4), m)
        s.render.image_settings.file_format = "JPEG"
        s.render.image_settings.quality = 92
        s.render.image_settings.color_mode = "RGB"
        s.render.filepath = os.path.join(out_dir, "field_normal.jpg" if normals else "field_color.jpg")
        bpy.ops.render.render(write_still=True)


if sys.argv[-1] != "field":
    render_clusters()
if sys.argv[-1] != "clusters":
    render_field()
