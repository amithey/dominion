"""Draws the two tiling detail sheets that shaders/vehicle.gdshader lays over the flat faces of the unit models.

python make_plate_detail.py <assets/art/materials/units>     (needs numpy and pillow)

armour_plates.png   welded plate: seams, weld beads, bolted covers, hinged hatches, grilles, tie-downs, non-slip coat
aircraft_skin.png   sheet metal: panel lines, rivet rows, access doors

Each covers 2.4 m. R, G: the slope of the surface (0.5 = flat). B: how deep a spot lies in a groove, where dirt gathers.
A: raised edges, where paint wears through first.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

N = 1024
S = 2                       # drawn at twice the size
PX = N * S / 2.4            # drawing pixels in a metre


class Sheet:
    """A height field drawn on a torus: whatever leaves one edge comes in at the other."""

    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        self.up = Image.new("L", (N * S, N * S), 0)
        self.down = Image.new("L", (N * S, N * S), 0)

    def _each(self, image, draw):
        for ox in (-N * S, 0, N * S):
            for oy in (-N * S, 0, N * S):
                draw(ImageDraw.Draw(image), ox, oy)

    def box(self, x, y, w, h, value, up=True, radius=0.02, outline=0.0):
        def d(p, ox, oy):
            r = [x * PX + ox, y * PX + oy, (x + w) * PX + ox, (y + h) * PX + oy]
            if outline:
                p.rounded_rectangle(r, radius * PX, outline=value, width=max(1, round(outline * PX)))
            else:
                p.rounded_rectangle(r, radius * PX, fill=value)
        self._each(self.up if up else self.down, d)

    def dot(self, x, y, r, value, up=True):
        self._each(self.up if up else self.down, lambda p, ox, oy: p.ellipse(
            [(x - r) * PX + ox, (y - r) * PX + oy, (x + r) * PX + ox, (y + r) * PX + oy], fill=value))

    def line(self, x0, y0, x1, y1, width, value, up=False):
        self._each(self.up if up else self.down, lambda p, ox, oy: p.line(
            [x0 * PX + ox, y0 * PX + oy, x1 * PX + ox, y1 * PX + oy], fill=value, width=max(1, round(width * PX))))

    def save(self, path, steep, grain=0.0):
        up = self.up.filter(ImageFilter.GaussianBlur(1.6)).resize((N, N), Image.LANCZOS)
        down = self.down.filter(ImageFilter.GaussianBlur(1.0)).resize((N, N), Image.LANCZOS)
        u, d = np.asarray(up, np.float32) / 255, np.asarray(down, np.float32) / 255
        h = u - d
        if grain:
            g = self.rng.random((N, N), np.float32)
            g = (g + np.roll(g, 1, 0) + np.roll(g, 1, 1) + np.roll(g, (1, 1), (0, 1))) / 4
            h = h + (g - 0.5) * grain
        gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * steep
        gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * steep
        wide = np.asarray(Image.fromarray((np.tile(u, (3, 3)) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(5)), np.float32)[N:2 * N, N:2 * N] / 255
        cavity = np.clip(d * 0.95 + np.clip(wide - u, 0, 1) * 1.3, 0, 1)       # the grooves, and the foot of whatever stands up
        edge = np.clip((u - wide) * 2.2, 0, 1)
        out = np.stack([np.clip(gx * 0.5 + 0.5, 0, 1), np.clip(gy * 0.5 + 0.5, 0, 1), cavity, edge], -1)
        Image.fromarray((out * 255 + 0.5).astype(np.uint8), "RGBA").save(path)


def split(rng, x, y, w, h, least, out):
    """Cuts a rectangle into plates, never thinner than `least`."""
    if max(w, h) < least * 2.1 or (max(w, h) < 1.0 and rng.random() < 0.35):
        out.append((x, y, w, h))
        return
    t = rng.uniform(0.36, 0.64)
    if w > h:
        split(rng, x, y, w * t, h, least, out)
        split(rng, x + w * t, y, w * (1 - t), h, least, out)
    else:
        split(rng, x, y, w, h * t, least, out)
        split(rng, x, y + h * t, w, h * (1 - t), least, out)


def armour(path):
    s = Sheet(7)
    rng = s.rng
    plates = []
    split(rng, 0.0, 0.0, 2.4, 2.4, 0.42, plates)
    for n, (x, y, w, h) in enumerate(plates):
        # A seam between plates; every third is a weld, a bead that stands up instead.
        s.box(x, y, w, h, 210, up=False, radius=0.004, outline=0.009)
        if n % 3 == 0:
            for t in np.arange(0, w, 0.016):
                s.dot(x + t, y, 0.011, int(rng.integers(110, 170)))
        kind = n % 6
        if kind in (0, 3):                 # a bolted cover
            m = 0.07
            s.box(x + m, y + m, w - 2 * m, h - 2 * m, 95, radius=0.03)
            for t in np.linspace(0, 1, max(3, round(w / 0.14))):
                for yy in (y + m + 0.028, y + h - m - 0.028):
                    s.dot(x + m + 0.03 + t * (w - 2 * m - 0.06), yy, 0.0125, 235)
            for t in np.linspace(0, 1, max(3, round(h / 0.14)))[1:-1]:
                for xx in (x + m + 0.028, x + w - m - 0.028):
                    s.dot(xx, y + m + 0.03 + t * (h - 2 * m - 0.06), 0.0125, 235)
        elif kind == 1:                    # a hinged stowage lid with its handle
            m = 0.09
            s.box(x + m, y + m, w - 2 * m, h - 2 * m, 130, radius=0.02)
            s.box(x + m, y + m, w - 2 * m, h - 2 * m, 150, up=False, radius=0.02, outline=0.01)
            for t in (0.22, 0.78):
                s.box(x + m + t * (w - 2 * m) - 0.04, y + m - 0.022, 0.08, 0.045, 235, radius=0.008)
            s.box(x + w / 2 - 0.06, y + h - m - 0.06, 0.12, 0.02, 245, radius=0.01)
        elif kind == 4 and w > 0.3 and h > 0.3:       # a louvred grille
            m = 0.09
            s.box(x + m, y + m, w - 2 * m, h - 2 * m, 120, radius=0.012)
            for t in np.arange(y + m + 0.03, y + h - m - 0.03, 0.045):
                s.box(x + m + 0.03, t, w - 2 * m - 0.06, 0.022, 255, up=False, radius=0.004)
        elif kind == 2:                    # tie-down loops
            for cx, cy in ((x + 0.09, y + 0.09), (x + w - 0.09, y + h - 0.09)):
                s.box(cx - 0.035, cy - 0.012, 0.07, 0.024, 230, radius=0.012)
    s.save(path, 2.6, grain=0.10)


def aircraft(path):
    s = Sheet(19)
    rng = s.rng
    plates = []
    split(rng, 0.0, 0.0, 2.4, 2.4, 0.34, plates)
    for n, (x, y, w, h) in enumerate(plates):
        s.box(x, y, w, h, 200, up=False, radius=0.003, outline=0.008)
        for t in np.arange(0.03, w - 0.02, 0.036):
            s.dot(x + t, y + 0.024, 0.0052, 150)
            s.dot(x + t, y + h - 0.024, 0.0052, 150)
        for t in np.arange(0.06, h - 0.05, 0.036):
            s.dot(x + 0.024, y + t, 0.0052, 150)
        if n % 3 == 0:                     # an access door
            dw, dh = w * rng.uniform(0.3, 0.5), h * rng.uniform(0.3, 0.5)
            dx, dy = x + (w - dw) * rng.uniform(0.3, 0.7), y + (h - dh) * rng.uniform(0.3, 0.7)
            s.box(dx, dy, dw, dh, 170, up=False, radius=0.035, outline=0.007)
            for cx, cy in ((dx, dy), (dx + dw, dy), (dx, dy + dh), (dx + dw, dy + dh)):
                s.dot(cx + (0.03 if cx == dx else -0.03), cy + (0.03 if cy == dy else -0.03), 0.008, 190, up=False)
    s.save(path, 1.6)


if __name__ == "__main__":
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    armour(os.path.join(folder, "armour_plates.png"))
    aircraft(os.path.join(folder, "aircraft_skin.png"))
