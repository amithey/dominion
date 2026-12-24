"""The trees and shrubs: trunks and limbs grown in code, crowns hung with the leaf clusters rendered in Blender.

    python build_trees.py <out_dir>          (needs only numpy)

Seven species, two or three variants each, in a near, a middle (_mid) and a far (_far) version, and the shrubs (ground_shrub_*).
A crown is a handful of billows round the ends of the limbs; each billow is covered with crossed cards of one leaf cluster
(assets/art/foliage/leaf_clusters.png, build_foliage_textures.py), so the edge is ragged, the sky shows through and the branches
stand bare in winter. The normals point out of the crown, not out of the cards, so it is lit as one round body. Metres, y up,
standing on the origin. Two materials: `wood` (vertex colour) and `leafcard` (the atlas times the vertex
colour); shaders/tree_blender.gdshader and shaders/tree_cards.gdshader dress them, scripts/env_trees.gd plants them.
"""
import json
import math
import os
import random
import struct
import sys

import numpy as np

OAK, BIRCH, PINE, SPRUCE = range(4)   # columns of the atlas
GREENS = {"oak": ("4a5e28", "73853a"), "birch": ("6d7f36", "a0a64a"), "pine": ("3d5338", "5f7549"), "spruce": ("2c4431", "46603f"),
          "poplar": ("5a7133", "879644"), "willow": ("76853f", "a5aa5c"), "shrub": ("56692f", "84893f"), "blossom": ("b9a77a", "e0d3b4")}
LODS = ("", "_mid", "_far")


def linear(h):
    c = np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def unit(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-9)


class Part:
    def __init__(self):
        self.p, self.n, self.uv, self.c, self.i = [], [], [], [], []

    def add(self, p, n, uv, c, tris):
        base = len(self.p)
        self.p += [tuple(x) for x in p]
        self.n += [tuple(x) for x in n]
        self.uv += uv
        self.c += c
        self.i += [base + k for t in tris for k in t]


