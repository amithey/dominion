"""Builds what crews strap to their vehicles: packs, tarpaulins, jerry cans, crates, camouflage nets, spare track, a tow cable, an open hatch
and the commander standing in it.

python build_stowage.py <assets/art/vehicles/kit/stowage.glb>          (pip bpy)

One object per piece, colour in the vertices, so that the game can weld a vehicle's whole load into one mesh (scripts/stowage.gd). Metres;
every piece stands on y = 0 of the exported file, its length along x. find_stowage_spots.py holds the same footprints.
"""
import math
import random
import sys

import bpy
import bmesh          # only there once bpy is loaded
from mathutils import Matrix, Vector, noise

random.seed(5)
bpy.ops.wm.read_factory_settings(use_empty=True)
MAT = bpy.data.materials.new("stowage")

CANVAS = (0.085, 0.078, 0.048)
OLIVE = (0.050, 0.055, 0.030)
TAN = (0.21, 0.165, 0.10)
STRAP = (0.030, 0.028, 0.020)
STEEL = (0.060, 0.058, 0.055)
WOOD = (0.17, 0.115, 0.06)
SKIN = (0.36, 0.21, 0.14)
DARK = (0.014, 0.014, 0.014)


MOST = 750         # triangles in a piece


class Piece:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Color")

    def add(self, make, colour, at=(0, 0, 0), turn=(0, 0, 0), size=(1, 1, 1), bevel=0.0, soft=0, lumps=0.0, segments=2):
        """One shape, bevelled or softened, placed and painted. `lumps`: how far cloth bulges, metres."""
        t = bmesh.new()
        make(t)
        bmesh.ops.scale(t, vec=size, verts=t.verts)
        if bevel:
            bmesh.ops.bevel(t, geom=list(t.edges), offset=bevel, segments=segments, affect="EDGES", profile=0.6)
        if soft:
            bmesh.ops.subdivide_edges(t, edges=t.edges, cuts=soft, use_grid_fill=True)
        if lumps:
            off = Vector((random.uniform(0, 50), random.uniform(0, 50), 0))
            t.normal_update()
            for v in t.verts:
                v.co += v.normal * (noise.noise(v.co * 7 + off) * lumps + noise.noise(v.co * 19 + off) * lumps * 0.4)
        m = Matrix.Translation(at) @ Matrix.Rotation(turn[2], 4, "Z") @ Matrix.Rotation(turn[1], 4, "Y") @ Matrix.Rotation(turn[0], 4, "X")
        bmesh.ops.transform(t, matrix=m, verts=t.verts)
        t.normal_update()
        lut = {v: self.bm.verts.new(v.co) for v in t.verts}
        for f in t.faces:
            try:
                n = self.bm.faces.new([lut[v] for v in f.verts])
            except ValueError:
                continue
            n.smooth = bool(soft or lumps or bevel)
            for loop in n.loops:
                shade = 0.80 + 0.2 * min(1.0, max(0.0, (loop.vert.co.z + 0.02) / 0.22))      # darker where it meets the deck
                loop[self.col] = (*[c * shade for c in colour], 1)
        t.free()
        return self

    def box(self, size, colour, at, turn=(0, 0, 0), bevel=0.012, **k):
        return self.add(lambda t: bmesh.ops.create_cube(t, size=1), colour, at, turn, size, bevel, **k)

    def tube(self, r, length, colour, at, turn=(0, 0, 0), sides=14, r2=None, **k):
        return self.add(lambda t: bmesh.ops.create_cone(t, cap_ends=True, segments=sides, radius1=r, radius2=r if r2 is None else r2, depth=length), colour, at, turn, **k)

    def ball(self, size, colour, at, turn=(0, 0, 0), detail=2, **k):
        return self.add(lambda t: bmesh.ops.create_icosphere(t, subdivisions=detail, radius=0.5), colour, at, turn, size, **k)

    def ring(self, radius, r, colour, at, turn=(0, 0, 0), sides=22, wobble=0.0):
        def make(t):
            rows = []
            for i in range(sides):
                a = i / sides * math.tau
                rr = radius + random.uniform(-wobble, wobble)
                rows.append([t.verts.new(((rr + r * math.cos(b)) * math.cos(a), (rr + r * math.cos(b)) * math.sin(a), r * math.sin(b))) for b in [j / 6 * math.tau for j in range(6)]])
            for i in range(sides):
                p, q = rows[i], rows[(i + 1) % sides]
                for j in range(6):
                    t.faces.new((p[j], q[j], q[(j + 1) % 6], p[(j + 1) % 6])).smooth = True
        return self.add(make, colour, at, turn, bevel=0, soft=0, lumps=1e-6)

    def limb(self, a, b, r1, r2, colour, sides=9):
        a, b = Vector(a), Vector(b)
        d = b - a
        e = d.to_track_quat("Z", "Y").to_euler()
        self.tube(r1, d.length, colour, (a + b) / 2, (e.x, e.y, e.z), sides, r2, lumps=0.006)
        return self.ball((r2 * 2.05,) * 3, colour, b, detail=1, lumps=1e-6)

    def save(self):
        mesh = bpy.data.meshes.new(self.name)
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces)
        self.bm.to_mesh(mesh)
        mesh.materials.append(MAT)
        mesh.color_attributes.active_color_index = mesh.color_attributes.render_color_index = 0
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        if len(mesh.polygons) > MOST:           # a vehicle carries half a dozen of these
            obj.modifiers.new("Fewer", "DECIMATE").ratio = MOST / len(mesh.polygons)
        print(self.name, len(mesh.polygons))


