"""Tier P8 — Military Logistics Supply Trucks (10) + Future Air & Naval Programmes (13) = 23 models.

Generates game-ready Blender 5.2 LTS `.glb` assets with `LOD0`, `LOD1`, `Wreck`, articulated
wheels/turrets/radars, and naval `Waterline` + `Hull_Bow` markers for:
- `supplyTruck` (10 national 6x6/8x8 military supply trucks in `assets/art/vehicles/`)
- `raider` (`B-21 Raider` stealth flying-wing bomber in `assets/art/aircraft/`)
- `sixthGen` (`F-47`, `J-36`, `FCAS`, `SCAF/FCAS`, `GCAP`, generic in `assets/art/aircraft/`)
- `wingman` (`FQ-42 Vengeance`, `FH-97A`, `MQ-28 Ghost Bat`, generic in `assets/art/aircraft/`)
- `orca` (`Orca XLUUV`, `AJX002` autonomous submarines in `assets/art/ships/`)
- `railgunShip` (`Railgun ship (trials)`, `JS Asuka railgun` cruisers in `assets/art/ships/`)
"""
import math
import os
import sys

THIS_DIR = os.path.dirname(os.path.abspath(__file__))
if THIS_DIR not in sys.path:
    sys.path.insert(0, THIS_DIR)

import bl_vehicle as bv
import bl_craft as bc
from build_p2_ifv_west import add_nato_diamond

REPO_ROOT = os.path.abspath(os.path.join(THIS_DIR, "..", "..", "..", ".."))
VEH_DIR = os.path.join(REPO_ROOT, "native", "godot", "assets", "art", "vehicles")
AIR_DIR = os.path.join(REPO_ROOT, "native", "godot", "assets", "art", "aircraft")
SHIP_DIR = os.path.join(REPO_ROOT, "native", "godot", "assets", "art", "ships")

SUPPLY_TRUCK_SPECS = {
    "supplyTruck__hemtt_a4_logistics_truck": {"axles": 4, "hub": "western", "bed": "pallet_crane"},
    "supplyTruck__rmmv_hx2": {"axles": 4, "hub": "western", "bed": "container"},
    "supplyTruck__oshkosh_mtvr": {"axles": 3, "hub": "western", "bed": "canvas"},
    "supplyTruck__man_sv": {"axles": 3, "hub": "western", "bed": "canvas"},
    "supplyTruck__renault_gbc_180": {"axles": 3, "hub": "western", "bed": "canvas"},
    "supplyTruck__kamaz_5350": {"axles": 3, "hub": "eastern", "bed": "canvas"},
    "supplyTruck__kraz_6322": {"axles": 3, "hub": "eastern", "bed": "pallet_crane"},
    "supplyTruck__sx2190": {"axles": 3, "hub": "eastern", "bed": "container"},
    "supplyTruck__ashok_leyland_stallion": {"axles": 3, "hub": "western", "bed": "canvas"},
    "supplyTruck__field_supply_truck": {"axles": 3, "hub": "western", "bed": "pallet_crane"},
}