class Tree:
    def __init__(self, seed, lod):
        self.shape = random.Random(seed)        # the silhouette: the same at every distance
        self.rng = random.Random(seed * 7 + lod)   # the detail
        self.lod = lod
        self.wood, self.leaf = Part(), Part()

    # ------------------------------------------------------------ wood
    def limb(self, pts, r0, r1, colour, sides=None):
        sides = sides or (7, 5, 3)[self.lod]
        pts = [np.asarray(p, float) for p in pts]
        ring, n, c = [], [], []
        for k, p in enumerate(pts):
            d = unit(pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)])
            a = unit(np.cross(d, [0.3, 0.1, 1.0]))
            b = np.cross(d, a)
            r = r0 + (r1 - r0) * k / (len(pts) - 1)
            for s in range(sides):
                o = a * math.cos(math.tau * s / sides) + b * math.sin(math.tau * s / sides)
                ring.append(p + o * r)
                n.append(o)
                shade = 0.86 + 0.28 * ((s * 7 + k * 3) % 5) / 4
                c.append((*(colour * shade), 1.0))
        tris = []
        for k in range(len(pts) - 1):
            for s in range(sides):
                e = (s + 1) % sides
                a, b, cc, d = k * sides + s, k * sides + e, (k + 1) * sides + s, (k + 1) * sides + e
                tris += [(a, cc, b), (b, cc, d)]
        self.wood.add(ring, n, [(0.0, 0.0)] * len(ring), c, tris)

    def bowed(self, a, b, bend, steps):
        a, b = np.asarray(a, float), np.asarray(b, float)
        side = np.array([self.rng.uniform(-1, 1), self.rng.uniform(-0.2, 0.6), self.rng.uniform(-1, 1)]) * bend
        steps = max(1, steps - self.lod)
        return [a + (b - a) * k / steps + side * math.sin(math.pi * k / steps) for k in range(steps + 1)]

    # ------------------------------------------------------------ leaves
    def card(self, at, grow, across, size, cell, colour, centre, fold=0.0, width=1.0):
        """One cluster: the branch leaves `at` along `grow`. `fold` drops both edges (a bough)."""
        grow, across = unit(grow), unit(across)
        face = np.cross(across, grow)
        u0, v0 = cell * 0.25, 0.0
        half = size * 0.5 * width
        cols = (-1, 0, 1) if fold else (-1, 1)
        p, n, uv = [], [], []
        for t in (0.0, 1.0):
            for x in cols:
                q = at + grow * size * t + across * half * x + face * (-abs(x) * fold * half)
                p.append(q)
                n.append(unit(unit(q - centre) + np.array([0, 0.35, 0])))
                uv.append((u0 + (x * 0.5 + 0.5) * 0.246 + 0.002, v0 + (1 - t) * 0.498 + 0.001))
        c = [(*np.clip(colour, 0, 1), 1.0)] * len(p)
        k = len(cols)
        tris = []
        for x in range(k - 1):
            tris += [(x, x + k, x + 1), (x + 1, x + k, x + k + 1)]
        self.leaf.add(p, n, uv, c, tris)

    def billow(self, centre, radius, count, size, cell, lo, hi, crown, crown_r, squash=0.8, droop=0.0):
        """Clusters all round a ball of leaves, growing outward."""
        turn = self.rng.uniform(0, math.tau)
        for k in range(count):
            y = 1 - 1.75 * (k + 0.5) / count              # little on the hidden underside
            r = math.sqrt(max(0.0, 1 - y * y))
            a = turn + k * 2.39996 + self.rng.uniform(-0.3, 0.3)
            d = np.array([math.cos(a) * r, y, math.sin(a) * r])
            at = centre + d * np.array([1, squash, 1]) * radius * self.rng.uniform(0.25, 0.6)
            grow = unit(d + np.array([self.rng.uniform(-0.35, 0.35), 0.25 - droop, self.rng.uniform(-0.35, 0.35)]))
            across = unit(np.cross(grow, [self.rng.uniform(-1, 1), self.rng.uniform(-1, 1), self.rng.uniform(-1, 1)]))
            s = size * self.rng.uniform(0.82, 1.2)
            depth = np.linalg.norm((at + grow * s * 0.6 - crown) / crown_r)
            shade = (0.42 + 0.62 * min(1.0, depth)) * (0.80 + 0.24 * (d[1] * 0.5 + 0.5))
            colour = (lo + (hi - lo) * self.rng.random()) * shade
            self.card(at, grow, across, s, cell, colour, crown)
            self.card(at, grow, np.cross(grow, across), s, cell, colour * 0.93, crown)

    def lobes(self, lobes, clusters, size, cell, species, squash=0.8, droop=0.0):
        lo, hi = (linear(h) for h in GREENS[species])
        pts = np.array([c for c, _ in lobes])
        reach = max(r for _, r in lobes)
        crown = (pts.min(0) + pts.max(0)) / 2
        crown_r = (pts.max(0) - pts.min(0)) / 2 + reach
        crown = crown - np.array([0, crown_r[1] * 0.25, 0])
        share = (1.5, 0.6, 0.24)[self.lod]
        grow = (0.95, 1.3, 1.9)[self.lod]
        for c, r in lobes:
            n = max(3, round(clusters * share * (r / reach) ** 1.5))
            self.billow(np.asarray(c, float), r, n, size * grow, cell, lo, hi, crown, crown_r, squash, droop)

    # ------------------------------------------------------------ glb
    def save(self, path):
        chunks, views, accessors, meshes, nodes, materials = [], [], [], [], [], []

        def accessor(a, kind, comp, target):
            raw = a.tobytes()
            raw += b"\0" * (-len(raw) % 4)
            views.append({"buffer": 0, "byteOffset": sum(map(len, chunks)), "byteLength": len(raw), "target": target})
            chunks.append(raw)
            acc = {"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": kind}
            if kind == "VEC3":
                acc["min"], acc["max"] = a.min(0).tolist(), a.max(0).tolist()
            accessors.append(acc)
            return len(accessors) - 1

        for name, part in (("wood", self.wood), ("leafcard", self.leaf)):
            if not part.p:
                continue
            f = lambda x: np.array(x, np.float32)
            tangent = lambda n: np.array([[*unit(np.cross([0.12, 1.0, 0.07], v)), 1.0] for v in n], np.float32)
            at = {"POSITION": accessor(f(part.p), "VEC3", 5126, 34962), "NORMAL": accessor(f(part.n), "VEC3", 5126, 34962),
                  "TANGENT": accessor(tangent(part.n), "VEC4", 5126, 34962),
                  "TEXCOORD_0": accessor(f(part.uv), "VEC2", 5126, 34962), "COLOR_0": accessor(f(part.c), "VEC4", 5126, 34962)}
            idx = accessor(np.array(part.i, np.uint32), "SCALAR", 5125, 34963)
            materials.append({"name": name, "doubleSided": name != "wood"})
            meshes.append({"name": name, "primitives": [{"attributes": at, "indices": idx, "material": len(materials) - 1}]})
            nodes.append({"name": name, "mesh": len(meshes) - 1})
        blob = b"".join(chunks)
        doc = {"asset": {"version": "2.0", "generator": "build_trees.py"}, "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}],
               "nodes": nodes, "meshes": meshes, "materials": materials, "accessors": accessors, "bufferViews": views,
               "buffers": [{"byteLength": len(blob)}]}
        head = json.dumps(doc, separators=(",", ":")).encode()
        head += b" " * (-len(head) % 4)
        with open(path, "wb") as out:
            out.write(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(blob)))
            out.write(struct.pack("<II", len(head), 0x4E4F534A) + head + struct.pack("<II", len(blob), 0x004E4942) + blob)
        return len(self.wood.i) // 3, len(self.leaf.i) // 3