def strap(p, x, width, height, y=0.0):
    p.box((0.035, width + 0.02, height + 0.02), STRAP, (x, y, height / 2), bevel=0.008, segments=1)


# Two packs side by side, their pockets out.
p = Piece("Packs")
for x, c in ((-0.23, CANVAS), (0.24, OLIVE)):
    lean = random.uniform(-0.08, 0.08)
    p.box((0.40, 0.30, 0.52), c, (x, 0, 0.27), (0.1, lean, 0), bevel=0.07, soft=1, lumps=0.05)
    p.box((0.38, 0.32, 0.12), c, (x, 0, 0.52), (0.1, lean, 0), bevel=0.04, soft=1, lumps=0.03)
    p.box((0.24, 0.10, 0.22), c, (x, -0.19, 0.20), bevel=0.035, soft=1, lumps=0.02)
    for s in (-0.1, 0.1):
        p.box((0.025, 0.36, 0.46), STRAP, (x + s, -0.01, 0.31), (0.1, lean, 0), bevel=0.006, segments=1)
p.save()

# A tarpaulin rolled up and strapped, with a bedroll on top.
p = Piece("Tarp")
p.tube(0.135, 1.15, CANVAS, (0, 0, 0.135), (0, math.pi / 2, 0), 16, soft=2, lumps=0.035)
p.tube(0.10, 0.85, TAN, (0.05, 0.03, 0.33), (0, math.pi / 2, 0.04), 14, soft=2, lumps=0.03)
for x in (-0.36, 0.0, 0.34):
    p.ring(0.145, 0.014, STRAP, (x, 0, 0.14), (0, math.pi / 2, 0), 16)
p.save()

p = Piece("Cans")
for x, c in ((-0.19, OLIVE), (0.0, TAN), (0.19, OLIVE)):
    p.box((0.165, 0.34, 0.42), c, (x, 0, 0.21), bevel=0.03)
    p.box((0.17, 0.24, 0.30), tuple(v * 0.7 for v in c), (x, 0, 0.21), bevel=0.02)
    for y in (-0.05, 0.05):
        p.box((0.10, 0.02, 0.05), c, (x, y, 0.445), bevel=0.006, segments=1)
    p.box((0.03, 0.14, 0.02), c, (x, 0, 0.47), bevel=0.006, segments=1)
    p.tube(0.028, 0.06, STEEL, (x, -0.12, 0.44), sides=8)
p.box((0.60, 0.03, 0.06), STEEL, (0, -0.18, 0.16), bevel=0.005, segments=1)
p.save()

