"""Ground robots: the armed tracked robots, the cargo carriers and the armed robot dog.

python build_robots.py            (pip bpy)

Writes assets/art/vehicles/<combatUGV|logisticsUGV|robotDog>__<slug>.glb with the parts the game moves: Track_*, Wheel_*, Turret, Gun, Muzzle,
and for the dog Leg_* and Shin_* (scripts/robot_legs.gd). Game coordinates: +Y up, +Z forward, metres.
"""
import math
import os

import bpy  # noqa: F401  (loads bmesh)

import bl_vehicle as bv

OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../godot/assets/art/vehicles"))
LENS = (0.24, 0.42, 0.52)
LAMP = (1.8, 1.8, 1.6)


def bogie(rig, lod, sx, side, x, ts, width, wheels):
    """One track with its road wheels, and the armoured pod between its runs."""
    top, half = 1.22 * ts, 3.23 * ts
    track = bv.Part(f"Track_{side}")
    track.build_track(sx * x, lod=lod, width=width)
    rig.add(f"Track_{side}", rig.root_name, (sx * x, 0, 0), track, mesh_scale=(1.0, ts, ts))
    r = 0.50 * ts
    for name, y, z, rr in [(f"Sprocket_{side}", 0.65 * ts, half, r), (f"Idler_{side}", 0.65 * ts, -half, r)] + [
            (f"Wheel_{side}{i}", 0.08 * ts + r * 0.92, -half * 0.74 + i * half * 1.48 / (wheels - 1), r * 0.92) for i in range(wheels)]:
        p = bv.Part(name)
        for off in (-1, 1):
            p.cyl("rubber", (sx * x + off * width * 0.25 - width * 0.16, y, z), rr, width * 0.32, seg=9 if lod else 16, axis="x")
        if not lod:
            p.cyl("paint", (sx * x + sx * width * 0.36, y, z), rr * 0.72, sx * 0.03, seg=14, axis="x")
            p.cyl("metal_dark", (sx * x + sx * width * 0.38, y, z), rr * 0.25, sx * 0.05, seg=8, axis="x")
            for b in range(6):
                a = b / 6 * math.tau
                p.cyl("metal", (sx * x + sx * width * 0.38, y + math.cos(a) * rr * 0.5, z + math.sin(a) * rr * 0.5), rr * 0.07, sx * 0.03, seg=6, axis="x")
        rig.add(name, rig.root_name, (sx * x, y, z), p)
    return top, half


def pod(h, lod, sx, x, top, half, width):
    """The power pack over a track: batteries one side, engine the other."""
    b = 0.0 if lod else 0.018
    h.profile_x("paint", [(-half * 0.98, top + 0.03), (half * 0.90, top + 0.03), (half * 1.06, top + 0.10), (half * 0.96, top + 0.30), (-half * 0.92, top + 0.30), (-half * 1.04, top + 0.18)],
                sx * (x - width * 0.58), sx * (x + width * 0.62), bevel=b, ao_y=(top, top + 0.3))
    h.box("paint", (sx * (x - width * 0.40), top * 0.38, -half * 0.72), (sx * (x - width * 0.62), top + 0.05, half * 0.72), bevel=b, tint=(0.8,) * 3)
    if lod:
        return
    side = sx * (x + width * 0.62)
    for k in range(3):                                   # access lids with their latches
        z = -half * 0.66 + k * half * 0.62
        h.box("paint", (side, top + 0.08, z - half * 0.24), (side + sx * 0.014, top + 0.25, z + half * 0.24), bevel=0.006, tint=(0.94,) * 3)
        for dz in (-0.12, 0.12):
            h.box("metal_dark", (side + sx * 0.012, top + 0.21, z + dz - 0.02), (side + sx * 0.026, top + 0.26, z + dz + 0.02), bevel=0.004)
    for k in range(7):                                   # cooling louvres
        z = -half * 0.80 + k * 0.05
        h.box("dark", (sx * (x - width * 0.35), top + 0.300, z), (sx * (x + width * 0.38), top + 0.308, z + 0.026))
    h.box("glass", (sx * (x - 0.09), top + 0.15, half * 1.00), (sx * (x + 0.09), top + 0.23, half * 1.045), bevel=0.01, tint=LAMP)
    h.box("metal_dark", (sx * (x - 0.12), top + 0.12, half * 0.985), (sx * (x + 0.12), top + 0.26, half * 1.015), bevel=0.01)
    h.box("glass", (sx * (x - 0.05), top + 0.19, -half * 1.02), (sx * (x + 0.05), top + 0.23, -half * 0.99), tint=(1.5, 0.15, 0.1))
    h.tube_axis("metal", (sx * x - 0.02, top + 0.06, half * 1.05), (sx * x + 0.02, top + 0.06, half * 1.05), 0.055, 0.03, seg=10)


