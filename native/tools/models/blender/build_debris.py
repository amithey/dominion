"""Pieces that break off a building (godot/scripts/debris.gd, building_wounds.gd): broken concrete, wall fragments with
bent reinforcing bars, bricks still in their mortar, splintered beams, torn sheet metal; the ragged lip of a shell hole;
and the heap a collapsed building leaves. Each is one small flat-shaded mesh with vertex colours (they multiply the
colour of the wall the piece came from). Pieces are about 1 m long, lips and heaps have a radius of 1 m.

    python build_debris.py            (Blender's Python, or any Python with the bpy module)
"""
import math
import os
import random

import bpy  # first: it is what makes bmesh and mathutils importable outside Blender
import bmesh
from mathutils import Matrix, Vector

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "godot", "assets", "art", "fx", "fx_debris_pieces.glb")
RUST = (0.20, 0.105, 0.06)
rng = random.Random(41)


class Piece:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.color.new("Color")

    def paint(self, faces, colour, vary=0.12):
        for f in faces:
            k = 1.0 + rng.uniform(-vary, vary)
            for loop in f.loops:
                loop[self.col] = (*[max(0.0, min(1.0, c * k)) for c in colour], 1.0)

    def hull(self, size, at=(0, 0, 0), turn=None, colour=(0.8, 0.8, 0.8), points=16, round_=0.35, vary=0.14):
        """A broken lump: the hull of random points in a box, pulled a little toward a ball."""
        part = bmesh.new()
        for _ in range(points):
            p = Vector([rng.uniform(-1, 1) for _ in range(3)])
            m = max(abs(c) for c in p) or 1.0
            p = (p / m).lerp(p.normalized(), round_) * rng.uniform(0.82, 1.0)
            part.verts.new((p.x * size[0] / 2, p.y * size[1] / 2, p.z * size[2] / 2))
        res = bmesh.ops.convex_hull(part, input=part.verts)
        bmesh.ops.delete(part, geom=[v for v in res["geom_interior"] if isinstance(v, bmesh.types.BMVert)], context="VERTS")
        self.merge(part, at, turn, colour, vary)

    def slab(self, w, d, t, at=(0, 0, 0), turn=None, colour=(0.8, 0.8, 0.8), corners=9):
        """A flat fragment of wall or floor with a jagged outline."""
        part = bmesh.new()
        ring = []
        for i in range(corners):
            a = math.tau * i / corners + rng.uniform(-0.2, 0.2)
            r = rng.uniform(0.62, 1.0)
            ring.append((math.cos(a) * r * w / 2, math.sin(a) * r * d / 2))
        top = [part.verts.new((x, y, t / 2)) for x, y in ring]
        low = [part.verts.new((x * rng.uniform(0.86, 1.06), y * rng.uniform(0.86, 1.06), -t / 2)) for x, y in ring]
        part.faces.new(top)
        part.faces.new(low[::-1])
        for i in range(corners):
            j = (i + 1) % corners
            part.faces.new((top[j], top[i], low[i], low[j]))
        self.merge(part, at, turn, colour, 0.1)

    def box(self, size, at=(0, 0, 0), turn=None, colour=(0.8, 0.8, 0.8), jag=0.0):
        part = bmesh.new()
        bmesh.ops.create_cube(part, size=1.0)
        for v in part.verts:
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector([rng.uniform(-jag, jag) for _ in range(3)])
        self.merge(part, at, turn, colour, 0.1)

    def bar(self, path, radius=0.014, colour=RUST):
        """A bent reinforcing bar through `path`: a three-sided tube."""
        part = bmesh.new()
        rings = []
        for i, p in enumerate(path):
            p = Vector(p)
            a = Vector(path[max(i - 1, 0)])
            b = Vector(path[min(i + 1, len(path) - 1)])
            axis = (b - a).normalized()
            side = axis.cross(Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((1, 0, 0))).normalized()
            up = axis.cross(side)
            rings.append([part.verts.new(p + (side * math.cos(t) + up * math.sin(t)) * radius) for t in (0, math.tau / 3, 2 * math.tau / 3)])
        for r0, r1 in zip(rings, rings[1:]):
            for k in range(3):
                part.faces.new((r0[k], r0[(k + 1) % 3], r1[(k + 1) % 3], r1[k]))
        part.faces.new(rings[0][::-1])
        part.faces.new(rings[-1])
        self.merge(part, (0, 0, 0), None, colour, 0.2)

    def merge(self, part, at, turn, colour, vary):
        m = Matrix.Translation(Vector(at))
        if turn is not None:
            m = m @ turn
        bmesh.ops.recalc_face_normals(part, faces=part.faces)
        new = {v: self.bm.verts.new(m @ v.co) for v in part.verts}
        self.paint([self.bm.faces.new([new[v] for v in f.verts]) for f in part.faces], colour, vary)
        part.free()

    def finish(self):
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        mesh.materials.append(MAT)
        mesh.color_attributes.active_color_index = 0
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        print("%-12s %5d triangles" % (self.name, len(mesh.polygons)))