p = Piece("Boxes")
for at, c, turn in (((-0.22, 0.02, 0.10), OLIVE, 0.05), ((0.20, -0.02, 0.10), OLIVE, -0.04), ((-0.02, 0.0, 0.30), CANVAS, 0.15)):
    p.box((0.36, 0.26, 0.20), c, at, (0, 0, turn), bevel=0.010)
    p.box((0.37, 0.27, 0.035), c, (at[0], at[1], at[2] + 0.085), (0, 0, turn), bevel=0.008)
    p.box((0.05, 0.29, 0.05), STEEL, (at[0], at[1], at[2] + 0.04), (0, 0, turn), bevel=0.006, segments=1)
p.save()

p = Piece("Crate")
for z in range(3):
    for y in (-0.19, 0.19):
        p.box((0.80, 0.025, 0.105), tuple(v * random.uniform(0.8, 1.15) for v in WOOD), (0, y, 0.06 + z * 0.115), bevel=0.005, segments=1)
    for x in (-0.39, 0.39):
        p.box((0.025, 0.37, 0.105), tuple(v * random.uniform(0.8, 1.15) for v in WOOD), (x, 0, 0.06 + z * 0.115), bevel=0.005, segments=1)
for y in range(4):
    p.box((0.82, 0.098, 0.022), tuple(v * random.uniform(0.8, 1.2) for v in WOOD), (0, -0.155 + y * 0.103, 0.36), bevel=0.005, segments=1)
for x in (-0.28, 0.28):
    p.box((0.06, 0.43, 0.03), WOOD, (x, 0, 0.375), bevel=0.005, segments=1)
p.save()

# A camouflage net in a heap, its garnish standing off in scraps.
p = Piece("Net")
for at, s in (((-0.25, 0, 0.12), (0.62, 0.44, 0.27)), ((0.22, 0.02, 0.13), (0.68, 0.42, 0.30)), ((0, -0.02, 0.21), (0.60, 0.36, 0.25))):
    p.ball(s, OLIVE, at, detail=3, lumps=0.11)
for i in range(170):
    a, b = random.uniform(0, math.tau), random.uniform(0.15, 1.35)
    at = Vector((math.cos(a) * math.cos(b) * 0.50, math.sin(a) * math.cos(b) * 0.22, 0.12 + math.sin(b) * 0.20))
    c = random.choice([OLIVE, CANVAS, TAN, (0.035, 0.045, 0.02), (0.07, 0.05, 0.03)])
    p.box((random.uniform(0.05, 0.12), random.uniform(0.03, 0.06), 0.006), c, at, (random.uniform(-0.9, 0.9), random.uniform(-0.9, 0.9), random.uniform(0, 3)), bevel=0)
p.save()

p = Piece("Links")
for i in range(5):
    x = -0.36 + i * 0.18
    rust = tuple(a * 0.6 + b * 0.4 for a, b in zip(STEEL, (0.12, 0.05, 0.025)))
    p.box((0.155, 0.40, 0.06), rust, (x, 0, 0.04), bevel=0.012)
    for y in (-0.11, 0.11):
        p.box((0.11, 0.14, 0.05), DARK, (x, y, 0.085), bevel=0.014)
    p.tube(0.022, 0.42, STEEL, (x + 0.09, 0, 0.04), (math.pi / 2, 0, 0), 8)
    p.box((0.05, 0.05, 0.10), rust, (x, 0, 0.10), bevel=0.012)
p.save()

p = Piece("Cable")
for i in range(5):
    p.ring(0.26 + random.uniform(-0.025, 0.025), 0.017, STEEL, (random.uniform(-0.02, 0.02), random.uniform(-0.02, 0.02), 0.02 + i * 0.022), (random.uniform(-0.05, 0.05), random.uniform(-0.05, 0.05), 0), 28, 0.006)
for a in (0.4, 2.4, 4.4):
    p.box((0.10, 0.03, 0.14), STRAP, (math.cos(a) * 0.26, math.sin(a) * 0.26, 0.06), (0, 0, a), bevel=0.008, segments=1)
p.save()