def antenna(h, lod, x, y, z, length=1.1):
    h.cyl("metal_dark", (x, y, z), 0.028, 0.09, seg=8)
    h.cyl("dark", (x, y + 0.09, z), 0.008, length, seg=4 if lod else 6)


def camera(h, x, y, z, yaw=0.0):
    with h.frame((x, y, z), yaw=yaw):
        h.box("metal_dark", (-0.07, -0.05, -0.07), (0.07, 0.05, 0.06), bevel=0.012)
        h.cyl("glass", (0, 0, 0.055), 0.032, 0.016, seg=12, axis="z", tint=LENS)


def machine_gun(gun, lod, x, y, z, length, r=0.022):
    """A heavy machine gun or cannon: receiver, perforated jacket, barrel and brake."""
    gun.box("metal_dark", (x - 0.055, y - 0.07, z - 0.45), (x + 0.055, y + 0.07, z + 0.18), bevel=0 if lod else 0.012)
    gun.pipe("metal_dark", (x, y, z + 0.16), (x, y, z + 0.16 + length * 0.42), r * 1.75, seg=8 if lod else 12)
    gun.pipe("metal", (x, y, z + 0.16), (x, y, z + length), r, seg=6 if lod else 10)
    gun.pipe("metal_dark", (x, y, z + length - 0.10), (x, y, z + length + 0.06), r * 1.9, seg=6 if lod else 10)
    if not lod:
        for k in range(5):
            gun.pipe("dark", (x - r * 2, y, z + 0.24 + k * length * 0.07), (x + r * 2, y, z + 0.24 + k * length * 0.07), r * 0.6, seg=6)


