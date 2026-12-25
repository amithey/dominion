"""Finds where the crew of every fighting vehicle can strap its kit (build_stowage.py) without covering a hatch, a sight or the recognition
panel, or standing in the turret's way: pieces on the turret's rear, along the hull's edges, and a hatch for the commander.

python find_stowage_spots.py <assets/art/vehicles> <recognition_panels.json> <out.json>        (needs numpy; run after find_panel_spots.py)

The game reads the result (scripts/stowage.gd): file -> {"turret": [[piece, x, y, z, quarter turns], ...], "hull": ...}, in the turret's and
the model's own metres.
"""
import json
import multiprocessing
import os
import sys
import zlib

import numpy as np

from find_panel_spots import CELL, Glb, heights, matrix

HALF = 6.0
CREWED = {"tank", "ifv", "apc", "heavyAPC", "reconVehicle", "artillery", "k9", "directFire", "mineClearer", "recoveryVehicle", "bushmaster", "wheeledHowitzer", "aaVehicle"}
# Lorries and launchers: the cab's front, mirrors and lamps, and what fits on its roof and its bed, clear of the launcher. No commander.
LORRY = {"abmLauncher", "brahmos", "coastalASM", "counterBatteryRadar", "df17", "ewVehicle", "heavyRocket", "himars", "hpmVehicle", "irisT", "laserAD",
         "mineLayer", "mlrs", "samLauncher", "saudiThaad", "shahedLauncher", "shortRangeSAM", "supplyTruck", "tos1a"}
CABBED = LORRY | {"bushmaster", "wheeledHowitzer"}
GUN_TRUCKS = {"caesar", "k105a1", "sh_15_d_30", "roem"}         # "artillery" on a lorry
SIZE = {"Packs": (0.95, 0.45), "Tarp": (1.2, 0.35), "Cans": (0.6, 0.4), "Boxes": (0.85, 0.35), "Crate": (0.85, 0.45), "Net": (1.2, 0.5),
        "Links": (0.95, 0.45), "Cable": (0.65, 0.65), "Hatch": (0.7, 0.8), "Beacon": (0.8, 0.2), "Spare": (0.95, 0.95)}
LOW = ["Tarp", "Links", "Cable", "Boxes", "Net"]            # under a gun that swings over the deck
ANY = ["Packs", "Tarp", "Cans", "Boxes", "Crate", "Net", "Links", "Cable"]


def block(h, x, z, w, l, pad=0.05):
    i0, i1 = int((x - w / 2 - pad + HALF) / CELL), int(np.ceil((x + w / 2 + pad + HALF) / CELL))
    k0, k1 = int((z - l / 2 - pad + HALF) / CELL), int(np.ceil((z + l / 2 + pad + HALF) / CELL))
    h[max(i0, 0):i1, max(k0, 0):k1] = -np.inf


def place(h, piece, score, floor, turns=(0, 1)):
    """The best level spot for a piece: `score(x, z, y)` says how good, higher is better. Marks it taken."""
    best = None
    for turn in turns:
        w, l = SIZE[piece] if turn == 0 else SIZE[piece][::-1]
        nx, nz = int(np.ceil(w / CELL - 0.01)), int(np.ceil(l / CELL - 0.01))
        win = np.lib.stride_tricks.sliding_window_view(h, (nx, nz))
        hi, lo = win.max((2, 3)), win.min((2, 3))
        with np.errstate(invalid="ignore"):
            i, k = np.nonzero(np.isfinite(lo) & (hi - lo < 0.045) & (lo > floor))
        if not len(i):
            continue
        x, z = (i + nx / 2) * CELL - HALF, (k + nz / 2) * CELL - HALF
        s = score(x, z, hi[i, k])
        n = int(np.argmax(s))
        if np.isfinite(s[n]) and (best is None or s[n] > best[0]):
            best = (s[n], x[n], hi[i[n], k[n]], z[n], turn, w, l)
    if best is None:
        return None
    _, x, y, z, turn, w, l = best
    block(h, x, z, w, l)
    return [piece, round(float(x), 3), round(float(y), 3), round(float(z), 3), turn]


def cab(body):
    """The pieces of a cab: its front where the nose is flat, a mirror on either side, lamps across the roof."""
    got = []
    c = (np.arange(int(2 * HALF / CELL)) + 0.5) * CELL - HALF
    nose = heights(body[:, :, [0, 2, 1]])                           # how far forward the hull reaches, over (x, y)
    if not np.isfinite(nose).any():
        return got
    front = body[:, :, 2].max()
    for piece, w in (("Front", 1.9), ("FrontNarrow", 1.35)):
        best = None
        for y in np.arange(0.75, 1.75, 0.05):
            win = nose[np.ix_(np.abs(c) < w / 2 - 0.05, (c > y - 0.05) & (c < y + 0.42))]
            if np.isfinite(win).all() and win.max() - win.min() < 0.13 and win.max() > front - 0.8:
                s = -abs(y - 1.1)
                if best is None or s > best[0]:
                    best = (s, y, win.max())
        if best:
            got.append([piece, 0.0, round(float(best[1]), 3), round(float(best[2]) - 0.01, 3), 0])
            break
    side = heights(body[:, :, [1, 0, 2]])                           # how far out, over (y, z)
    best = None
    for z in np.arange(front - 2.1, front - 0.5, 0.05):
        for y in np.arange(0.75, 1.75, 0.05):
            win = side[np.ix_((c > y) & (c < y + 1.2), np.abs(c - z) < 0.45)]
            if np.isfinite(win).all() and win.min() > 0.85 and win.max() - win.min() < 0.05:
                s = y * 0.5 - abs(front - 1.15 - z)
                if best is None or s > best[0]:
                    best = (s, y, z, win.max())
    if best:
        for s, turn in ((1, 0), (-1, 2)):
            got.append(["Door", round(float(s * best[3]), 3), round(float(best[1]), 3), round(float(best[2]), 3), turn])
    k = (c > front - 1.0) & (c < front - 0.45)
    ys = [i for i in range(len(c)) if 1.5 < c[i] < 2.9 and np.isfinite(side[i][k]).any() and side[i][k].max() > 0.8]
    if ys:
        top = c[max(ys)]
        y = top - 0.75
        out = side[(c > y) & (c < y + 0.5)][:, k].max()
        if np.isfinite(out):
            for s, turn in ((1, 0), (-1, 2)):
                got.append(["Mirror", round(float(s * (out - 0.02)), 3), round(float(y), 3), round(float(front - 0.6), 3), turn])
    return got


