"""Modelling kit for the Blender-made DOMINION buildings (run inside Blender: blender -b -P build_X.py).

Coordinates are the game's: metres, x right, y up, z towards the front of the building. Blender is Z-up with the front
at -Y, so every point goes through P(). Parts are collected per ROLE (a material name the game dresses with the shared
PBR sets: native/godot/scripts/building_models.gd), merged into one mesh per role, given UVs in metres (a texture tile
keeps its real size on every face), smoothed by angle, and exported as a .glb with no textures inside.

Real Blender tools are used where they earn their keep: bmesh bevels for the chamfered concrete edges, boolean cuts for
splayed firing ports and vision slits, height-field meshes for the earth and the camouflage net, curves for wire.
"""
import math
import random
import bpy
import bmesh
from mathutils import Vector, Matrix, Quaternion

# role -> preview colour (the game replaces it with the role's PBR material)
PREVIEW = {
    "wall_concrete": (0.55, 0.55, 0.53), "camo": (0.30, 0.36, 0.22), "earth": (0.30, 0.22, 0.14), "turf": (0.45, 0.40, 0.20),
    "gravel": (0.45, 0.43, 0.40), "asphalt": (0.12, 0.12, 0.13), "wood": (0.35, 0.27, 0.18), "metal": (0.5, 0.52, 0.54),
    "steel_dark": (0.12, 0.14, 0.15), "sandbag": (0.62, 0.55, 0.40), "hazard": (0.85, 0.65, 0.1), "net": (0.20, 0.27, 0.15),
    "dark": (0.02, 0.02, 0.02), "glow_warm": (1.0, 0.85, 0.55), "glow_red": (1.0, 0.2, 0.15), "banner": (0.8, 0.8, 0.8),
    "glow_green": (0.4, 1.0, 0.4), "olive_paint": (0.30, 0.34, 0.22),
    "cladding": (0.8, 0.82, 0.84), "glass": (0.12, 0.2, 0.26), "glow_cyan": (0.6, 0.85, 1.0), "pavers": (0.6, 0.6, 0.58),
    "paint": (0.8, 0.8, 0.8), "stone": (0.7, 0.66, 0.58), "plaster": (0.8, 0.75, 0.62), "brick": (0.55, 0.28, 0.2), "roof_slate": (0.25, 0.27, 0.3), "roof_tile": (0.6, 0.3, 0.2), "copper": (0.3, 0.55, 0.5), "gold": (0.85, 0.65, 0.2), "glow_dim": (0.45, 0.75, 1.0), "leaf": (0.2, 0.4, 0.15), "solar": (0.05, 0.09, 0.16),
}


MOVES = "move_"          # the objects whose parts move in the game are named move_<role>
KINDS = {"spin": 1, "wheel": 2, "nod": 3, "cloth": 4, "rod": 5, "slide": 6}


def P(x, y, z):
    """A game point as a Blender vector."""
    return Vector((x, -z, y))


def _hull(points):
    bm = bmesh.new()
    verts = [bm.verts.new(P(*p)) for p in points]
    bmesh.ops.convex_hull(bm, input=verts)
    return bm


def _settle(role, tint):
    """Outdoor colours: paint loses the brightness it left the tin with, banked grass is dry rather than lawn green."""
    if role == "paint":
        grey = 0.30 * tint[0] + 0.59 * tint[1] + 0.11 * tint[2]
        return tuple((grey + (c - grey) * 0.72) * 0.94 for c in tint)
    if role == "turf":
        return tuple(0.42 * c + 0.58 * d for c, d in zip(tint, (0.56, 0.62, 0.40)))
    return tint