def weapon_station(rig, lod, at, kind):
    """The remote station: a slewing ring, a yoke, day and night sights and the weapon in its cradle."""
    x, y, z = at
    b = 0.0 if lod else 0.012
    t = bv.Part("Turret")
    t.cyl("metal_dark", (x, y, z), 0.27, 0.07, seg=12 if lod else 24, bevel=b)
    t.cyl("paint", (x, y + 0.07, z), 0.21, 0.12, seg=12 if lod else 20, bevel=b)
    for s in (-1, 1):
        t.profile_x("paint", [(z - 0.20, y + 0.16), (z + 0.17, y + 0.16), (z + 0.09, y + 0.52), (z - 0.10, y + 0.52)], x + s * 0.17, x + s * 0.215, bevel=b)
    # Sights on the right, ammunition on the left.
    t.box("paint", (x + 0.23, y + 0.26, z - 0.10), (x + 0.45, y + 0.56, z + 0.20), bevel=b * 1.5)
    t.box("paint", (x - 0.50, y + 0.16, z - 0.24), (x - 0.23, y + 0.46, z + 0.16), bevel=b, tint=(0.88,) * 3)
    if not lod:
        for dy, r in ((0.48, 0.045), (0.36, 0.034)):
            t.cyl("metal_dark", (x + 0.31, y + dy, z + 0.195), r * 1.25, 0.02, seg=14, axis="z")
            t.cyl("glass", (x + 0.31, y + dy, z + 0.21), r, 0.012, seg=14, axis="z", tint=LENS)
        t.cyl("glass", (x + 0.40, y + 0.42, z + 0.195), 0.022, 0.018, seg=10, axis="z", tint=(0.9, 0.3, 0.25))
        t.box("metal_dark", (x + 0.22, y + 0.565, z - 0.06), (x + 0.46, y + 0.58, z + 0.24), bevel=0.005)            # sun shade
        t.box("metal_dark", (x - 0.49, y + 0.455, z - 0.20), (x - 0.25, y + 0.475, z + 0.12), bevel=0.005)
        for k in range(6):                                                                                            # the belt chute
            a = k / 5 * 1.5
            with t.frame((x - 0.26 + 0.18 * math.sin(a), y + 0.44 + 0.07 * math.sin(a * 2), z + 0.05)):
                t.box("metal", (-0.022, -0.03, -0.06), (0.022, 0.03, 0.06), bevel=0.005)
        for s in (-1, 1):                                                                                             # smoke launchers
            for k in range(3):
                with t.frame((x + s * 0.28, y + 0.12, z - 0.18 + k * 0.10), yaw=s * 0.7, pitch=-0.6):
                    t.pipe("metal_dark", (0, 0, 0), (0, 0, 0.17), 0.030, seg=10)
    rig.add("Turret", rig.root_name, (x, y, z), t)
    pivot = (x, y + 0.40, z)
    g = bv.Part("Gun")
    g.cyl("metal_dark", (x - 0.17, y + 0.40, z), 0.05, 0.34, seg=10, axis="x")
    if kind == "heavy":
        g.box("paint", (x - 0.13, y + 0.30, z - 0.42), (x + 0.13, y + 0.50, z + 0.42), bevel=b * 1.5)
        machine_gun(g, lod, x, y + 0.40, z + 0.30, 1.75, 0.032)
        for s in (-1, 1):                                                                                             # anti-tank missiles
            for k in range(2):
                yy = y + 0.36 + k * 0.17
                xx = x + s * 0.62
                g.pipe("paint", (xx, yy, z - 0.62), (xx, yy, z + 0.66), 0.075, seg=8 if lod else 16, tint=(0.9,) * 3)
                if not lod:
                    for zz in (z - 0.62, z + 0.62):
                        g.pipe("metal_dark", (xx, yy, zz), (xx, yy, zz + 0.05), 0.084, seg=16)
                    g.pipe("dark", (xx, yy, z + 0.66), (xx, yy, z + 0.675), 0.058, seg=14)
            g.box("metal_dark", (x + s * 0.13, y + 0.40, z - 0.05), (x + s * 0.56, y + 0.46, z + 0.06), bevel=b)
        tip = z + 2.11
    else:
        g.box("paint", (x - 0.10, y + 0.31, z - 0.30), (x + 0.10, y + 0.36, z + 0.40), bevel=b)
        machine_gun(g, lod, x, y + 0.42, z + 0.16, 1.15, 0.021)
        tip = z + 1.37
    rig.add("Gun", "Turret", pivot, g)
    rig.add("Muzzle", "Gun", (x, y + 0.42, tip), None)