def work(job):
    path, panels = job
    g = Glb(path)
    root = next(i for i, n in enumerate(g.nodes) if n.get("name") == "LOD0") if any(n.get("name") == "LOD0" for n in g.nodes) else g.j["scenes"][0]["nodes"][0]
    file = os.path.basename(path)[:-4]
    rng = np.random.default_rng(zlib.crc32(file.encode()))
    names = {n.get("name") for n in g.nodes}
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
    body = np.concatenate(g.triangles(root, base, ("Turret",)) or [np.zeros((0, 3, 3))])
    hull = heights(body)
    c = (np.arange(hull.shape[0]) + 0.5) * CELL - HALF
    lorry = file.split("__")[0] in LORRY
    manned = lorry
    if turret:
        t = np.concatenate(g.triangles(turret[0], np.eye(4), ("Gun",)) or [np.zeros((0, 3, 3))])
        if len(t):
            roof = heights(t)
            top, rear = roof[np.isfinite(roof)].max() if np.isfinite(roof).any() else 0, t[:, :, 2].min()
            if "turret" in panels:
                p = panels["turret"]
                block(roof, p[0], p[2], p[3], p[4], 0.0)
            reach = np.hypot(t[:, :, 0], t[:, :, 2]).max() * 0.97
            hull[np.hypot(c[:, None] - turret[1][0, 3], c[None, :] - turret[1][2, 3]) < reach] = -np.inf
            got = []
            if top > 0.35 and not lorry:
                hatch = place(roof, "Hatch", lambda x, z, y: y * 2 - np.abs(np.abs(x) - 0.45) - np.abs(z) * 0.4, top - 0.55, (0,))
                if hatch:
                    got.append(hatch)
                    manned = True
                for piece in rng.permutation(ANY)[:5]:
                    if len(got) >= 3 + manned:
                        break
                    s = place(roof, str(piece), lambda x, z, y: np.where(z < 0.1, -z + np.abs(x) * 0.5, -np.inf), max(top - 0.8, 0.1))
                    if s:
                        got.append(s)
            if got:
                out["turret"] = got
    if np.isfinite(hull).any():
        front, back = body[:, :, 2].max(), body[:, :, 2].min()
        if "hull" in panels:
            p = panels["hull"]
            block(hull, p[0], p[2], p[3], p[4], 0.0)
        limit = back + (front - back) * 0.66
        got = []
        if lorry:
            roof = place(hull, "Beacon", lambda x, z, y: np.where(z > front - 2.2, z - np.abs(x) * 3, -np.inf), 2.0, (0,))
            if roof:
                got.append(roof)
            on_roof = place(hull, str(rng.choice(["Tarp", "Net", "Links", "Cable"])), lambda x, z, y: np.where(z > front - 2.4, y - np.abs(x) * 0.2 - z * 0.1, -np.inf), 2.0)
            if on_roof:
                got.append(on_roof)
            spare = place(hull, "Spare", lambda x, z, y: np.where(z < limit, np.abs(x) - z * 0.1, -np.inf), 0.9)
            if spare:
                got.append(spare)
        if not manned and hull.max() > 1.6:
            hatch = place(hull, "Hatch", lambda x, z, y: np.where((z > 0) & (z < limit), y * 2 - np.abs(np.abs(x) - 0.4), -np.inf), hull.max() - 0.4, (0,))
            if hatch:
                got.append(hatch)
        want = len(got) + (3 if len(got) or not turret else 2) + int(rng.integers(0, 2))
        for piece in rng.permutation(LOW if turret else ANY):
            if len(got) >= want:
                break
            s = place(hull, str(piece), lambda x, z, y: np.where(z < limit, np.abs(x) - z * rng.uniform(0.05, 0.3), -np.inf), max(0.75, hull.max() - 0.7))
            if s:
                got.append(s)
        if (file.split("__")[0] in CABBED or file.split("__")[1] in GUN_TRUCKS) and "Wheel_L0" in names:
            got += cab(body)
        if got:
            out["hull"] = got
    return file, out


if __name__ == "__main__":
    folder, panel_file, target = sys.argv[1:4]
    panels = json.load(open(panel_file))
    files = sorted(f for f in os.listdir(folder) if f.endswith(".glb") and f.split("__")[0] in CREWED | LORRY)
    with multiprocessing.Pool() as pool:
        found = {k: v for k, v in pool.map(work, [(os.path.join(folder, f), panels.get(f[:-4], {})) for f in files], 4) if v}
    with open(target, "w") as f:
        f.write("{\n" + ",\n".join('"%s": %s' % (k, json.dumps(found[k])) for k in sorted(found)) + "\n}\n")
    every = [s for v in found.values() for part in v.values() for s in part]
    print(len(files), "models,", len(found), "loaded,", len(every), "pieces,", sum(s[0] == "Hatch" for s in every), "commanders")