def build_supply_truck_rig(slug: str, lod: int = 0) -> bv.VehicleRig:
    rig = bv.VehicleRig(lod=lod)
    cfg = SUPPLY_TRUCK_SPECS[slug]
    n_ax = cfg["axles"]
    hub = cfg["hub"]
    bed = cfg["bed"]
    bvl = 0.016 if not lod else 0.0

    if n_ax == 4:
        axles = [-2.95, -1.55, 1.55, 2.95]
        z0, z1, hx = -4.15, 4.15, 1.26
    else:
        axles = [-2.25, -0.85, 2.10]
        z0, z1, hx = -3.55, 3.55, 1.22

    wr, tw, wx = (0.56 if n_ax == 4 else 0.53), 0.40, 1.15
    hp = bv.Part("Hull")
    # Ladder frame chassis + fuel tanks + bumper
    hp.box("metal_dark", (-0.54, 0.68, z0), (0.54, 1.16, z1 - 0.08), bevel=bvl)
    hp.box("metal_dark", (-hx, 0.78, z1 - 0.22), (hx, 1.18, z1 + 0.06), bevel=bvl)
    # Forward armoured tactical cab
    cab_z0 = 1.95 if n_ax == 4 else 1.15
    hp.profile_x(
        "paint",
        [(cab_z0, 1.16), (z1 - 0.06, 1.16), (z1, 1.82), (z1 - 0.28, 2.66), (cab_z0, 2.66)],
        -hx, hx, bevel=bvl, ao_y=(0.65, 2.85),
    )
    if not lod:
        for sx in (-1, 1):
            hp.box("glass", (sx * 0.56 - 0.40, 2.02, z1 - 0.28), (sx * 0.56 + 0.40, 2.46, z1 - 0.05), tint=(0.24, 0.58, 0.52))
            hp.cyl("metal_dark", (sx * (hx - 0.12), 0.86, 0.45), 0.24, 0.95, seg=10, axis="z")
            if hub == "western":
                add_nato_diamond(hp, sx * (hx + 0.008), 1.68, cab_z0 + 0.60, sx, size=0.12)
            else:
                hp.box("markings", (sx * (hx + 0.005), 1.56, cab_z0 + 0.35), (sx * (hx + 0.015), 1.82, cab_z0 + 0.95))

    # Flatbed platform
    bed_z1 = cab_z0 - 0.14
    hp.box("paint", (-hx, 1.18, z0), (hx, 1.40, bed_z1), bevel=bvl)

    if bed == "canvas":
        # Ribbed canvas troop/supply tilt cover
        hp.profile_x(
            "canvas",
            [(z0 + 0.06, 1.40), (bed_z1 - 0.06, 1.40), (bed_z1 - 0.12, 2.62), (z0 + 0.12, 2.82), (z0 + 0.06, 2.62)],
            -hx + 0.04, hx - 0.04, bevel=bvl,
        )
        # Bowed canvas crown
        hp.box("canvas", (-hx + 0.18, 2.58, z0 + 0.08), (hx - 0.18, 2.84, bed_z1 - 0.08), bevel=0.06 if not lod else 0.0)
        if not lod:
            for rz in range(4):
                zz = z0 + 0.45 + rz * ((bed_z1 - z0 - 0.9) / 3.0)
                hp.box("canvas", (-hx + 0.02, 1.42, zz - 0.04), (hx - 0.02, 2.65, zz + 0.04), tint=(0.88, 0.88, 0.85))
    elif bed == "container":
        # ISO tactical logistics container + side markings + A/C unit
        hp.box("paint", (-hx + 0.05, 1.40, z0 + 0.08), (hx - 0.05, 2.78, bed_z1 - 0.08), bevel=bvl)
        hp.box("markings", (-hx + 0.04, 1.92, z0 + 0.90), (hx - 0.04, 2.22, z0 + 2.10))
        if not lod:
            hp.box("metal_dark", (-0.65, 2.05, bed_z1 - 0.08), (0.65, 2.65, bed_z1 + 0.10), bevel=0.01)
    else:
        # Palletized ammo crates + fuel bladders + rear HIAB articulated loading crane
        hp.box("paint", (-hx, 1.40, z0 + 0.04), (hx, 1.72, z0 + 0.14), bevel=bvl)
        for sx in (-1, 1):
            hp.box("paint", (sx * (hx - 0.05), 1.40, z0 + 0.06), (sx * hx, 1.78, bed_z1 - 0.55), bevel=bvl)
        # Ammo & ration pallets forward, fuel drums aft
        hp.box("wood", (-0.98, 1.40, -0.85), (-0.08, 2.22, bed_z1 - 0.65), bevel=bvl)
        hp.box("canvas", (0.08, 1.40, -0.85), (0.98, 2.28, bed_z1 - 0.65), bevel=bvl)
        for dx in (-0.58, 0.0, 0.58):
            hp.cyl("metal_dark", (dx, 1.40, -1.95), 0.27, 0.88, seg=10 if not lod else 6)
        # Rear hydraulic material-handling crane folded over load
        hp.cyl("metal_dark", (0.0, 1.40, z0 + 0.48), 0.22, 1.15, seg=10 if not lod else 6)
        hp.pipe("paint", (0.0, 2.48, z0 + 0.48), (0.0, 2.62, -0.55), 0.11, seg=8 if not lod else 6)

    rig.add("Hull", f"LOD{lod}", (0.0, 0.0, 0.0), hp)
    for side_lbl, sx in (("L", -1), ("R", 1)):
        for i, az in enumerate(axles):
            wp = (sx * wx, wr, az)
            rig.add(f"Wheel_{side_lbl}{i}", f"LOD{lod}", wp, bv.build_offroad_tyre(f"Wheel_{side_lbl}{i}", wp, lod, sx, r=wr, w=tw, hub_style=hub, lugs=20))
    return rig