def combat(spec, lod):
    rig = bv.VehicleRig(lod=lod)
    ts, x, width, wheels = spec["ts"], spec["x"], spec["width"], spec["wheels"]
    b = 0.0 if lod else 0.02
    h = bv.Part("Hull")
    for side, sx in (("L", -1), ("R", 1)):
        top, half = bogie(rig, lod, sx, side, x, ts, width, wheels)
        if spec["kind"] != "heavy":
            pod(h, lod, sx, x, top, half, width)
    inner = x - width * 0.55
    if spec["kind"] == "heavy":
        # One armoured hull over both tracks, wedge nose, add-on plates and side skirts.
        h.profile_x("paint", [(-half * 1.02, 0.42), (half * 0.86, 0.36), (half * 1.16, 0.62), (half * 0.80, top + 0.36), (-half * 1.0, top + 0.40), (-half * 1.10, 0.80)], -inner, inner, bevel=b, ao_y=(0.3, 1.0))
        for s in (-1, 1):
            h.profile_x("paint", [(-half * 1.05, top + 0.05), (half * 1.02, top + 0.05), (half * 0.86, top + 0.30), (-half * 1.0, top + 0.36)], s * inner, s * (x + width * 0.62), bevel=b)
            for k in range(5):
                z0 = -half * 0.98 + k * half * 0.39
                h.box("paint", (s * (x + width * 0.60), top * 0.52, z0 + 0.015), (s * (x + width * 0.68), top + 0.10, z0 + half * 0.39 - 0.015), bevel=b * 0.6, tint=(0.94 + 0.03 * (k % 2),) * 3)
        deck = top + 0.36
        if not lod:
            for s in (-1, 1):
                h.box("metal_dark", (s * 0.62 - 0.13, top + 0.09, half * 0.93), (s * 0.62 + 0.13, top + 0.25, half * 1.03), bevel=0.012)
                h.cyl("glass", (s * 0.62, top + 0.17, half * 1.025), 0.06, 0.02, seg=14, axis="z", tint=LAMP)
                camera(h, s * 0.30, deck + 0.06, half * 0.70)
                h.tube_axis("metal", (s * 0.5 - 0.03, 0.55, half * 1.10), (s * 0.5 + 0.03, 0.55, half * 1.10), 0.07, 0.035, seg=10)
            for k in range(9):
                h.box("dark", (-0.5, deck + 0.022, -half * 0.92 + k * 0.06), (0.5, deck + 0.032, -half * 0.92 + k * 0.06 + 0.032))
            h.box("metal_dark", (-0.55, top + 0.12, -half * 1.13), (0.55, top + 0.32, -half * 1.05), bevel=0.012)
    else:
        # The payload deck between the pods.
        h.box("paint", (-inner, top * 0.62, -half * 0.86), (inner, top + 0.16, half * 0.86), bevel=b, ao_y=(top * 0.6, top + 0.2))
        h.box("metal_dark", (-inner, top + 0.16, -half * 0.80), (inner, top + 0.20, half * 0.80), bevel=b * 0.5)
        deck = top + 0.20
        if not lod:
            camera(h, 0.0, top + 0.07, half * 0.90)
            camera(h, 0.0, top + 0.07, -half * 0.90, math.pi)
            for s in (-1, 1):
                h.box("glass", (s * 0.22 - 0.05, top + 0.02, half * 0.85), (s * 0.22 + 0.05, top + 0.08, half * 0.875), bevel=0.006, tint=LAMP)
                h.box("markings", (s * (x + width * 0.62) + s * 0.014, top + 0.11, -half * 0.16), (s * (x + width * 0.62) + s * 0.022, top + 0.23, half * 0.10))
        if spec["kind"] == "ram":                   # a light plough and a cage over the station's flanks
            h.profile_x("metal_dark", [(half * 1.18, 0.10), (half * 1.24, 0.12), (half * 1.32, 0.46), (half * 1.27, 0.48)], -x - width * 0.5, x + width * 0.5, bevel=b * 0.4)
            for s in (-1, 1):
                h.pipe("metal_dark", (s * inner * 0.8, top * 0.7, half * 0.8), (s * inner * 0.8, 0.30, half * 1.22), 0.03, seg=8)
    antenna(h, lod, -x, top + 0.30, -half * 0.70, 1.2)
    antenna(h, lod, x, top + 0.30, -half * 0.76, 0.6)
    rig.add("Hull", rig.root_name, (0, 0, 0), h)
    weapon_station(rig, lod, (0, deck, spec.get("station", -0.05)), spec["kind"])
    return rig


