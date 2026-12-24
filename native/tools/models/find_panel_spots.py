"""Finds where a cloth recognition panel can lie flat on every ground vehicle: one spot on the turret roof, one on the hull deck.

python find_panel_spots.py <assets/art/vehicles> <out.json>        (needs numpy)

Each model's top surface is sampled on a 10 cm grid; the largest level rectangle wins, clear of hatches and sights and, on the hull, of
the circle the turret sweeps. The game reads the result (scripts/field_finish.gd): file -> {"turret": [x, y, z, width, length], "hull": ...},
in the turret's and the model's own metres.
"""
import json
import multiprocessing
import os
import struct
import sys

import numpy as np

CELL = 0.1
SIZES = [(1.2, 0.8), (1.0, 0.7), (0.8, 0.6), (0.6, 0.5)]
TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}


def matrix(node):
    if "matrix" in node:
        return np.array(node["matrix"], float).reshape(4, 4).T
    m = np.eye(4)
    x, y, z, w = node.get("rotation", (0, 0, 0, 1))
    r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    m[:3, :3] = r * np.array(node.get("scale", (1, 1, 1)), float)
    m[:3, 3] = node.get("translation", (0, 0, 0))
    return m


class Glb:
    def __init__(self, path):
        data = open(path, "rb").read()
        n = struct.unpack("<I", data[12:16])[0]
        self.j = json.loads(data[20:20 + n])
        self.bin = data[28 + n:]
        self.nodes = self.j["nodes"]

    def accessor(self, i):
        a = self.j["accessors"][i]
        v = self.j["bufferViews"][a["bufferView"]]
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        kind = np.dtype(TYPES[a["componentType"]])
        start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        stride = v.get("byteStride") or kind.itemsize * width
        raw = np.frombuffer(self.bin, np.uint8, stride * (a["count"] - 1) + kind.itemsize * width, start)
        rows = np.lib.stride_tricks.as_strided(raw, (a["count"], kind.itemsize * width), (stride, 1))
        return np.ascontiguousarray(rows).view(kind).reshape(a["count"], width)

    def child(self, i, name):
        return next((c for c in self.nodes[i].get("children", []) if self.nodes[c].get("name") == name), None)

    def triangles(self, i, m, skip=()):
        """All triangles under node i (its own transform not applied), as (n, 3, 3)."""
        out = []
        if "mesh" in self.nodes[i]:
            for p in self.j["meshes"][self.nodes[i]["mesh"]]["primitives"]:
                v = self.accessor(p["attributes"]["POSITION"]).astype(float) @ m[:3, :3].T + m[:3, 3]
                idx = self.accessor(p["indices"]).ravel() if "indices" in p else np.arange(len(v))
                out.append(v[idx].reshape(-1, 3, 3))
        for c in self.nodes[i].get("children", []):
            if self.nodes[c].get("name") not in skip:
                out += self.triangles(c, m @ matrix(self.nodes[c]), skip)
        return out


def heights(tris, half=6.0):
    n = int(2 * half / CELL)
    h = np.full((n, n), -np.inf)
    for t in tris:
        lo = np.maximum(((t.min(0)[[0, 2]] + half) / CELL - 0.5).astype(int), 0)
        hi = np.minimum(((t.max(0)[[0, 2]] + half) / CELL + 0.5).astype(int) + 1, n)
        if (hi <= lo).any():
            continue
        gx, gz = np.meshgrid((np.arange(lo[0], hi[0]) + 0.5) * CELL - half, (np.arange(lo[1], hi[1]) + 0.5) * CELL - half, indexing="ij")
        a, b, c = t
        d = (b[2] - c[2]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[2] - c[2])
        if abs(d) < 1e-9:
            continue
        u = ((b[2] - c[2]) * (gx - c[0]) + (c[0] - b[0]) * (gz - c[2])) / d
        v = ((c[2] - a[2]) * (gx - c[0]) + (a[0] - c[0]) * (gz - c[2])) / d
        w = 1 - u - v
        inside = (u >= -0.02) & (v >= -0.02) & (w >= -0.02)
        y = np.where(inside, u * a[1] + v * b[1] + w * c[1], -np.inf)
        part = h[lo[0]:hi[0], lo[1]:hi[1]]
        np.maximum(part, y, out=part)
    return h


def spot(h, prefer_rear, scale, half=6.0):
    top = h.max()
    for width, length in SIZES:
        for a, b in ((width, length), (length, width)):
            nx, nz = int(round(a / CELL * scale)), int(round(b / CELL * scale))
            win = np.lib.stride_tricks.sliding_window_view(h, (nx, nz))
            hi, lo = win.max((2, 3)), win.min((2, 3))
            with np.errstate(invalid="ignore"):
                ok = (hi - lo < 0.05) & (hi > top - (1.4 if prefer_rear else 0.9)) & np.isfinite(lo)
            if not ok.any():
                continue
            i, k = np.nonzero(ok)
            x, z = (i + nx / 2) * CELL - half, (k + nz / 2) * CELL - half
            best = np.argmin(np.abs(x) * 0.6 + (z * 0.5 if prefer_rear else np.abs(z) * 0.4) - hi[i, k] * 1.5)
            return [round(float(q), 3) for q in (x[best], hi[i[best], k[best]] + 0.012, z[best], a * scale, b * scale)]
    return None


def work(path):
    g = Glb(path)
    root = next(i for i, n in enumerate(g.nodes) if n.get("name") == "LOD0") if any(n.get("name") == "LOD0" for n in g.nodes) else g.j["scenes"][0]["nodes"][0]
    out = {}

    def find(i, m):
        if g.nodes[i].get("name") == "Turret":
            return i, m
        for c in g.nodes[i].get("children", []):
            r = find(c, m @ matrix(g.nodes[c]))
            if r:
                return r
        return None
    base = matrix(g.nodes[root])
    turret = find(root, base)
    hull = heights(np.concatenate(g.triangles(root, base, ("Turret",)) or [np.zeros((0, 3, 3))]))
    if turret:
        t = np.concatenate(g.triangles(turret[0], np.eye(4), ("Gun",)) or [np.zeros((0, 3, 3))])
        if len(t):
            roof = spot(heights(t), False, 1.0)
            if roof:
                out["turret"] = roof
            reach = np.hypot(t[:, :, 0], t[:, :, 2]).max() * 0.92
            n = hull.shape[0]
            c = (np.arange(n) + 0.5) * CELL - 6.0
            px, pz = turret[1][0, 3], turret[1][2, 3]
            hull[np.hypot(c[:, None] - px, c[None, :] - pz) < reach] = -np.inf
    if np.isfinite(hull).any():
        deck = spot(hull, True, 1.0)
        if deck:
            out["hull"] = deck
    return os.path.basename(path)[:-4], out


if __name__ == "__main__":
    folder, target = sys.argv[1:3]
    files = sorted(os.path.join(folder, f) for f in os.listdir(folder) if f.endswith(".glb"))
    with multiprocessing.Pool() as pool:
        found = {k: v for k, v in pool.map(work, files, 4) if v}
    with open(target, "w") as f:
        f.write("{\n" + ",\n".join('"%s": %s' % (k, json.dumps(found[k])) for k in sorted(found)) + "\n}\n")
    print(len(files), "models,", sum("turret" in v for v in found.values()), "turret spots,", sum("hull" in v for v in found.values()), "hull spots")