# The commander's hatch: a cupola ring with its episcopes, dark inside, the lid thrown back.
p = Piece("Hatch")
p.tube(0.33, 0.12, OLIVE, (0, 0, 0.06), sides=24, r2=0.30, bevel=0.008)
p.tube(0.235, 0.02, DARK, (0, 0, 0.123), sides=20)
for i in range(7):
    a = i / 7 * math.tau + 0.2
    p.box((0.05, 0.12, 0.07), OLIVE, (math.cos(a) * 0.285, math.sin(a) * 0.285, 0.13), (0, 0, a), bevel=0.01, segments=1)
    p.box((0.01, 0.09, 0.035), (0.02, 0.035, 0.045), (math.cos(a) * 0.312, math.sin(a) * 0.312, 0.14), (0, 0, a), bevel=0)
p.tube(0.24, 0.045, OLIVE, (0, 0.31, 0.34), (math.radians(80), 0, 0), sides=20, bevel=0.01)
p.tube(0.18, 0.03, CANVAS, (0, 0.28, 0.335), (math.radians(80), 0, 0), sides=18, bevel=0.008)
p.save()

# The commander, from the waist up, facing -y (the front once exported), hands on the ring.
p = Piece("Commander")
p.ball((0.36, 0.25, 0.34), OLIVE, (0, 0, 0.22), detail=3, lumps=0.02)
p.ball((0.43, 0.27, 0.38), OLIVE, (0, 0, 0.42), detail=3, lumps=0.02)
p.box((0.33, 0.27, 0.36), CANVAS, (0, -0.005, 0.40), bevel=0.05, soft=1, lumps=0.015)         # body armour
for x in (-0.10, 0.0, 0.10):
    p.box((0.085, 0.06, 0.13), CANVAS, (x, -0.155, 0.31), bevel=0.014)
p.box((0.07, 0.05, 0.15), DARK, (0.13, -0.14, 0.47), bevel=0.01)                               # the radio
for s in (-1, 1):
    p.limb((s * 0.205, 0, 0.54), (s * 0.29, -0.07, 0.30), 0.070, 0.052, OLIVE)
    p.limb((s * 0.29, -0.07, 0.30), (s * 0.18, -0.27, 0.19), 0.050, 0.038, OLIVE)
    p.ball((0.075, 0.11, 0.055), STRAP, (s * 0.165, -0.30, 0.175), detail=1, lumps=0.004)
p.tube(0.055, 0.12, SKIN, (0, 0.0, 0.62), sides=10, lumps=1e-6)
p.ball((0.155, 0.19, 0.215), SKIN, (0, -0.01, 0.74), detail=2, lumps=1e-6)
p.ball((0.225, 0.265, 0.20), OLIVE, (0, 0.012, 0.795), detail=3, lumps=0.004)                 # the crewman's helmet
for s in (-1, 1):
    p.ball((0.055, 0.10, 0.12), OLIVE, (s * 0.100, 0.005, 0.735), detail=2, lumps=1e-6)       # its ear cups
p.box((0.165, 0.05, 0.055), DARK, (0, -0.115, 0.80), bevel=0.018)                             # goggles
p.limb((0.095, -0.03, 0.70), (0.03, -0.115, 0.68), 0.008, 0.010, DARK, 6)                     # boom microphone
p.save()