def cargo(spec, lod):
    rig = bv.VehicleRig(lod=lod)
    h = bv.Part("Hull")
    b = 0.0 if lod else 0.016
    if spec["kind"] == "wheels":
        # The infantry squad's mule: eight balloon tyres under a flat rack.
        for side, sx in (("L", -1), ("R", 1)):
            for i in range(4):
                wp = (sx * 0.62, 0.31, -0.93 + i * 0.62)
                rig.add(f"Wheel_{side}{i}", rig.root_name, wp, bv.build_offroad_tyre(f"Wheel_{side}{i}", wp, lod, sx, r=0.31, w=0.27, lugs=14))
        h.box("paint", (-0.44, 0.34, -1.22), (0.44, 0.70, 1.22), bevel=b, ao_y=(0.3, 0.75))
        h.box("metal_dark", (-0.78, 0.70, -1.28), (0.78, 0.75, 1.28), bevel=b * 0.5)
        deck, wide, half = 0.75, 0.76, 1.26
        nose = 1.22
        if not lod:
            for s in (-1, 1):
                h.box("glass", (s * 0.30 - 0.06, 0.55, nose), (s * 0.30 + 0.06, 0.62, nose + 0.012), tint=LAMP)
                h.box("markings", (s * 0.785, 0.70, -0.25), (s * 0.795, 0.75, 0.25))
            h.pipe("metal_dark", (-0.44, 0.42, nose + 0.06), (0.44, 0.42, nose + 0.06), 0.025, seg=8)
            camera(h, 0.0, 0.60, nose + 0.04)
    else:
        ts, x, width = spec["ts"], spec["x"], spec["width"]
        for side, sx in (("L", -1), ("R", 1)):
            top, half0 = bogie(rig, lod, sx, side, x, ts, width, spec["wheels"])
            pod(h, lod, sx, x, top, half0, width)
        inner = x - width * 0.55
        h.box("paint", (-inner, top * 0.62, -half0 * 0.9), (inner, top + 0.14, half0 * 0.9), bevel=b)
        h.box("metal_dark", (-x - width * 0.5, top + 0.30, -half0 * 0.98), (x + width * 0.5, top + 0.35, half0 * 0.92), bevel=b * 0.5)
        deck, wide, half = top + 0.35, x + width * 0.48, half0 * 0.92
        if not lod:
            camera(h, 0.0, top + 0.10, half0 * 0.95)
            for s in (-1, 1):
                h.box("markings", (s * (x + width * 0.62) + s * 0.014, top + 0.11, -half0 * 0.16), (s * (x + width * 0.62) + s * 0.022, top + 0.23, half0 * 0.10))
    # Rails, and a load that differs from robot to robot.
    for s in (-1, 1):
        for z in (-half, -half * 0.33, half * 0.33, half):
            h.pipe("metal_dark", (s * wide, deck - 0.02, z), (s * wide, deck + 0.30, z), 0.016, seg=5 if lod else 8)
        for y in (deck + 0.16, deck + 0.30):
            h.pipe("metal_dark", (s * wide, y, -half), (s * wide, y, half), 0.016, seg=5 if lod else 8)
    h.pipe("metal_dark", (-wide, deck + 0.30, half), (wide, deck + 0.30, half), 0.016, seg=5 if lod else 8)
    w = wide - 0.06
    load = spec["load"]
    if load == "stretcher":
        h.box("canvas", (0.04, deck + 0.10, -half * 0.95), (w, deck + 0.15, half * 0.95), bevel=b)
        for xx in (0.05, w - 0.01):
            h.pipe("metal", (xx, deck + 0.13, -half), (xx, deck + 0.13, half), 0.018, seg=6 if lod else 8)
        h.box("canvas", (0.10, deck + 0.15, half * 0.62), (w - 0.06, deck + 0.23, half * 0.88), bevel=b * 2, tint=(1.2, 1.2, 1.2))
        boxes = [(-w, -0.06, -half * 0.9, -half * 0.25, 0.34, "paint"), (-w, -0.10, -half * 0.18, half * 0.42, 0.26, "wood"), (-w, -0.2, half * 0.48, half * 0.88, 0.36, "canvas")]
    elif load == "water":
        boxes = [(-w, w, -half * 0.92, -half * 0.35, 0.40, "canvas"), (-w, -0.03, -half * 0.28, half * 0.30, 0.30, "paint"), (0.03, w, -half * 0.28, half * 0.30, 0.42, "wood")]
        for k in range(4):
            xx = -w + 0.12 + k * (2 * w - 0.24) / 3
            h.box("paint", (xx - 0.085, deck, half * 0.42), (xx + 0.085, deck + 0.42, half * 0.80), bevel=b * 1.4, tint=(0.75 + 0.12 * (k % 2),) * 3)
            if not lod:
                h.box("metal_dark", (xx - 0.02, deck + 0.42, half * 0.48), (xx + 0.02, deck + 0.46, half * 0.74), bevel=0.006)
    else:
        boxes = [(-w, -0.03, -half * 0.92, -half * 0.05, 0.32, "wood"), (0.03, w, -half * 0.92, -half * 0.18, 0.32, "wood"), (-w * 0.7, w * 0.5, -half * 0.80, -half * 0.16, 0.60, "paint"),
                 (-w, w, half * 0.06, half * 0.86, 0.36, "canvas")]
    for x0, x1, z0, z1, top_y, role in boxes:
        low = deck if top_y < 0.5 else deck + 0.32
        h.box(role, (x0, low, z0), (x1, deck + top_y, z1), bevel=b * (3 if role == "canvas" else 1), seg=1 if lod or role != "canvas" else 3)
        if not lod:
            for t in (0.25, 0.75):                   # tie-down straps and lid battens
                zz = z0 + (z1 - z0) * t
                h.box("dark" if role == "canvas" else "metal_dark", (x0 - 0.006, low, zz - 0.018), (x1 + 0.006, deck + top_y + 0.008, zz + 0.018), bevel=0.004)
    antenna(h, lod, -wide + 0.05, deck, -half + 0.03, 1.3)
    if not lod:
        h.cyl("metal_dark", (wide - 0.08, deck, half - 0.06), 0.02, 0.45, seg=8)
        camera(h, wide - 0.08, deck + 0.50, half - 0.06)
    rig.add("Hull", rig.root_name, (0, 0, 0), h)
    return rig