def build_raider_rig(lod: int = 0) -> bv.VehicleRig:
    """B-21 Raider stealth flying-wing strategic bomber (~20.5m span, ~16.5m length)."""
    rig = bv.VehicleRig(lod=lod)
    p = bc.CraftPart("Fuselage", seed=821)
    by = 1.45
    # Blended low-observable center body
    p.loft_shell("paint", [
        (-5.8, by + 0.12, 0.45, 0.14),
        (-3.6, by + 0.24, 1.85, 0.52),
        (-0.8, by + 0.34, 2.45, 0.78),
        (2.4, by + 0.30, 2.10, 0.68),
        (5.2, by + 0.14, 1.15, 0.34),
        (6.9, by + 0.02, 0.12, 0.05),
    ], seg=14 if lod else 28, subdiv=1 if lod else 2, chine=0.42)
    # Four-pane hawk's-beak stealth cockpit glazing
    p.loft_shell("glass", [
        (2.8, by + 0.84, 0.68, 0.22),
        (4.1, by + 0.82, 0.72, 0.26),
        (5.2, by + 0.56, 0.32, 0.12),
    ], seg=10 if lod else 16, subdiv=1)
    # Swept flying wing + sawtooth trailing edge + buried serpentine intakes
    for m_x, sgn in ((False, 1.0), (True, -1.0)):
        p.airfoil_wing("paint", [
            (1.6, by + 0.18, 4.4, -3.6),
            (5.4, by + 0.16, 0.9, -5.2),
            (10.2, by + 0.12, -3.4, -6.2),
        ], chord_steps=6 if lod else 10, span_steps=1 if lod else 2, thickness=0.085, mirror_x=m_x)
        p.intake_duct(sgn * 1.55, by + 0.62, 2.1, sgn * 1.15, by + 0.35, -1.8, 0.95, 0.34, role="dark")
        p.box("metal_dark", (sgn * 0.95 - 0.45, by + 0.22, -4.4), (sgn * 0.95 + 0.45, by + 0.36, -3.6))
        p.cyl("markings", (sgn * 6.2, by + 0.24, -3.2), 0.45, 0.03, seg=12)
        p.box("metal_dark", (sgn * 0.55 - 0.42, by - 0.32, -2.4), (sgn * 0.55 + 0.42, by - 0.22, 1.8))
    # Tricycle landing gear seated on y = 0
    for gx, gz, gr, dual in ((0.0, 4.1, 0.38, True), (-2.6, -1.1, 0.48, True), (2.6, -1.1, 0.48, True)):
        p.pipe("metal_dark", (gx, by + 0.1, gz), (gx, gr, gz), 0.09, seg=8)
        p.wheel_aircraft((gx, gr, gz), gr, lod=lod, dual=dual)
    rig.add("Fuselage", rig.root_name, (0, 0, 0), p)
    return rig