# What a lorry's bare cab lacks. The front: brush guard, grille, lamps in their cages, bumper and tow hooks; its back lies on z = 0.
def front(name, width):
    p = Piece(name)
    half = width / 2
    p.box((width * 0.52, 0.03, 0.30), DARK, (0, -0.012, 0.22), bevel=0.01, segments=1)
    for i in range(6):
        p.box((width * 0.50, 0.03, 0.018), OLIVE, (0, -0.035, 0.095 + i * 0.05), bevel=0.004, segments=1)
    for s in (-1, 1):
        x = s * (half - 0.16)
        p.box((0.28, 0.07, 0.24), OLIVE, (x, -0.03, 0.24), bevel=0.02)
        p.tube(0.085, 0.03, STEEL, (x, -0.075, 0.24), (math.pi / 2, 0, 0), 16)
        p.tube(0.070, 0.02, (0.75, 0.73, 0.62), (x, -0.092, 0.24), (math.pi / 2, 0, 0), 16)
        p.box((0.06, 0.02, 0.05), (0.55, 0.20, 0.02), (x + s * 0.10, -0.07, 0.24), bevel=0.006, segments=1)
        for dx in (-0.09, 0.0, 0.09):
            p.box((0.012, 0.012, 0.24), STEEL, (x + dx, -0.125, 0.24), bevel=0)
        p.box((0.05, 0.11, 0.10), STEEL, (s * half * 0.45, -0.17, 0.0), bevel=0.012)
    p.box((width, 0.14, 0.14), STEEL, (0, -0.07, 0.0), bevel=0.025)
    for z in (0.12, 0.40):
        p.box((width * 0.62, 0.025, 0.025), STEEL, (0, -0.145, z), bevel=0.005, segments=1)
    for x in (-0.3, 0.0, 0.3):
        p.box((0.025, 0.025, 0.36), STEEL, (x * width, -0.145, 0.24), bevel=0.005, segments=1)
    p.save()


front("Front", 1.9)
front("FrontNarrow", 1.35)

# A wing mirror, its arm reaching out along +x from the cab's side; the other side turns it half round.
p = Piece("Mirror")
for z in (0.10, 0.42):
    p.box((0.30, 0.02, 0.02), STEEL, (0.13, 0, z), bevel=0.004, segments=1)
p.box((0.20, 0.06, 0.40), OLIVE, (0.30, 0, 0.26), bevel=0.02)
for y in (-0.034, 0.034):
    p.box((0.16, 0.008, 0.34), (0.10, 0.13, 0.15), (0.30, y, 0.26), bevel=0.003, segments=1)
p.save()

# A cab door on the +x side: the gap round it, its window, handle, hinges and step.
p = Piece("Door")
for z in (0.0, 1.16):
    p.box((0.03, 0.86, 0.03), DARK, (0, 0, z), bevel=0)
for y in (-0.43, 0.43):
    p.box((0.03, 0.03, 1.19), DARK, (0, y, 0.58), bevel=0)
p.box((0.03, 0.66, 0.48), OLIVE, (0.005, 0, 0.84), bevel=0.012)
p.box((0.02, 0.56, 0.38), (0.025, 0.045, 0.05), (0.018, 0, 0.84), bevel=0.012)
p.box((0.05, 0.16, 0.035), STEEL, (0.02, 0.27, 0.48), bevel=0.01, segments=1)
for z in (0.2, 0.95):
    p.box((0.05, 0.05, 0.10), STEEL, (0.01, -0.43, z), bevel=0.01, segments=1)
p.box((0.14, 0.55, 0.035), STEEL, (0.06, 0, -0.16), bevel=0.008, segments=1)
p.save()

# Marker lamps, a beacon and a horn across the cab roof.
p = Piece("Beacon")
p.box((0.75, 0.05, 0.05), OLIVE, (0, 0, 0.03), bevel=0.01)
p.tube(0.06, 0.12, (0.55, 0.20, 0.02), (0.27, 0, 0.11), sides=14, bevel=0.012)
for x in (-0.30, -0.15, 0.0):
    p.box((0.07, 0.06, 0.05), (0.55, 0.24, 0.03), (x, -0.01, 0.07), bevel=0.01, segments=1)
p.save()

p = Piece("Spare")
p.tube(0.46, 0.30, DARK, (0, 0, 0.15), sides=26, bevel=0.05)
p.tube(0.25, 0.31, OLIVE, (0, 0, 0.155), sides=20, bevel=0.01)
p.tube(0.10, 0.34, STEEL, (0, 0, 0.17), sides=12, bevel=0.01)
for i in range(8):
    a = i / 8 * math.tau
    p.tube(0.018, 0.33, STEEL, (math.cos(a) * 0.18, math.sin(a) * 0.18, 0.165), sides=6)
p.save()

bpy.ops.export_scene.gltf(filepath=sys.argv[1], export_format="GLB", export_yup=True, export_apply=True, export_vertex_color="ACTIVE", export_tangents=False)