def crown_tree(t, height, fork, trunk_r, bark, lobes, bend=0.3):
    """A trunk with a flared root to the fork, and a limb to every billow."""
    top = np.array([t.shape.uniform(-0.3, 0.3), fork, t.shape.uniform(-0.3, 0.3)])
    t.limb([(0, -0.3, 0), (0, 0.25, 0), top * 0.5, top], trunk_r * 1.25, trunk_r * 0.72, bark)
    if t.lod == 0:
        for k in range(5):
            a = math.tau * k / 5 + t.rng.uniform(-0.3, 0.3)
            d = np.array([math.cos(a), 0, math.sin(a)])
            t.limb([d * trunk_r * 2.4 - np.array([0, 0.12, 0]), d * trunk_r * 0.7 + np.array([0, 0.75, 0])], trunk_r * 0.25, trunk_r * 0.4, bark, 5)
    for c, r in lobes[: None if t.lod < 2 else 4]:
        c = np.asarray(c, float)
        t.limb(t.bowed(top, c, bend, 4), trunk_r * 0.5, trunk_r * 0.12, bark)
        if t.lod == 0:
            for k in range(3):
                a = t.rng.uniform(0, math.tau)
                e = c + np.array([math.cos(a), t.rng.uniform(-0.1, 0.8), math.sin(a)]) * r * 0.75
                t.limb([c + (top - c) * 0.35, e], trunk_r * 0.2, trunk_r * 0.05, bark, 4)


def oak(t):
    r = t.shape
    h = r.uniform(9.5, 11.0)
    lobes = []
    for k in range(6):
        a = math.tau * k / 6 + r.uniform(-0.35, 0.35)
        d = r.uniform(2.1, 2.9)
        lobes.append(((math.cos(a) * d, h * r.uniform(0.46, 0.60), math.sin(a) * d), r.uniform(1.5, 2.0)))
    for k in range(3):
        a = math.tau * k / 3 + r.uniform(-0.4, 0.4)
        lobes.append(((math.cos(a) * 1.2, h * r.uniform(0.72, 0.80), math.sin(a) * 1.2), r.uniform(1.6, 2.0)))
    crown_tree(t, h, r.uniform(2.3, 3.0), 0.42, linear("5b5044"), lobes, 0.45)
    t.lobes(lobes, 17, 1.9, OAK, "oak")


def birch(t):
    r = t.shape
    h = r.uniform(10.0, 11.5)
    lean = np.array([r.uniform(-0.7, 0.7), 0, r.uniform(-0.7, 0.7)])
    stem = [lean * (k / 5) ** 2 + np.array([0, h * 0.94 * k / 5 - 0.2, 0]) for k in range(6)]
    t.limb(stem, 0.19, 0.035, linear("d9d3c4"))
    t.limb([(0, -0.2, 0), (0, 0.7, 0)], 0.27, 0.185, linear("4a443c"))
    if t.lod == 0:
        for k in range(12):
            f = t.rng.uniform(0.12, 0.7)
            a = t.rng.uniform(0, math.tau)
            p = lean * f * f + np.array([math.cos(a), 0, math.sin(a)]) * 0.15 * (1 - f * 0.8) + np.array([0, h * 0.94 * f, 0])
            t.limb([p, p + np.array([0, t.rng.uniform(0.05, 0.12), 0])], 0.06, 0.05, linear("2b2723"), 4)
    lobes = []
    for k in range(9):
        f = 0.36 + 0.60 * k / 8
        a = k * 2.4 + r.uniform(-0.4, 0.4)
        d = 1.35 * math.sin(math.pi * min(1.0, (f - 0.2) * 1.18)) + 0.1
        c = lean * f * f + np.array([math.cos(a) * d, h * f, math.sin(a) * d])
        lobes.append((c, r.uniform(1.05, 1.35) * (1.15 - 0.4 * f)))
        if t.lod < 2:
            t.limb(t.bowed(lean * (f - 0.08) ** 2 + np.array([0, h * (f - 0.1), 0]), c, 0.15, 3), 0.055, 0.02, linear("8d8578"), 4)
    t.lobes(lobes, 11, 1.55, BIRCH, "birch", 1.1, 0.35)