def dog(spec, lod):
    rig = bv.VehicleRig(lod=lod)
    b = 0.0 if lod else 0.018
    h = bv.Part("Hull")
    h.profile_x("paint", [(-0.62, 0.70), (0.56, 0.70), (0.70, 0.78), (0.66, 0.96), (0.50, 1.00), (-0.55, 1.00), (-0.68, 0.92), (-0.70, 0.78)], -0.19, 0.19, bevel=b, ao_y=(0.68, 0.95))
    h.box("metal_dark", (-0.15, 0.665, -0.52), (0.15, 0.71, 0.48), bevel=b)
    h.box("metal_dark", (-0.13, 1.00, -0.50), (0.13, 1.03, 0.42), bevel=b * 0.4)
    if not lod:
        h.box("dark", (-0.16, 0.78, 0.655), (0.16, 0.93, 0.695), bevel=0.012)                  # the face: cameras and a lamp
        for s in (-1, 1):
            h.cyl("glass", (s * 0.085, 0.875, 0.690), 0.030, 0.014, seg=14, axis="z", tint=LENS)
            h.box("glass", (s * 0.085 - 0.035, 0.80, 0.690), (s * 0.085 + 0.035, 0.822, 0.700), tint=LAMP)
            h.box("markings", (s * 0.190, 0.80, -0.22), (s * 0.197, 0.92, 0.10))
            for k in range(5):
                h.box("dark", (s * 0.186, 0.80, -0.50 + k * 0.045), (s * 0.194, 0.92, -0.50 + k * 0.045 + 0.022))
            h.pipe("metal_dark", (s * 0.15, 1.02, -0.45), (s * 0.15, 1.02, 0.38), 0.012, seg=6)
        h.cyl("metal_dark", (0, 1.03, -0.42), 0.055, 0.09, seg=14, bevel=0.006)                # the laser scanner
        h.cyl("glass", (0, 1.055, -0.42), 0.057, 0.03, seg=14, tint=(0.2, 0.2, 0.25))
    antenna(h, lod, -0.12, 1.02, -0.52, 0.5)
    rig.add("Hull", rig.root_name, (0, 0, 0), h)
    for name, sx, z in (("FL", -1, 0.46), ("FR", 1, 0.46), ("BL", -1, -0.46), ("BR", 1, -0.46)):
        hip, knee = (sx * 0.27, 0.80, z), (sx * 0.29, 0.44, z - 0.20)
        leg = bv.Part("Leg_" + name)
        leg.cyl("metal_dark", (sx * 0.17, 0.80, z), 0.085, sx * 0.08, seg=8 if lod else 18, axis="x", bevel=b * 0.5)
        leg.cyl("paint", (sx * 0.25, 0.80, z), 0.092, sx * 0.08, seg=8 if lod else 18, axis="x", bevel=b * 0.5)
        leg.pipe("paint", (sx * 0.29, 0.80, z), knee, 0.062, seg=7 if lod else 12, r2=0.044, bevel=b * 0.3)
        leg.cyl("metal_dark", (sx * 0.255, knee[1], knee[2]), 0.050, sx * 0.07, seg=8 if lod else 14, axis="x")
        rig.add("Leg_" + name, rig.root_name, hip, leg)
        shin = bv.Part("Shin_" + name)
        foot = (sx * 0.29, 0.045, z + 0.01)
        shin.pipe("metal_dark", knee, foot, 0.036, seg=6 if lod else 10, r2=0.022)
        shin.cyl("rubber", (sx * 0.262, 0.045, z + 0.01), 0.045, sx * 0.056, seg=8 if lod else 14, axis="x", bevel=b * 0.4)
        rig.add("Shin_" + name, "Leg_" + name, knee, shin)
    t = bv.Part("Turret")
    t.cyl("metal_dark", (0, 1.03, 0.02), 0.10, 0.05, seg=10 if lod else 18, bevel=b * 0.4)
    t.box("paint", (-0.10, 1.08, -0.10), (0.10, 1.17, 0.14), bevel=b * 0.7)
    t.box("paint", (0.06, 1.17, -0.02), (0.14, 1.27, 0.14), bevel=b * 0.6)
    if not lod:
        t.cyl("glass", (0.10, 1.225, 0.135), 0.024, 0.014, seg=12, axis="z", tint=LENS)
    rig.add("Turret", rig.root_name, (0, 1.03, 0.02), t)
    g = bv.Part("Gun")
    g.box("dark", (-0.035, 1.18, -0.30), (0.035, 1.26, 0.30), bevel=b * 0.5)
    g.box("dark", (-0.022, 1.06, 0.06), (0.022, 1.18, 0.14), bevel=b * 0.4)                    # the magazine
    g.pipe("metal_dark", (0, 1.225, 0.28), (0, 1.225, 0.66), 0.013, seg=6 if lod else 10)
    g.pipe("dark", (0, 1.225, 0.62), (0, 1.225, 0.78), 0.022, seg=6 if lod else 12)
    rig.add("Gun", "Turret", (0, 1.20, 0.02), g)
    rig.add("Muzzle", "Gun", (0, 1.225, 0.78), None)
    return rig