def build_sixth_gen_rig(style: str, lod: int = 0) -> bv.VehicleRig:
    """Tailless 6th-generation stealth dominance fighter (`F-47`, `J-36`, `FCAS`, `GCAP`)."""
    rig = bv.VehicleRig(lod=lod)
    p = bc.CraftPart("Fuselage", seed=860 + hash(style) % 97)
    by = 1.25
    L = 20.5 if style == "j36" else 19.2
    W = 2.35 if style == "j36" else 2.05
    p.loft_shell("paint", [
        (-L * 0.48, by + 0.12, W * 0.38, 0.28),
        (-L * 0.30, by + 0.18, W * 0.52, 0.48),
        (0.0, by + 0.22, W * 0.50, 0.52),
        (L * 0.24, by + 0.20, W * 0.34, 0.42),
        (L * 0.42, by + 0.08, W * 0.16, 0.20),
        (L * 0.50, by + 0.02, 0.04, 0.04),
    ], seg=14 if lod else 28, subdiv=1 if lod else 3, chine=0.36)
    # Frameless stealth bubble canopy
    p.loft_shell("glass", [
        (L * 0.10, by + 0.64, 0.44, 0.34),
        (L * 0.22, by + 0.68, 0.46, 0.38),
        (L * 0.34, by + 0.46, 0.20, 0.16),
    ], seg=10 if lod else 18, subdiv=1)
    # Cranked-kite / diamond-delta wing (tailless on F-47/J-36, shallow V-tails on FCAS/GCAP)
    for m_x, sgn in ((False, 1.0), (True, -1.0)):
        p.airfoil_wing("paint", [
            (W * 0.42, by + 0.16, L * 0.22, -L * 0.44),
            (4.4, by + 0.15, -L * 0.04, -L * 0.45),
            (7.6 if style == "j36" else 6.9, by + 0.12, -L * 0.34, -L * 0.46),
        ], chord_steps=6 if lod else 9, span_steps=1 if lod else 2, thickness=0.068, mirror_x=m_x)
        p.intake_duct(sgn * W * 0.48, by + 0.08, L * 0.18, sgn * W * 0.36, by + 0.14, -L * 0.12, 0.72, 0.56, role="dark")
        p.intake_duct(sgn * 0.52, by + 0.14, -L * 0.49, sgn * 0.52, by + 0.14, -L * 0.43, 0.85, 0.32, role="metal_dark")
        p.cyl("markings", (sgn * 4.2, by + 0.22, -L * 0.24), 0.36, 0.03, seg=12)
        p.box("metal_dark", (sgn * 0.42 - 0.34, by - 0.28, -L * 0.14), (sgn * 0.42 + 0.34, by - 0.20, L * 0.12))
        if style in ("fcas", "gcap"):
            with p.frame((0.0, by + 0.22, 0.0)):
                p.airfoil_wing("paint", [
                    (0.0, sgn * 0.95, -L * 0.30, -L * 0.46),
                    (1.55, sgn * 0.95, -L * 0.38, -L * 0.48),
                ], chord_steps=5, span_steps=1, thickness=0.065, vertical_cant_deg=sgn * 38.0)
    if style == "j36":
        # J-36 distinctive dorsal third supersonic DSI intake
        p.intake_duct(0.0, by + 0.78, L * 0.05, 0.0, by + 0.45, -L * 0.25, 0.86, 0.42, roundness=0.5, role="dark")
    for gx, gz, gr in ((0.0, L * 0.26, 0.32), (-1.95, -L * 0.09, 0.42), (1.95, -L * 0.09, 0.42)):
        p.pipe("metal_dark", (gx, by, gz), (gx, gr, gz), 0.075, seg=8)
        p.wheel_aircraft((gx, gr, gz), gr, lod=lod)
    rig.add("Fuselage", rig.root_name, (0, 0, 0), p)
    return rig


