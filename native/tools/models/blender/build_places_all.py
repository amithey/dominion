"""Every building a player places, except the housing (build_homes_all.py), into the game's assets, a few at a time.
python build_places_all.py [model ...]        (needs the bpy module)      e.g. build_places_all.py oilRefinery bank bank_asia"""
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "../../../godot/assets/art/blender"))
STYLES = ["euro", "med", "asia", "arab", "us", "india", "africa"]
# model -> [script, words after the output path...]
ONE = {
    "farm": ["resources", "farm"], "oilRefinery": ["resources", "oilRefinery"], "chipFab": ["resources", "chipFab"],
    "nuclearReactor": ["resources", "nuclearReactor"], "solarFarm": ["resources", "solarFarm"],
    **{"extractor_" + k: ["resources", k] for k in ("oil", "iron", "gold", "silicon", "uranium", "diamond")},
    "airfield": ["airfield"], "forwardBase": ["forward_base"], "ammoDepot": ["ammo_depot"], "barracks": ["barracks"], "bunker": ["bunker"], "commandCenter": ["command_center"],
    "aiDataCenter": ["data_centre"], "foodDepot": ["food_depot"], "fusionCell": ["fusion_cell"], "helipad": ["helipad"], "missileSilo": ["missile_silo"],
    "mountainMine": ["mountain_mine"], "offshoreRig": ["offshore_rig"], "port": ["port"], "powerPlant": ["power_plant"], "railwayStation": ["railway_station"],
    "samSite": ["sam_site"], "samSiteVls": ["sam_site", "vls"], "shipyard": ["shipyard"], "specialLab": ["special_lab"], "strategicComplex": ["strategic_complex"],
    "tankFactory": ["tank_factory"], "warehouse": ["warehouse"], "waterTreatment": ["water_treatment"],
    "tvStation": ["office_tower", "tv"], "techPark": ["office_tower", "tech"], "intelAgency": ["office_tower", "intel"],
    "lighthouse": ["civic_extra", "lighthouse"], "prison": ["civic_extra", "prison"], "embassy": ["civic_extra", "embassy"],
    "stadium": ["leisure", "stadium"], "fishingPlatform": ["fishing_platform"],
    **{"fort_" + k: ["fortification", k] for k in ("trench", "dugout", "hedgehog", "atDitch")},
    **{"work" + k.capitalize(): ["great_works", k] for k in ("rail", "fusion", "spaceport", "shield", "water", "capital")},
    **{"work" + k.capitalize(): ["national_projects", k] for k in ("dam", "nuclear", "energy", "solar", "port", "airport", "industry", "farm", "road", "homes", "mine")},
    "park": ["leisure", "park"], "fishingWharf": ["leisure", "wharf"],
    **{"worship_" + k: ["worship", k] for k in ("church", "mandir", "mosque", "pagoda", "synagogue")},
}
STYLED = {
    "bank": ["bank"], "cityCenter": ["city_centre"], "cityHall": ["city_hall"], "courthouse": ["courthouse"], "fireStation": ["fire_station"],
    "hospital": ["hospital"], "hq": ["headquarters"], "library": ["library"], "market": ["market"], "museum": ["museum"], "policeStation": ["police_station"],
    "school": ["school"], "university": ["university"], "stockExchange": ["civic_extra", "stockExchange"],
}


def make(job):
    name, words = job
    out = os.path.join(os.environ.get("OUT", OUT), name + ".glb")
    done = subprocess.run([sys.executable, os.path.join(HERE, "build_%s.py" % words[0]), "--", out, *words[1:]], capture_output=True, text=True,
                          env={**os.environ, "PYTHONHASHSEED": "0"})
    line = [l for l in done.stdout.splitlines() if l.startswith("MODEL")]
    return line[0] if line else "FAILED %s\n%s" % (name, done.stderr[-1500:])


jobs = list(ONE.items())
for name, words in STYLED.items():
    jobs += [(name + ("" if s == "euro" else "_" + s), words + [s]) for s in STYLES]
wanted = sys.argv[1:]
jobs = [j for j in jobs if not wanted or j[0] in wanted]
with ThreadPoolExecutor(4) as pool:
    for line in pool.map(make, jobs):
        print(line, flush=True)