def poplar(t):
    r = t.shape
    h = r.uniform(13.0, 15.0)
    t.limb([(0, -0.2, 0), (r.uniform(-.1, .1), h * 0.5, 0), (0, h * 0.95, 0)], 0.27, 0.04, linear("7a715f"))
    lobes = []
    for k in range(9):
        f = 0.17 + 0.78 * k / 8
        a = k * 2.4
        d = 0.55 * math.sin(math.pi * min(1, f)) + 0.05
        lobes.append(((math.cos(a) * d, h * f, math.sin(a) * d), 1.12 * math.sin(math.pi * (0.22 + 0.62 * f)) + 0.12))
    t.lobes(lobes, 10, 1.6, BIRCH, "poplar", 1.4, -0.6)


def willow(t):
    r = t.shape
    h = r.uniform(8.5, 9.8)
    lobes = []
    for k in range(6):
        a = math.tau * k / 6 + r.uniform(-0.3, 0.3)
        lobes.append(((math.cos(a) * 2.4, h * r.uniform(0.55, 0.66), math.sin(a) * 2.4), r.uniform(1.5, 1.8)))
    lobes.append(((0.1, h * 0.76, 0.0), 2.0))
    crown_tree(t, h, 2.2, 0.44, linear("5a4f3f"), lobes, 0.5)
    t.lobes(lobes, 15, 1.9, BIRCH, "willow", 0.8, 0.9)
    lo, hi = (linear(x) for x in GREENS["willow"])
    for c, rad in lobes[:6]:                                    # the hanging curtains
        c = np.asarray(c)
        for k in range((7, 4, 2)[t.lod]):
            a = r.uniform(0, math.tau)
            d = np.array([math.cos(a), 0, math.sin(a)])
            s = r.uniform(2.2, 3.2)
            t.card(c + d * rad * 0.8, (d[0] * 0.18, -1, d[2] * 0.18), np.cross(d, [0, 1, 0]), s, BIRCH, (lo + (hi - lo) * r.random()) * 0.85,
                   np.array([0, h * 0.45, 0]), width=0.55)


def pine(t):
    r = t.shape
    h = r.uniform(13.0, 15.0)
    lean = np.array([r.uniform(-0.8, 0.8), 0, r.uniform(-0.8, 0.8)])
    at = lambda f: lean * f * f + np.array([0, h * f, 0])
    t.limb([at(0) - np.array([0, 0.3, 0]), at(0.02), at(0.25), at(0.5), at(0.75), at(0.95)], 0.33, 0.07, linear("7d5238"))
    if t.lod == 0:
        for k in range(9):
            f = t.rng.uniform(0.22, 0.58)
            a = t.rng.uniform(0, math.tau)
            t.limb([at(f), at(f) + np.array([math.cos(a), 0.2, math.sin(a)]) * t.rng.uniform(0.5, 1.1)], 0.045, 0.012, linear("4f4238"), 4)
    lobes = []
    for k in range(9):
        f = 0.56 + 0.40 * k / 8
        a = k * 2.4 + r.uniform(-0.5, 0.5)
        d = (1.0 - f) * 4.4 + 0.25
        c = at(f) + np.array([math.cos(a) * d, r.uniform(0.0, 0.4), math.sin(a) * d])
        lobes.append((c, r.uniform(1.05, 1.4) * (1.35 - 0.5 * f)))
        if t.lod < 2:
            t.limb(t.bowed(at(f - 0.04), c, 0.2, 3), 0.085, 0.03, linear("6b4a35"), 4)
    t.lobes(lobes, 12, 1.5, PINE, "pine", 0.5)


