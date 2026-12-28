"""The aerial tankers: eight airframes shared by every nation that flies one (scripts/craft_models.gd RELATIVES).

python build_tankers.py [name ...]        (needs the bpy module, 5.2)

The airframe comes from the fixed-wing generator (build_p6_aircraft.py); this file holds the measurements and adds what makes a
tanker: the boom under the tail with its two ruddervators, the hose pods under the wings, and the drogue basket at each pod.
Lengths, spans and heights are the makers' published ones; the finer shape is by eye. Front is +z, metres.
"""
import os
import sys

THIS_DIR = os.path.dirname(os.path.abspath(__file__))
if THIS_DIR not in sys.path:
    sys.path.insert(0, THIS_DIR)

import bl_vehicle as bv
import bl_craft as bc
import build_p6_aircraft as p6

AIRLINER = [[-.5, .02, .025, .04], [-.40, .02, .20, .24], [-.26, 0, .5, .5], [.30, 0, .5, .5], [.40, -.02, .44, .44], [.46, -.07, .28, .29], [.5, -.12, .04, .07]]
FREIGHTER = [[-.5, .10, .025, .04], [-.40, .08, .22, .26], [-.24, 0, .5, .5], [.30, 0, .5, .5], [.41, -.03, .42, .42], [.47, -.09, .24, .25], [.5, -.13, .05, .08]]


def gear(nose_z, main_z, x, radius, axles=2):
    return [{"name": "Gear_Nose", "x": 0, "z": nose_z, "radius": radius * .75, "pairs": 2}] + \
           [{"name": n, "x": s * x, "z": main_z, "radius": radius, "axles": axles} for n, s in (("Gear_Left", -1), ("Gear_Right", 1))]


def spec(slug, name, size, body, belly, wing, fin, tail, source, **details):
    length, span, height = size
    width, tall = body
    d = {"wing": wing, "fins": [fin], "stabilator": tail, "transport": True, "gun": False, "stations": [], "profile": AIRLINER,
         "muzzle_count": 0, "muzzle_positions": {}, **details}
    return {"slug": slug, "name": name, "family": "tanker", "length": length, "span": span, "height": height, "body_width": width,
            "body_height": tall, "belly": belly, "engines": len(d.get("turbofans", d.get("propellers", []))), "source": source,
            "seats": 2, "features": [], "representative": "", "stealth": False, "approximate": True, "details": d}


def pair(points):
    return [[side * x, y, z] for side in (-1, 1) for x, y, z in points]