def build_wingman_rig(style: str, lod: int = 0) -> bv.VehicleRig:
    """Collaborative Combat Aircraft Loyal Wingman (`FQ-42`, `MQ-28 Ghost Bat`, `FH-97A`)."""
    rig = bv.VehicleRig(lod=lod)
    p = bc.CraftPart("Fuselage", seed=870 + hash(style) % 89)
    by = 0.95
    L = 11.4
    p.loft_shell("paint", [
        (-L * 0.48, by + 0.08, 0.36, 0.28),
        (-L * 0.22, by + 0.12, 0.62, 0.50),
        (L * 0.12, by + 0.14, 0.58, 0.48),
        (L * 0.36, by + 0.08, 0.32, 0.28),
        (L * 0.50, by + 0.02, 0.04, 0.04),
    ], seg=12 if lod else 24, subdiv=1 if lod else 2, chine=0.34)
    # EOTS / IRST faceted nose sensor window (no cockpit: unmanned!)
    p.box("glass", (-0.12, by + 0.32, L * 0.30), (0.12, by + 0.44, L * 0.40), bevel=0.02)
    if style == "fh97":
        for sgn in (-1.0, 1.0):
            p.intake_duct(sgn * 0.52, by + 0.10, L * 0.16, sgn * 0.40, by + 0.12, -L * 0.12, 0.44, 0.38, role="dark")
    else:
        p.intake_duct(0.0, by + 0.58, L * 0.10, 0.0, by + 0.32, -L * 0.18, 0.68, 0.32, roundness=0.5, role="dark")
    p.exhaust_nozzle(0.0, by + 0.08, -L * 0.44, -L * 0.50, 0.34, 0.26, seg=10 if lod else 16, petals=False)
    for m_x, sgn in ((False, 1.0), (True, -1.0)):
        p.airfoil_wing("paint", [
            (0.52, by + 0.10, L * 0.10, -L * 0.20),
            (3.85, by + 0.12, -L * 0.16, -L * 0.28),
        ], chord_steps=5 if lod else 8, span_steps=1, thickness=0.07, mirror_x=m_x)
        with p.frame((0.0, by + 0.18, 0.0)):
            p.airfoil_wing("paint", [
                (0.0, sgn * 0.42, -L * 0.30, -L * 0.46),
                (1.35, sgn * 0.42, -L * 0.38, -L * 0.48),
            ], chord_steps=4 if lod else 6, span_steps=1, thickness=0.065, vertical_cant_deg=sgn * 34.0)
        p.cyl("markings", (sgn * 2.4, by + 0.18, -L * 0.10), 0.24, 0.03, seg=10)
    for gx, gz, gr in ((0.0, L * 0.28, 0.22), (-1.15, -L * 0.08, 0.28), (1.15, -L * 0.08, 0.28)):
        p.pipe("metal_dark", (gx, by - 0.08, gz), (gx, gr, gz), 0.055, seg=6)
        p.wheel_aircraft((gx, gr, gz), gr, lod=lod)
    rig.add("Fuselage", rig.root_name, (0, 0, 0), p)
    return rig


def build_orca_rig(style: str, lod: int = 0) -> bv.VehicleRig:
    """Extra-Large Uncrewed Undersea Vehicle (`Orca XLUUV` 26m / `AJX002` 20m)."""
    rig = bv.VehicleRig(lod=lod)
    L = 26.0 if style == "orca" else 21.0
    R = 1.48 if style == "orca" else 1.28
    cy = R
    p = bc.CraftPart("Hull", seed=880 + hash(style) % 53)
    # Rectangular-chined modular XLUUV hull (Orca) or cylindrical torpedo-body (AJX002)
    p.loft_shell("paint", [
        (-L * 0.48, cy, R * 0.24, R * 0.24),
        (-L * 0.36, cy, R * 0.86, R * 0.86),
        (-L * 0.18, cy, R, R),
        (L * 0.28, cy, R, R),
        (L * 0.43, cy, R * 0.82, R * 0.82),
        (L * 0.50, cy, R * 0.18, R * 0.18),
    ], seg=12 if lod else 24, subdiv=1 if lod else 2, cross_power=(0.68 if style == "orca" else 0.95))
    # Low-profile SATCOM/EO mast fairing + team stripe + shrouded pump-jet propulsor
    p.box("paint", (-R * 0.24, cy + R * 0.85, L * 0.12), (R * 0.24, cy + R * 1.55, L * 0.26), bevel=0.06 if not lod else 0.0)
    p.box("markings", (-R * 0.26, cy + R * 1.25, L * 0.15), (R * 0.26, cy + R * 1.48, L * 0.23))
    p.tube_axis("metal_dark", (0, cy, -L * 0.50), (0, cy, -L * 0.44), R * 0.62, R * 0.52, seg=12 if lod else 20)
    # X-stern hydroplanes (Orca) or cruciform planes (AJX002) — kept within the keel envelope so fins never project below y=0
    base_ang = 45.0 if style == "orca" else 0.0
    fin_span = R * 1.18 if style == "orca" else R * 0.94
    for j in range(4):
        ang = math.radians(base_ang + 90.0 * j)
        with p.frame((0, cy, 0), roll=ang):
            p.airfoil_wing("paint", [
                (R * 0.42, 0.0, -L * 0.36, -L * 0.45),
                (fin_span, 0.0, -L * 0.39, -L * 0.46),
            ], chord_steps=4 if lod else 6, span_steps=1, thickness=0.08)
    rig.add("Hull", rig.root_name, (0, 0, 0), p)
    return rig, L, R * 1.35