def spruce(t):
    r = t.shape
    h = r.uniform(12.5, 14.5)
    t.limb([(0, -0.3, 0), (0, h * 0.5, 0), (0, h * 0.98, 0)], 0.24, 0.025, linear("54443a"))
    lo, hi = (linear(x) for x in GREENS["spruce"])
    tiers, around = ((24, 8), (15, 6), (9, 5))[t.lod]
    for k in range(tiers):
        f = k / (tiers - 1)
        y = h * (0.07 + 0.88 * f)
        reach = (2.75 * (1 - f) ** 0.85 + 0.35) * r.uniform(0.9, 1.1)
        n = max(4, round(around * (1 - 0.4 * f)))
        for j in range(n):
            a = math.tau * (j + (k % 2) * 0.5) / n + r.uniform(-0.2, 0.2)
            d = np.array([math.cos(a), 0, math.sin(a)])
            L = reach * r.uniform(0.85, 1.15)
            grow = unit(d + np.array([0, -0.34 + 0.75 * f * f, 0]))
            across = np.cross([0, 1, 0], d)
            colour = (lo + (hi - lo) * min(1, max(0, 0.2 + 0.5 * f + r.uniform(-0.25, 0.25)))) * (0.68 + 0.4 * f)
            t.card(np.array([0, y + r.uniform(-0.12, 0.12), 0]), grow, across, L, SPRUCE, colour, np.array([0, y - reach * 0.55, 0]), fold=0.42, width=(1.0, 1.25, 1.5)[t.lod])
    for k in range(2):                                          # the leader
        t.card(np.array([0, h * 0.9, 0]), (0, 1, 0), (math.cos(k * 1.57), 0, math.sin(k * 1.57)), h * 0.12, SPRUCE, hi, np.array([0, h * 0.85, 0]), width=0.5)


def dead(t):
    r = t.shape
    h = r.uniform(6.5, 8.0)
    lean = np.array([r.uniform(-0.7, 0.7), 0, r.uniform(-0.7, 0.7)])
    bark = linear("807869")
    at = lambda f: lean * f * f + np.array([0, h * f, 0])
    t.limb([at(0) - np.array([0, 0.3, 0]), at(0.03), at(0.35), at(0.7), at(1)], 0.33, 0.03, bark)
    for k in range((11, 8, 5)[t.lod]):
        f = 0.3 + 0.62 * k / 10
        a = k * 2.4 + r.uniform(-0.4, 0.4)
        L = r.uniform(1.4, 2.6) * (1.25 - f * 0.8)
        e = at(f) + np.array([math.cos(a), r.uniform(0.3, 0.8), math.sin(a)]) * L
        t.limb(t.bowed(at(f), e, 0.25, 3), 0.10 * (1.2 - f), 0.02, bark, 4)
        if t.lod < 2:
            for j in range(3):
                b = a + r.uniform(-1, 1)
                p = at(f) + (e - at(f)) * r.uniform(0.45, 0.95)
                t.limb([p, p + np.array([math.cos(b), r.uniform(0.2, 1), math.sin(b)]) * L * 0.4], 0.03, 0.008, bark, 3)


def shrub(t, species="shrub"):
    r = t.shape
    lobes = []
    n = r.randint(3, 5)
    for k in range(n):
        a = math.tau * k / n + r.uniform(-0.4, 0.4)
        d = r.uniform(0.3, 0.65)
        lobes.append(((math.cos(a) * d, r.uniform(0.35, 0.7), math.sin(a) * d), r.uniform(0.42, 0.6)))
    for c, _ in lobes:
        t.limb([(0, -0.1, 0), c], 0.035, 0.012, linear("54483c"), 3)
    t.lobes(lobes, 6, 0.85, BIRCH if r.random() < 0.5 else OAK, "shrub")
    if species == "blossom":
        lo, hi = (linear(x) for x in GREENS["blossom"])
        mid = np.array([0, 0.3, 0])
        for c, rad in lobes:
            t.billow(np.asarray(c, float), rad, 3, 0.5, BIRCH, lo, hi, mid, np.array([1.0, 1.0, 1.0]))


MAKERS = {"birch": (birch, 3), "oak": (oak, 3), "pine": (pine, 3), "spruce": (spruce, 3), "poplar": (poplar, 2), "willow": (willow, 2), "dead": (dead, 2)}


def main(out):
    os.makedirs(out, exist_ok=True)
    for species, (make, count) in MAKERS.items():
        for v in range(1, count + 1):
            line = []
            for lod, suffix in enumerate(LODS):
                t = Tree(sum(map(ord, species)) + v * 31, lod)
                make(t)
                line.append("%d+%d" % t.save(os.path.join(out, "tree_%s_%d%s.glb" % (species, v, suffix))))
            print(species, v, "triangles (wood+leaf)", " ".join(line))
    for name, kind, seed in (("shrub_1", "shrub", 5), ("shrub_2", "shrub", 6), ("shrub_3", "shrub", 9), ("shrub_flower_1", "blossom", 12)):
        t = Tree(seed, 0)
        shrub(t, kind)
        print(name, "%d+%d" % t.save(os.path.join(out, "ground_%s.glb" % name)))


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else sys.argv[1])