def turned():
    return Matrix.Rotation(rng.uniform(0, math.tau), 4, "Z") @ Matrix.Rotation(rng.uniform(-0.6, 0.6), 4, "X") @ Matrix.Rotation(rng.uniform(-0.6, 0.6), 4, "Y")


def spun():
    return Matrix.Rotation(rng.uniform(0, math.tau), 4, "Z") @ Matrix.Rotation(rng.uniform(0, math.tau), 4, "X")


def bent(at, way, length, droop):
    at, way = Vector(at), Vector(way).normalized()
    side = Vector([rng.uniform(-1, 1) for _ in range(3)]) * 0.35
    return [at + way * length * t + (side + Vector((0, 0, -droop))) * length * t * t for t in (0, 0.35, 0.7, 1.0)]


def pieces():
    p = Piece("chunk_a")
    p.hull((1.0, 0.72, 0.6), points=18)
    p.finish()
    p = Piece("chunk_b")
    p.hull((0.9, 0.6, 0.42), points=14, round_=0.15)
    p.hull((0.45, 0.4, 0.4), (0.3, 0.12, 0.1), spun())
    p.finish()
    p = Piece("slab_rebar")
    p.slab(1.0, 0.78, 0.17)
    for y in (-0.2, 0.02, 0.22):
        p.bar(bent((0.3, y, 0.0), (1, rng.uniform(-0.3, 0.3), 0.15), rng.uniform(0.35, 0.6), 0.4))
        p.bar(bent((-0.3, y, 0.0), (-1, rng.uniform(-0.3, 0.3), 0.1), rng.uniform(0.2, 0.42), -0.3))
    p.finish()
    p = Piece("bricks")
    for row in range(3):
        for i in range(4 - row % 2):
            if rng.random() < 0.8:
                x = (i - 1.5 + 0.5 * (row % 2)) * 0.27
                p.box((0.25, 0.13, 0.09), (x, rng.uniform(-0.015, 0.015), (row - 1) * 0.105), None, (0.92, 0.8, 0.74), 0.008)
    p.box((0.8, 0.09, 0.27), (0, 0, 0), None, (0.62, 0.62, 0.6), 0.03)
    p.finish()
    p = Piece("beam")
    p.box((0.86, 0.11, 0.13), (0, 0, 0), None, (0.8, 0.72, 0.62), 0.012)
    for end in (-1, 1):
        for _ in range(4):
            y, z = rng.uniform(-0.035, 0.035), rng.uniform(-0.04, 0.04)
            p.bar([(end * 0.4, y, z), (end * rng.uniform(0.48, 0.66), y * 1.5, z * 1.5)], 0.02, (0.95, 0.82, 0.62))
    p.finish()
    p = Piece("sheet")
    part = bmesh.new()
    grid = [[part.verts.new(((i / 4 - 0.5) + rng.uniform(-0.05, 0.05), (j / 3 - 0.5) * 0.62 + rng.uniform(-0.05, 0.05),
                              0.14 * math.sin(i * 1.5) + rng.uniform(-0.05, 0.05))) for j in range(4)] for i in range(5)]
    for i in range(4):
        for j in range(3):
            if (i, j) not in ((3, 2), (0, 0)):
                part.faces.new((grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]))
    bmesh.ops.solidify(part, geom=part.faces[:], thickness=0.02)
    p.merge(part, (0, 0, 0), None, (0.75, 0.75, 0.76), 0.2)
    p.finish()


def rims():
    """The lip of a hole: the hole's outside is +Z here (up in the game: building_wounds.gd turns it to the wall)."""
    for name in ("rim_a", "rim_b"):
        p = Piece(name)
        n = 13
        for i in range(n):
            a = math.tau * (i + rng.uniform(-0.3, 0.3)) / n
            r = rng.uniform(0.84, 1.0)
            s = rng.uniform(0.2, 0.42)
            p.hull((s, s * rng.uniform(0.6, 1.0), s * 0.6), (math.cos(a) * r, math.sin(a) * r, rng.uniform(-0.09, 0.02)),
                   Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(rng.uniform(-0.4, 0.4), 4, "X"), (0.66, 0.65, 0.63), 12, 0.2)
        for i in range(8):
            a = math.tau * (i + rng.uniform(-0.35, 0.35)) / 8
            at = (math.cos(a) * 0.93, math.sin(a) * 0.93, -0.05)
            p.bar(bent(at, (-math.cos(a), -math.sin(a), rng.uniform(0.2, 1.0)), rng.uniform(0.3, 0.62), rng.uniform(-0.3, 0.3)), 0.016)
        p.finish()