def build_railgun_ship_rig(style: str, lod: int = 0) -> bv.VehicleRig:
    """Electromagnetic Railgun Cruiser / Test Warship (`Railgun ship` 155m / `JS Asuka` 151m)."""
    rig = bv.VehicleRig(lod=lod)
    L = 154.0 if style == "cruiser" else 151.0
    B = 19.6 if style == "cruiser" else 17.3
    draft = 5.6
    freeboard = 6.2
    D = draft + freeboard
    hp = bc.CraftPart("Hull", seed=890 + hash(style) % 61)
    prof = [(-0.50, 0.52), (-0.35, 0.92), (-0.05, 1.00), (0.20, 0.92), (0.38, 0.52), (0.50, 0.04)]
    hp.naval_hull(L, B, draft, freeboard, prof, bow_sheer=2.1, lod=lod, bulb=True)
    # Stealth integrated bridge superstructure + pulse-power capacitor containers on deck
    hp.chamfer_house(0.0, D, L * 0.04, B * 0.72, 7.5, L * 0.24, taper=0.80, lod=lod)
    hp.chamfer_house(0.0, D + 7.4, L * 0.06, B * 0.44, 5.2, L * 0.11, taper=0.76, lod=lod)
    hp.box("glass", (-B * 0.20, D + 5.2, L * 0.155), (B * 0.20, D + 6.4, L * 0.168))
    for i in range(3):
        cz = -L * 0.14 - i * 8.5
        hp.box("metal_dark", (-B * 0.28, D, cz - 3.2), (B * 0.28, D + 3.1, cz + 3.2), bevel=0.08 if not lod else 0.0)
    hp.box("markings", (-B * 0.36, D + 2.0, L * 0.02), (B * 0.36, D + 3.2, L * 0.07))
    rig.add("Hull", rig.root_name, (0, 0, 0), hp)

    # Articulated Electromagnetic Railgun Turret forward!
    tz = L * 0.29
    ty = D + 0.6
    tp = bc.CraftPart("Turret", seed=891)
    tp.chamfer_house(0.0, ty, tz, 5.8, 3.2, 7.6, taper=0.72, lod=lod)
    for sx in (-1, 1):
        tp.box("metal", (sx * 0.45 - 0.16, ty + 1.4, tz + 3.2), (sx * 0.45 + 0.16, ty + 2.1, tz + 12.8), bevel=0.03 if not lod else 0.0)
    tp.box("paint", (-0.82, ty + 2.05, tz + 2.8), (0.82, ty + 2.45, tz + 12.4))
    rig.add("Turret", "Hull", (0.0, ty, tz), tp)

    # Rotating mast search radar!
    ry, rz = D + 12.8, L * 0.06
    rp = bc.CraftPart("Radar", seed=892)
    rp.cyl("metal_dark", (0.0, ry, rz), 0.35, 1.4, seg=8)
    rp.box("radome", (-2.6, ry + 1.2, rz - 0.35), (2.6, ry + 2.3, rz + 0.35), bevel=0.05 if not lod else 0.0)
    rig.add("Radar", "Hull", (0.0, ry, rz), rp)
    return rig, L, draft