class Model:
    def __init__(self, name):
        self.name = name
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.parts = {}
        self.rng = random.Random(7)
        self._cache = {}
        self.stack = []
        self.markers = []
        self.role_map = {}      # a role drawn as another (a regional style swaps slate for tile, say)
        self.role_tint = {}     # a colour multiplied into every part of a role
        self.motion = None      # (kind, pivot, heading, speed, reach) of the parts being added, see moving()
        self.part = 1.0         # goes into the colours' alpha: which house of a block this belongs to (build_homes.py)

    # ------------------------------------------------------------ accumulation
    def _acc(self, role):
        if role not in self.parts:
            bm = bmesh.new()
            bm.loops.layers.float_color.new("Color")
            if role.startswith(MOVES):
                for name in ("UVMap", "Pivot", "Way", "Pace"):
                    bm.loops.layers.uv.new(name)
            self.parts[role] = bm
        return self.parts[role]

    _MARINE_NAMES = {"port", "shipyard", "offshore_rig"}
    _FIXED_PAD_NAMES = {"airfield", "helipad", "forwardBase", "port", "shipyard", "offshore_rig", "leisure_wharf"}

    def _is_prop_asset(self):
        return str(self.name).startswith(("tree", "rock", "ground", "bush", "pine", "oak", "palm", "site_"))

    def add(self, role, src, matrix=None, tint=(1, 1, 1), jitter=0.0):
        """Append a bmesh (in Blender space) to a role, transformed by matrix and tinted."""
        role = self.role_map.get(role, role)
        if role in self.role_tint:
            tint = tuple(a * b for a, b in zip(tint, self.role_tint[role]))
        if not str(role).startswith("glow"):
            tint = tuple(min(1.04, 1.0 + (c - 1.0) * 0.12) if c > 1.0 else c for c in tint)
        if not str(self.name).startswith("homes_"):
            tint = _settle(role, tint)
        if self.motion:
            role = MOVES + role
        acc = self._acc(role)
        tmp = src.copy()
        for f in reversed(self.stack):
            matrix = f if matrix is None else f @ matrix
        if matrix is not None:
            bmesh.ops.transform(tmp, matrix=matrix, verts=tmp.verts)
        mesh = bpy.data.meshes.new("t")
        tmp.to_mesh(mesh)
        tmp.free()
        n0 = len(acc.faces)
        acc.from_mesh(mesh)
        bpy.data.meshes.remove(mesh)
        acc.faces.ensure_lookup_table()
        layer = acc.loops.layers.float_color.get("Color")
        for f in acc.faces[n0:]:
            k = 1.0 + self.rng.uniform(-jitter, jitter) if jitter else 1.0
            for l in f.loops:
                l[layer] = (tint[0] * k, tint[1] * k, tint[2] * k, self.part)
        if self.motion:
            kind, pivot, heading, speed, reach = self.motion
            uv = acc.loops.layers.uv
            values = ((uv["Pivot"], (pivot[0], pivot[1])), (uv["Way"], (pivot[2], kind + (reach + 8.0) / 16.0)), (uv["Pace"], (speed, heading)))
            for f in acc.faces[n0:]:
                for l in f.loops:
                    for lay, (u, v) in values:
                        l[lay].uv = (u, 1.0 - v)          # (glTF counts v from the top)

    def add_object(self, role, obj, tint=(1, 1, 1)):
        """A Blender object with modifiers: evaluate them, bring the result in world space, append."""
        dg = bpy.context.evaluated_depsgraph_get()
        ev = obj.evaluated_get(dg)
        mesh = bpy.data.meshes.new_from_object(ev)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bpy.data.meshes.remove(mesh)
        self.add(role, bm, obj.matrix_world.copy(), tint)
        bm.free()

    def matrix_seed(self):
        """A number that differs from one frame to the next, for small variations that must come out the same on every run."""
        t = sum((m.translation for m in self.stack), Vector((0.0, 0.0, 0.0)))
        return t.x * 1.7 + t.y * 3.1 + t.z * 0.9

    def marker(self, name, pos):
        """An empty node the game reads (Smoke_Industry_0 ... for chimney smoke), at a game point."""
        self.markers.append((name, P(*pos)))

    def frame(self, pos=(0, 0, 0), yaw=0.0, pitch=0.0):
        """`with m.frame(pos, yaw, pitch):` everything inside is placed relative to pos, turned about the up axis, then tipped about x."""
        return _Frame(self, Matrix.Translation(P(*pos)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(pitch, 4, "X"))

    def moving(self, kind, pivot, axis=(0, 0, 1), speed=1.0, reach=0.0):
        """`with m.moving("spin", pivot):` the parts added inside turn or swing in the game (shaders/moving_part.gdshaderinc). They become
        an object of their own, and each vertex carries its pivot and its motion.
        spin: round the up axis; wheel: round a level axis; nod: to and fro round a level axis, `reach` radians; rod: up and down by
        `reach` metres in step with the nod; slide: to and fro along `axis`; cloth: a flag `reach` metres long that flies along `axis`.
        speed: radians a second."""
        return _Moving(self, KINDS[kind], pivot, axis, speed, reach)

    def cloth(self, x, y0, y1, z0, z1, role="banner"):
        """A flag on its pole at z0, flying toward z1: a sheet with enough folds to wave, its picture coordinates 0..1."""
        nu, nv = 10, 5
        bm = bmesh.new()
        rows = [[bm.verts.new(P(x, y0 + (y1 - y0) * j / nv, z0 + (z1 - z0) * i / nu)) for i in range(nu + 1)] for j in range(nv + 1)]
        for j in range(nv):
            for i in range(nu):
                bm.faces.new((rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]))
        bm.normal_update()
        with self.moving("cloth", (x, (y0 + y1) / 2, z0), (0, 0, 1 if z1 > z0 else -1), 1.0, abs(z1 - z0)):
            n0 = len(self._acc(MOVES + role).faces)
            self.add(role, bm)
        bm.free()
        acc = self._acc(MOVES + role)
        acc.faces.ensure_lookup_table()
        uv = acc.loops.layers.uv["UVMap"]
        for k, f in enumerate(acc.faces[n0:]):
            j, i = divmod(k, nu)
            for l, (a, b) in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
                l[uv].uv = ((i + a) / nu, (j + b) / nv)

    # ------------------------------------------------------------ primitives
    def box(self, role, lo, hi, bevel=0.0, seg=2, yaw=0.0, tint=(1, 1, 1), about=None):
        """An axis-aligned box from lo to hi (game coords), chamfered by `bevel`, turned `yaw` about `about` (default its centre)."""
        if role == "banner" and hi[0] - lo[0] <= 0.045 and hi[1] - lo[1] >= 0.45:      # a flag on a pole, not a board on a wall
            return self.cloth((lo[0] + hi[0]) / 2, lo[1], hi[1], lo[2], hi[2])
        dx, dy, dz = hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2]
        if self.name not in self._MARINE_NAMES and not self._is_prop_asset() and not self.stack:
            # Suppress bright car-park bay stripes and wide flat yard carpets that hide district.gdshader
            if role == "wall_concrete" and hi[1] <= 0.25 and dy <= 0.03 and tint[0] >= 1.25:
                return
            if hi[1] <= 0.22 and dy <= 0.12 and role in ("gravel", "turf", "pavers", "asphalt", "wall_concrete"):
                if self.name == "airfield":
                    if role in ("turf", "gravel") and (dx >= 12.0 or dz >= 14.0):
                        return
                elif self.name == "helipad":
                    if dx >= 14.0 and dz >= 9.0:
                        return
                elif (dx >= 11.5 and dz >= 3.5) or dx >= 14.0 or dz >= 14.0:
                    return
            # Extend structural ground-floor walls/plinths slightly below grade so sloped hex rims never show air gaps
            if yaw == 0.0 and 0.04 <= lo[1] <= 0.18 and hi[1] >= 0.55 and dx >= 1.1 and dz >= 1.1 and role in ("stone", "brick", "plaster", "wall_concrete", "cladding", "wood"):
                lo = (lo[0], -0.55, lo[2])
                dy = hi[1] - lo[1]
        key = ("box", round(hi[0] - lo[0], 4), round(hi[1] - lo[1], 4), round(hi[2] - lo[2], 4), bevel, seg)
        if key not in self._cache:
            bm = bmesh.new()
            bmesh.ops.create_cube(bm, size=1.0)
            for v in bm.verts:
                v.co = Vector((v.co.x * (hi[0] - lo[0]), v.co.y * (hi[2] - lo[2]), v.co.z * (hi[1] - lo[1])))
            if bevel > 0.0:
                b = min(bevel, (hi[0] - lo[0]) * 0.45, (hi[1] - lo[1]) * 0.45, (hi[2] - lo[2]) * 0.45)
                bmesh.ops.bevel(bm, geom=list(bm.edges), offset=b, segments=seg, affect="EDGES", profile=0.6)
            self._cache[key] = bm
        centre = ((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2)
        m = Matrix.Translation(P(*centre))
        if yaw:
            c = P(*(about if about else centre))
            m = Matrix.Translation(c) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Translation(-c) @ m
        self.add(role, self._cache[key], m, tint)

    def cyl(self, role, base, r, h, seg=12, r2=None, tint=(1, 1, 1), cap=True):
        """A vertical cylinder or cone frustum standing on `base`."""
        if self.name not in self._MARINE_NAMES and not self._is_prop_asset() and not self.stack:
            if 0.04 <= base[1] <= 0.18 and h >= 1.6 and r >= 0.45 and r2 is None and role in ("stone", "brick", "plaster", "wall_concrete", "cladding", "paint"):
                drop = base[1] - (-0.45)
                base = (base[0], -0.45, base[2])
                h = h + drop
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=cap, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=h)
        self.add(role, bm, Matrix.Translation(P(base[0], base[1] + h / 2, base[2])) , tint)
        bm.free()

    def pipe(self, role, a, b, r, seg=8, tint=(1, 1, 1), r2=None):
        """A cylinder between two game points."""
        pa, pb = P(*a), P(*b)
        d = pb - pa
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=d.length)
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        self.add(role, bm, Matrix.Translation((pa + pb) / 2) @ rot, tint)
        bm.free()

    def dome(self, role, c, r, h, seg=14, rings=5, tint=(1, 1, 1)):
        if role == "leaf" and h >= 0.28 and not str(self.name).startswith("homes_"):      # a bush is ragged, never a ball
            from bl_civic import clump
            rng = random.Random(int(c[0] * 91 + c[2] * 57))
            clump(self, (c[0], c[1] + h * 0.35, c[2]), max(r, h) * 0.95, rng, (0.28, 0.38, 0.19), c[1], h * 1.4)
            return
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings * 2, radius=1.0)
        for v in list(bm.verts):
            if v.co.z < -1e-4:
                bm.verts.remove(v)
        for v in bm.verts:
            v.co = Vector((v.co.x * r, v.co.y * r, v.co.z * h))
        self.add(role, bm, Matrix.Translation(P(*c)), tint)
        bm.free()

    def geodome(self, role, c, r, h, freq=2, tint=(1, 1, 1), jitter=0.06):
        """A geodesic dome (a radome): flat triangular panels, each a touch different in tone, seams between them."""
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=freq, radius=1.0)
        for v in list(bm.verts):
            if v.co.z < -0.01:
                bm.verts.remove(v)
        for v in bm.verts:
            v.co = Vector((v.co.x * r, v.co.y * r, max(v.co.z, 0.0) * h))
        for f in bm.faces:
            f.material_index = 1
        self.add(role, bm, Matrix.Translation(P(*c)), tint, jitter)
        bm.free()

    def tube(self, role, base, r_out, r_in, h, seg=16, tint=(1, 1, 1)):
        """A vertical ring (a fan housing, a pipe flange): walls inside and out, flat top and bottom."""
        bm = bmesh.new()
        ring = lambda r, z: [bm.verts.new(Vector((math.cos(math.tau * i / seg) * r, math.sin(math.tau * i / seg) * r, z))) for i in range(seg)]
        ob, ot, ib, it = ring(r_out, 0.0), ring(r_out, h), ring(r_in, 0.0), ring(r_in, h)
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((ob[i], ob[j], ot[j], ot[i]))
            bm.faces.new((ib[j], ib[i], it[i], it[j]))
            bm.faces.new((ot[i], ot[j], it[j], it[i]))
            bm.faces.new((ob[j], ob[i], ib[i], ib[j]))
        self.add(role, bm, Matrix.Translation(P(*base)), tint)
        bm.free()

    def lathe(self, role, base, profile, seg=24, tint=(1, 1, 1)):
        """A solid of revolution about the vertical axis at base: profile is a closed polygon of (radius, height) that
        starts and ends on the axis (radius 0): dishes, domes, nose cones, flared bowls."""
        bm = bmesh.new()
        rings = []
        for r, y in profile:
            if r < 1e-6:
                rings.append([bm.verts.new(Vector((0, 0, y)))] * seg)
            else:
                rings.append([bm.verts.new(Vector((math.cos(math.tau * j / seg) * r, math.sin(math.tau * j / seg) * r, y))) for j in range(seg)])
        for i in range(len(profile) - 1):
            for j in range(seg):
                k = (j + 1) % seg
                vs = []
                for v in (rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]):
                    if v not in vs:
                        vs.append(v)
                if len(vs) >= 3:
                    try:
                        bm.faces.new(vs)
                    except ValueError:
                        pass
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        self.add(role, bm, Matrix.Translation(P(*base)), tint)
        bm.free()

    def loft(self, role, stations, outward_from=None, inward=False, tint=(1, 1, 1), jitter=0.0):
        """A skinned surface through stations (each a list of game points, all the same length): quads between
        neighbours. Faces are turned to look away from `outward_from` (or towards it when `inward`)."""
        bm = bmesh.new()
        rows = [[bm.verts.new(P(*p)) for p in st] for st in stations]
        for i in range(len(rows) - 1):
            for j in range(len(rows[i]) - 1):
                try:
                    f = bm.faces.new((rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1]))
                except ValueError:
                    continue
                if outward_from is not None:
                    d = f.calc_center_median() - P(*outward_from)
                    if (f.normal.dot(d) < 0) != inward:
                        f.normal_flip()
        self.add(role, bm, None, tint, jitter)
        bm.free()

    def vault(self, role, cx, z0, z1, hw, y0, rise, seg=12, thick=0.0, tint=(1, 1, 1)):
        """A barrel vault (a hangar, a hall roof) along z from z0 to z1: half an ellipse from y0 up by `rise`. With `thick`
        an inner skin is added so it reads from inside."""
        arc = lambda r_, up: [(cx + (hw + r_) * math.sin(-math.pi / 2 + math.pi * k / seg), y0 + (rise + up) * math.cos(-math.pi / 2 + math.pi * k / seg), 0) for k in range(seg + 1)]
        outer = arc(0.0, 0.0)
        mid = ((z0 + z1) / 2)
        self.loft(role, [[(x, y, z0) for x, y, _ in outer], [(x, y, z1) for x, y, _ in outer]], outward_from=(cx, y0, mid), tint=tint)
        if thick:
            inner = arc(-thick, -thick)
            self.loft(role, [[(x, y, z0) for x, y, _ in inner], [(x, y, z1) for x, y, _ in inner]], outward_from=(cx, y0, mid), inward=True, tint=tint)

    def hull(self, role, points, tint=(1, 1, 1)):
        """The convex solid through some game points (wedges, frusta, teeth)."""
        bm = _hull(points)
        self.add(role, bm, None, tint)
        bm.free()

    def grid(self, role, x0, x1, z0, z1, height, nx=24, nz=12, tint=(1, 1, 1), base=0.0):
        """A height-field surface over x0..x1, z0..z1: height(x, z) metres above `base`."""
        bm = bmesh.new()
        rows = []
        for j in range(nz + 1):
            z = z1 + (z0 - z1) * j / nz          # by = -z ascends with j
            row = []
            for i in range(nx + 1):
                x = x0 + (x1 - x0) * i / nx
                row.append(bm.verts.new(P(x, base + height(x, z), z)))
            rows.append(row)
        for j in range(nz):
            for i in range(nx):
                if max(v.co.z for v in (rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i])) < base - 0.4:
                    continue                  # (outside the heap: nothing there)
                try:
                    bm.faces.new((rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]))
                except ValueError:
                    pass
        for v in [v for v in bm.verts if not v.link_faces]:
            bm.verts.remove(v)
        self.add(role, bm, None, tint)
        bm.free()

    def polygon(self, role, pts, y, thick=0.02, tint=(1, 1, 1)):
        """A flat slab with a polygonal outline (x, z pairs) at height y."""
        if self.name not in self._MARINE_NAMES and not self._is_prop_asset():
            max_r = max((math.hypot(x, z) for x, z in pts), default=0.0)
            if max_r >= 9.0 and y <= 0.25:
                return
        bm = bmesh.new()
        lo = [bm.verts.new(P(x, y, z)) for x, z in pts]
        f = bm.faces.new(lo)
        if f.normal.z < 0:
            f.normal_flip()
        res = bmesh.ops.extrude_face_region(bm, geom=[f])
        vs = [e for e in res["geom"] if isinstance(e, bmesh.types.BMVert)]
        bmesh.ops.translate(bm, vec=Vector((0, 0, thick)), verts=vs)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        self.add(role, bm, None, tint)
        bm.free()

    # ------------------------------------------------------------ booleans
    def cut_box(self, role, lo, hi, cutters, bevel=0.0, seg=2, tint=(1, 1, 1)):
        """A box with holes: each cutter is a list of game points (their convex hull is subtracted)."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co = Vector((v.co.x * (hi[0] - lo[0]), v.co.y * (hi[2] - lo[2]), v.co.z * (hi[1] - lo[1])))
        if bevel > 0.0:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=seg, affect="EDGES", profile=0.6)
        centre = ((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2)
        mesh = bpy.data.meshes.new("wall")
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new("wall", mesh)
        obj.location = P(*centre)
        bpy.context.scene.collection.objects.link(obj)
        tools = []
        for pts in cutters:
            cb = _hull(pts)
            cm = bpy.data.meshes.new("cut")
            cb.to_mesh(cm)
            cb.free()
            co = bpy.data.objects.new("cut", cm)
            bpy.context.scene.collection.objects.link(co)
            mod = obj.modifiers.new("b", "BOOLEAN")
            mod.operation = "DIFFERENCE"
            mod.solver = "EXACT"
            mod.object = co
            tools.append(co)
        bpy.context.view_layer.update()
        self.add_object(role, obj, tint)
        for t in tools + [obj]:
            bpy.data.objects.remove(t, do_unlink=True)

    # ------------------------------------------------------------ wire
    def wire(self, role, pts, r=0.012, seg=4, tint=(1, 1, 1)):
        """A thin wire along a polyline of game points, built as a bevelled curve."""
        cu = bpy.data.curves.new("w", "CURVE")
        cu.dimensions = "3D"
        cu.bevel_depth = r
        cu.bevel_resolution = max(0, seg // 2 - 1)
        sp = cu.splines.new("POLY")
        sp.points.add(len(pts) - 1)
        for p, q in zip(sp.points, pts):
            v = P(*q)
            p.co = (v.x, v.y, v.z, 1.0)
        obj = bpy.data.objects.new("w", cu)
        bpy.context.scene.collection.objects.link(obj)
        bpy.context.view_layer.update()
        self.add_object(role, obj, tint)
        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.curves.remove(cu)

    # ------------------------------------------------------------ finish
    def finish(self, out_path, smooth_angle=38.0):
        scene = bpy.context.scene
        # Subtle silhouette boost for compact land buildings while keeping footprints safely inside the hex
        if self.name not in self._FIXED_PAD_NAMES and not self._is_prop_asset() and not str(self.name).startswith(("homes_", "fort_")):
            max_h = max((math.hypot(v.co.x, v.co.y) for bm in self.parts.values() for v in bm.verts if v.co.z > 0.25), default=0.0)
            if 0.5 < max_h < 9.6:
                sx = min(1.10, 10.2 / max_h)
                sy = min(1.13, 1.0 + (sx - 1.0) * 1.25)
                for bm in self.parts.values():
                    for v in bm.verts:
                        v.co.x *= sx
                        v.co.y *= sx
                        if v.co.z > 0.10:
                            v.co.z = 0.10 + (v.co.z - 0.10) * sy
                for role, bm in self.parts.items():
                    if role.startswith(MOVES):                       # (the pivots go with the parts)
                        at, way = bm.loops.layers.uv["Pivot"], bm.loops.layers.uv["Way"]
                        for f in bm.faces:
                            for l in f.loops:
                                u, v = l[at].uv
                                y = 1.0 - v
                                l[at].uv = (u * sx, 1.0 - (0.10 + (y - 0.10) * sy if y > 0.10 else y))
                                l[way].uv.x *= sx
                self.markers = [(n, Vector((p.x * sx, p.y * sx, 0.10 + (p.z - 0.10) * sy if p.z > 0.10 else p.z))) for n, p in self.markers]
        for role, bm in self.parts.items():
            if not bm.faces:
                continue
            if role != MOVES + "banner":
                _uvs(bm)
            ang = math.radians(smooth_angle)
            for e in bm.edges:
                e.smooth = True
                if len(e.link_faces) == 2 and (e.calc_face_angle(0.0) > ang or (e.link_faces[0].material_index == 1 and e.link_faces[1].material_index == 1)):
                    e.smooth = False
            for f in bm.faces:
                f.material_index = 0
            for f in bm.faces:
                f.smooth = True
            mesh = bpy.data.meshes.new(role)
            bm.to_mesh(mesh)
            if mesh.color_attributes:
                mesh.color_attributes.active_color = mesh.color_attributes[0]
                mesh.color_attributes.render_color_index = 0
            obj = bpy.data.objects.new(role, mesh)
            scene.collection.objects.link(obj)
            role = role.removeprefix(MOVES)                          # (the object keeps the prefix, the material is the role's)
            mat = bpy.data.materials.new(role)
            mat.use_nodes = True
            bsdf = mat.node_tree.nodes.get("Principled BSDF")
            col = PREVIEW.get(role, (0.5, 0.5, 0.5))
            bsdf.inputs["Base Color"].default_value = (*col, 1.0)
            if role.startswith("glow"):
                bsdf.inputs["Emission Color"].default_value = (*col, 1.0)
                bsdf.inputs["Emission Strength"].default_value = 2.0
            obj.data.materials.append(mat)
        for name, pos in self.markers:
            e = bpy.data.objects.new(name, None)
            e.location = pos
            scene.collection.objects.link(e)
        bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB", export_apply=True, export_yup=True,
                                  export_materials="EXPORT", export_image_format="NONE", export_texcoords=True,
                                  export_normals=True, export_vertex_color="ACTIVE", export_cameras=False, export_lights=False)
        tris = sum(len(b.faces) for b in self.parts.values())
        print("MODEL %s: %d roles, %d faces -> %s" % (self.name, len(self.parts), tris, out_path))


class _Moving:
    def __init__(self, model, kind, pivot, axis, speed, reach):
        place = Matrix.Identity(4)
        for f in model.stack:
            place = place @ f
        at = place @ P(*pivot)
        way = place.to_3x3() @ P(*axis)
        self.model, self.motion = model, (kind, (at.x, at.z, -at.y), math.atan2(way.x, -way.y), speed, reach)

    def __enter__(self):
        self.model.motion = self.motion

    def __exit__(self, *a):
        self.model.motion = None


class _Frame:
    def __init__(self, model, matrix):
        self.model, self.matrix = model, matrix

    def __enter__(self):
        self.model.stack.append(self.matrix)

    def __exit__(self, *a):
        self.model.stack.pop()


def hexc(h, k=1.0):
    """A sRGB hex colour as the linear tint the game multiplies a role's colour by."""
    h = h.lstrip("#")
    out = []
    for i in (0, 2, 4):
        v = int(h[i:i + 2], 16) / 255.0
        out.append(k * (v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4))
    return tuple(out)


def _uvs(bm):
    """UVs in metres: each face is projected along its dominant axis."""
    uv = bm.loops.layers.uv.get("UVMap") or bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for l in f.loops:
            p = l.vert.co
            if az >= ax and az >= ay:
                u, v = p.x, p.y
            elif ax >= ay:
                u, v = p.y, p.z
            else:
                u, v = p.x, p.z
            l[uv].uv = (u, v)