def heaps():
    """What lies where a building stood: a low mound under broken walls, beams and bars."""
    for name in ("heap_a", "heap_b"):
        p = Piece(name)
        part = bmesh.new()
        rings = []
        for k in range(1, 7):
            n = 18
            r = k / 6
            rings.append([part.verts.new((math.cos(math.tau * i / n) * r * rng.uniform(0.92, 1.05), math.sin(math.tau * i / n) * r * rng.uniform(0.92, 1.05),
                                         -0.02 if k == 6 else 0.27 * (1 - r) ** 0.8 * rng.uniform(0.6, 1.3))) for i in range(n)])
        top = part.verts.new((0, 0, 0.26))
        for i in range(18):
            j = (i + 1) % 18
            part.faces.new((top, rings[0][i], rings[0][j]))
            for r0, r1 in zip(rings, rings[1:]):
                part.faces.new((r0[i], r1[i], r1[j]))
                part.faces.new((r0[i], r1[j], r0[j]))
        p.merge(part, (0, 0, 0), None, (0.42, 0.4, 0.37), 0.35)
        for i in range(150):
            a = rng.uniform(0, math.tau)
            r = math.sqrt(rng.random()) * 0.98
            z = 0.26 * (1 - r) ** 0.8
            at = (math.cos(a) * r, math.sin(a) * r, z + 0.01)
            tone = rng.uniform(0.38, 0.9)
            grey = (tone, tone * 0.97, tone * 0.93)
            pick = rng.random()
            if pick < 0.56:
                s = rng.uniform(0.05, 0.17)
                p.hull((s, s * 0.8, s * 0.7), at, spun(), grey, 10)
            elif pick < 0.8:
                p.slab(rng.uniform(0.16, 0.36), rng.uniform(0.12, 0.26), 0.035, at, turned(), grey, 7)
            elif pick < 0.9:
                p.box((rng.uniform(0.25, 0.5), 0.025, 0.03), (at[0], at[1], at[2] + 0.03), turned(), (0.42, 0.32, 0.24), 0.004)
            else:
                p.bar(bent(at, (rng.uniform(-1, 1), rng.uniform(-1, 1), 1.0), rng.uniform(0.15, 0.3), 0.6), 0.006)
        p.finish()


def crater():
    """A shell hole: a burnt floor, a raised lip of thrown earth that runs out into the ground, clods on it."""
    p = Piece("crater")
    part = bmesh.new()
    n = 28
    bumps = [rng.uniform(0.7, 1.35) for _ in range(n)]
    prof = [(0.22, 0.02), (0.5, 0.035), (0.66, 0.12), (0.8, 0.2), (0.95, 0.11), (1.12, 0.035), (1.36, 0.01)]
    rings = [[part.verts.new((math.cos(math.tau * i / n) * r * (0.94 + 0.07 * bumps[i]), math.sin(math.tau * i / n) * r * (0.94 + 0.07 * bumps[(i + 3) % n]),
                              h * bumps[i] * rng.uniform(0.75, 1.25))) for i in range(n)] for r, h in prof]
    mid = part.verts.new((0, 0, 0.02))
    for i in range(n):
        j = (i + 1) % n
        part.faces.new((mid, rings[0][i], rings[0][j]))
        for r0, r1 in zip(rings, rings[1:]):
            part.faces.new((r0[i], r1[i], r1[j]))
            part.faces.new((r0[i], r1[j], r0[j]))
    p.merge(part, (0, 0, 0), None, (1, 1, 1), 0.0)
    for f in p.bm.faces:
        r = f.calc_center_median().to_2d().length
        t = min(1.0, max(0.0, (r - 0.35) / 0.5))
        f.smooth = True
        p.paint([f], (0.14 + 0.6 * t, 0.13 + 0.6 * t, 0.12 + 0.6 * t), 0.06)
        for loop in f.loops:
            edge = min(1.0, max(0.0, (1.36 - loop.vert.co.to_2d().length) / 0.42))
            loop[p.col] = (*loop[p.col][:3], edge)
    for _ in range(46):
        a = rng.uniform(0, math.tau)
        r = rng.gauss(0.92, 0.2)
        s = rng.uniform(0.04, 0.15)
        tone = rng.uniform(0.55, 0.95)
        p.hull((s, s * 0.8, s * 0.7), (math.cos(a) * r, math.sin(a) * r, max(0.02, 0.17 - abs(r - 0.82) * 0.4)), spun(), (tone, tone, tone), 9)
    p.finish()


bpy.ops.wm.read_factory_settings(use_empty=True)
MAT = bpy.data.materials.new("debris")
pieces()
rims()
heaps()
crater()
bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                          export_materials="EXPORT", export_normals=True, export_texcoords=False, export_yup=True)