THEMIS = {"ts": 0.40, "x": 0.80, "width": 0.42, "wheels": 5}
MODELS = {
    "combatUGV__themis": (combat, {**THEMIS, "kind": "light"}),
    "combatUGV__droid_tw_12_7": (combat, {"ts": 0.34, "x": 0.62, "width": 0.34, "wheels": 4, "kind": "light"}),
    "combatUGV__sharp_claw": (combat, {"ts": 0.36, "x": 0.58, "width": 0.30, "wheels": 5, "kind": "light", "station": 0.12}),
    "combatUGV__jaguar_ugv": (combat, {"ts": 0.42, "x": 0.76, "width": 0.36, "wheels": 5, "kind": "ram", "station": -0.15}),
    "combatUGV__uran_9": (combat, {"ts": 0.62, "x": 0.98, "width": 0.40, "wheels": 6, "kind": "heavy", "station": -0.30}),
    "logisticsUGV__themis_cargo": (cargo, {**THEMIS, "kind": "tracks", "load": "stretcher"}),
    "logisticsUGV__s_met": (cargo, {"kind": "wheels", "load": "packs"}),
    "logisticsUGV__kurier": (cargo, {"ts": 0.33, "x": 0.56, "width": 0.30, "wheels": 4, "kind": "tracks", "load": "packs"}),
    "logisticsUGV__termit_gimli": (cargo, {"ts": 0.36, "x": 0.62, "width": 0.36, "wheels": 4, "kind": "tracks", "load": "water"}),
    "robotDog__armed_robot_dog": (dog, {}),
}

if __name__ == "__main__":
    for name, (make, spec) in MODELS.items():
        bv.init_scene()
        flat = make is dog or make is cargo
        bv.export_vehicle(os.path.join(OUT, name + ".glb"), make(spec, 0), make(spec, 1), turret_offset=(1.3, 0.0, -0.2), ring_radius=0.0 if flat else 0.26)