SPECS = [
    spec("tanker__kc_46a_pegasus", "KC-46A Pegasus", (50.5, 48.1, 15.9), (5.03, 5.2), 1.7,
         [[1.8, 3.5, 7.2, -4.6], [8.4, 4.0, 1.4, -5.6], [24.05, 5.3, -8.9, -11.0]], [0, 6.6, 15.9, -13.5, -23.4, -19.6, -22.6],
         [[.6, 5.6, -15.8, -22.0], [9.3, 6.2, -20.4, -22.7]], "https://www.boeing.com/defense/tankers-and-transports/kc-46a-pegasus-tanker",
         turbofans=pair([(7.9, 2.35, 3.6)]), fan_radius=1.35, fan_length=5.2, engine_mount_y=3.8, gear_layout=gear(18.0, -2.6, 4.2, .58),
         boom=True, pods=[17.0]),
    spec("tanker__kc_767a", "KC-767A", (48.5, 47.6, 15.8), (5.03, 5.2), 1.7,
         [[1.8, 3.5, 6.6, -5.0], [8.4, 4.0, .9, -5.9], [23.8, 5.2, -9.2, -11.2]], [0, 6.6, 15.8, -12.6, -22.5, -18.7, -21.7],
         [[.6, 5.6, -14.9, -21.1], [9.3, 6.2, -19.5, -21.8]], "https://www.boeing.com/defense/tankers-and-transports",
         turbofans=pair([(7.9, 2.35, 3.0)]), fan_radius=1.30, fan_length=5.0, engine_mount_y=3.8, gear_layout=gear(17.0, -2.9, 4.2, .58),
         boom=True, pods=[16.6]),
    spec("tanker__a330_mrtt", "A330 MRTT", (58.8, 60.3, 17.4), (5.64, 5.64), 1.9,
         [[2.0, 3.8, 8.4, -5.8], [9.6, 4.4, 2.2, -6.4], [29.6, 6.2, -10.4, -12.7], [30.15, 7.5, -11.8, -13.2]],
         [0, 7.3, 17.4, -16.0, -26.8, -22.8, -25.8], [[.6, 6.1, -18.4, -25.2], [9.7, 6.8, -23.0, -25.6]],
         "https://www.airbus.com/en/products-services/defence/military-aircraft/a330-mrtt",
         turbofans=pair([(9.4, 2.65, 4.2)]), fan_radius=1.45, fan_length=5.8, engine_mount_y=4.1, gear_layout=gear(21.8, -3.0, 4.9, .64),
         boom=True, pods=[20.5]),
    spec("tanker__kc_135r", "KC-135R", (41.5, 39.9, 12.7), (3.66, 4.2), 1.7,
         [[1.5, 3.2, 7.0, -4.2], [19.95, 4.9, -8.3, -10.6]], [0, 5.5, 12.7, -10.9, -19.0, -16.2, -18.6],
         [[.5, 5.1, -12.4, -18.4], [6.9, 5.7, -16.6, -18.7]], "https://www.af.mil/About-Us/Fact-Sheets/Display/Article/1529736/kc-135-stratotanker/",
         turbofans=pair([(8.2, 2.1, 3.6), (13.7, 2.6, -1.4)]), fan_radius=1.02, fan_length=4.0, engine_mount_y=3.6,
         gear_layout=gear(14.4, -2.2, 3.4, .56), boom=True, pods=[]),
    spec("tanker__boeing_707", "Boeing 707", (46.6, 44.4, 12.9), (3.76, 4.3), 1.7,
         [[1.5, 3.2, 8.2, -4.4], [22.2, 5.1, -8.8, -11.2]], [0, 5.6, 12.9, -13.0, -21.6, -18.6, -21.0],
         [[.5, 5.2, -14.6, -20.8], [6.9, 5.8, -18.8, -21.1]], "https://en.wikipedia.org/wiki/Boeing_707",
         turbofans=pair([(8.7, 2.0, 4.2), (14.8, 2.5, -1.2)]), fan_radius=.82, fan_length=4.0, engine_mount_y=3.6,
         gear_layout=gear(17.2, -2.4, 3.4, .56), boom=True, pods=[19.4]),
    spec("tanker__il_78m", "Il-78M", (46.6, 50.5, 14.76), (4.8, 4.9), 2.2,
         [[1.7, 6.45, 4.3, -6.0], [25.25, 6.0, -6.6, -10.1]], [0, 7.0, 14.76, -12.0, -22.0, -18.4, -21.0],
         [[.04, 14.0, -17.6, -21.3], [8.8, 14.0, -19.7, -21.1]], "https://www.uacrussia.ru/en/aircraft/lineup/transport/",
         turbofans=pair([(7.2, 4.7, 1.0), (13.6, 4.5, -2.0)]), fan_radius=.88, fan_length=4.0, engine_mount_y=6.5, profile=FREIGHTER,
         gear_layout=[{"name": "Gear_Nose", "x": 0, "z": 14.0, "radius": .46, "pairs": 4}] +
         [{"name": n, "x": x, "z": z, "radius": .62, "axles": 2} for n, x, z in
          (("Gear_Left", -2.5, -3.9), ("Gear_Right", 2.5, -3.9), ("Gear_Left_Aft", -2.5, -6.2), ("Gear_Right_Aft", 2.5, -6.2))],
         boom=False, pods=[18.4], tail_pod=True),
    spec("tanker__yy_20a", "YY-20A", (47.0, 50.0, 15.0), (5.5, 5.5), 1.7,
         [[1.9, 6.6, 4.8, -5.6], [25.0, 6.0, -7.0, -10.2]], [0, 7.0, 14.9, -12.2, -22.2, -18.5, -21.4],
         [[.04, 14.2, -17.8, -21.6], [9.0, 14.2, -20.0, -21.5]], "https://en.wikipedia.org/wiki/Xi%27an_Y-20",
         turbofans=pair([(7.4, 4.6, 1.4), (13.8, 4.4, -1.8)]), fan_radius=1.15, fan_length=4.2, engine_mount_y=6.6, profile=FREIGHTER,
         gear_layout=gear(14.6, -4.4, 2.9, .62, 3), boom=False, pods=[18.4], tail_pod=True),
    spec("tanker__kc_390", "KC-390", (35.2, 35.05, 11.84), (3.9, 4.0), 1.35,
         [[1.4, 5.3, 4.2, -2.8], [17.5, 4.8, -2.6, -5.0]], [0, 5.4, 11.7, -8.0, -16.2, -13.2, -15.6],
         [[.04, 11.2, -12.4, -16.0], [6.2, 11.2, -14.6, -16.0]], "https://en.wikipedia.org/wiki/Embraer_C-390_Millennium",
         turbofans=pair([(5.2, 3.6, 2.9)]), fan_radius=.98, fan_length=3.9, engine_mount_y=5.2, profile=FREIGHTER,
         gear_layout=gear(11.4, -2.0, 2.2, .52), boom=False, pods=[12.6]),
    spec("tanker__kc_130b", "KC-130B", (29.8, 40.4, 11.7), (4.0, 4.2), .8,
         [[1.5, 4.9, 3.0, -2.2], [20.2, 5.4, 1.2, -1.4]], [0, 4.8, 11.7, -7.2, -13.4, -10.4, -13.0],
         [[.5, 4.6, -8.6, -13.2], [8.0, 4.6, -10.6, -12.8]], "https://en.wikipedia.org/wiki/Lockheed_Martin_KC-130",
         propellers=pair([(5.0, 4.75, 5.1), (10.2, 4.95, 4.6)]), prop_radius=2.05, prop_blades=4, prop_nacelle=5.6, profile=FREIGHTER,
         gear_layout=gear(9.0, -.8, 2.05, .5), boom=False, pods=[14.8]),
]