def main():
    os.makedirs(VEH_DIR, exist_ok=True)
    os.makedirs(AIR_DIR, exist_ok=True)
    os.makedirs(SHIP_DIR, exist_ok=True)
    only = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--only=")), "")

    if only in ("", "trucks"):
        # 1. Supply Trucks (10)
        for slug in sorted(SUPPLY_TRUCK_SPECS):
            bv.init_scene()
            bv.export_vehicle(
                os.path.join(VEH_DIR, f"{slug}.glb"),
                build_supply_truck_rig(slug, 0),
                build_supply_truck_rig(slug, 1),
                turret_offset=(3.5, 0.0, -0.5),
                ring_radius=0.0,
            )

    if only in ("", "air"):
        # 2. B-21 Raider (1)
        bv.init_scene()
        bc.export_craft(os.path.join(AIR_DIR, "raider__b_21_raider.glb"), build_raider_rig(0), build_raider_rig(1), wreck_roll=8.0)

        # 3. 6th-Gen Stealth Fighters (6)
        sixth_map = {
            "sixthGen__f_47": "f47",
            "sixthGen__j_36": "j36",
            "sixthGen__fcas_programme": "fcas",
            "sixthGen__scaf_fcas_programme": "fcas",
            "sixthGen__gcap_programme": "gcap",
            "sixthGen__sixth_generation_fighter": "f47",
        }
        for slug, st in sorted(sixth_map.items()):
            bc.export_craft(os.path.join(AIR_DIR, f"{slug}.glb"), build_sixth_gen_rig(st, 0), build_sixth_gen_rig(st, 1), wreck_roll=11.0)

        # 4. Loyal Wingmen CCA (4)
        wing_map = {
            "wingman__fq_42_vengeance": "fq42",
            "wingman__fh_97a": "fh97",
            "wingman__mq_28_ghost_bat": "mq28",
            "wingman__loyal_wingman": "mq28",
        }
        for slug, st in sorted(wing_map.items()):
            bc.export_craft(os.path.join(AIR_DIR, f"{slug}.glb"), build_wingman_rig(st, 0), build_wingman_rig(st, 1), wreck_roll=12.0)

    if only in ("", "orca"):
        # 5. Orca / AJX002 XLUUV Submarines (2)
        for slug, st in (("orca__orca_xluuv", "orca"), ("orca__ajx002", "ajx")):
            r0, L, wl = build_orca_rig(st, 0)
            r1, _, _ = build_orca_rig(st, 1)
            extra = [("Waterline", "LOD0", (0.0, wl, 0.0), None), ("Hull_Bow", "LOD0", (0.0, wl, L * 0.5), None)]
            bc.export_craft(os.path.join(SHIP_DIR, f"{slug}.glb"), r0, r1, extra_lod0_nodes=extra, wreck_roll=14.0)

    if only in ("", "ships"):
        # 6. Electromagnetic Railgun Ships (2)
        for slug, st in (("railgunShip__railgun_ship_trials", "cruiser"), ("railgunShip__js_asuka_railgun", "asuka")):
            r0, L, draft = build_railgun_ship_rig(st, 0)
            r1, _, _ = build_railgun_ship_rig(st, 1)
            extra = [("Waterline", "LOD0", (0.0, draft, 0.0), None), ("Hull_Bow", "LOD0", (0.0, draft, L * 0.5), None)]
            bc.export_craft(os.path.join(SHIP_DIR, f"{slug}.glb"), r0, r1, extra_lod0_nodes=extra, wreck_roll=10.0)

    print(f"P8 COMPLETE (only={only or 'all'}).")


if __name__ == "__main__":
    main()