def outfit(rig, s, lod):
    """The refuelling gear, fixed to the airframe."""
    d = s["details"]
    kit = bc.CraftPart("Tanker_Kit", seed=90)
    seg = 8 if lod else 14
    tail = -s["length"] * .5
    if d["boom"]:
        root = (0.0, s["belly"] + .55, tail * .62)
        tip = (0.0, s["belly"] + 1.25, tail * .985)
        kit.pipe("metal", root, tip, .24, seg=seg)
        kit.pipe("metal_dark", tip, (0.0, tip[1] + .12, tail * 1.06), .13, seg=seg)
        for side in (-1, 1):                                                      # the ruddervators that fly it to the receiver
            kit.box("paint", (min(side * .1, side * 1.5), tip[1] + .16, tail * .955), (max(side * .1, side * 1.5), tip[1] + .24, tail * .915))
        kit.box("glass", (-.55, s["belly"] + .42, tail * .56), (.55, s["belly"] + .72, tail * .50))   # the operator's window or cameras
    hoses = [(side * x, None) for side in (-1, 1) for x in d["pods"]]
    for x, _ in hoses:
        st = p6._interp_station(d["wing"], abs(x))
        y, z = st[1] - .95, (st[2] + st[3]) * .5 + .4
        with kit.frame((x, 0, 0)):
            kit.loft_shell("paint", [(z - 2.2, y, .10, .10), (z - 1.4, y, .36, .36), (z + 1.0, y, .38, .38), (z + 2.1, y, .08, .08)], seg=seg, subdiv=1)
        kit.box("paint", (x - .07, y + .25, z - .9), (x + .07, st[1], z + .7))
        kit.cyl("white", (x, y, z - 2.35), .30, .42, seg=seg, r2=.12, axis="z")                    # the basket, reeled in
    if d.get("tail_pod"):                                                          # the third hose, on the left of the rear body
        x, y, z = -s["body_width"] * .5 - .45, s["belly"] + s["body_height"] * .62, tail * .42
        with kit.frame((x, 0, 0)):
            kit.loft_shell("paint", [(z - 2.2, y, .10, .10), (z - 1.4, y, .36, .36), (z + 1.0, y, .38, .38), (z + 2.1, y, .08, .08)], seg=seg, subdiv=1)
        kit.box("paint", (x, y - .07, z - .8), (x + .6, y + .07, z + .6))
        kit.cyl("white", (x, y, z - 2.35), .30, .42, seg=seg, r2=.12, axis="z")
    rig.add("Tanker_Kit", "Fuselage", (0, 0, 0), kit)
    return rig


def main():
    bv.init_scene()
    only = [a for a in sys.argv[1:] if not a.startswith("-")]
    for s in SPECS:
        if only and not any(o in s["slug"] for o in only):
            continue
        lods = [outfit(p6._build_fixed_wing_lod(s, lod=k), s, k) for k in (0, 1)]
        bc.export_craft(os.path.join(p6.OUT_DIR, s["slug"] + ".glb"), lods[0], lods[1], wreck_roll=12.0)
        print("TANKER", s["slug"])


if __name__ == "__main__":
    main()
