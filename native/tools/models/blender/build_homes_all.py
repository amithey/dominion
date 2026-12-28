"""Every housing block (build_homes.py), in every regional style, into the game's assets, a few at a time.
python build_homes_all.py [variant ...]        (needs the bpy module; with a Blender program, run build_homes.py in it instead)"""
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "../../../godot/assets/art/blender"))
VARIANTS = ["cottage", "residential", "workerHouse", "luxuryVillas", "housing", "apartments", "villageCenter"]
HAMLETS = {"hamletGreen": ["euro", "med", "asia", "arab", "india"], "hamletLane": ["euro", "med", "asia", "arab", "india"], "hamletHill": ["euro", "med", "asia", "arab", "india"],
           "hamletRing": ["africa"], "hamletFarm": ["us"]}         # (only in the styles that have such villages: districts.hamlet)
SECOND = ["cottage", "residential", "housing", "apartments"]      # these come as two different blocks


def make(job):
    name, words = job
    done = subprocess.run([sys.executable, os.path.join(HERE, "build_homes.py"), "--", os.path.join(OUT, name + ".glb"), *words], capture_output=True, text=True)
    line = [l for l in done.stdout.splitlines() if l.startswith("MODEL")]
    return line[0] if line else "FAILED %s\n%s" % (name, done.stderr[-1500:])


jobs = []
for v in sys.argv[1:] or VARIANTS + list(HAMLETS):
    for style in HAMLETS.get(v, ["euro", "med", "asia", "arab", "us", "india", "africa"]):
        end = "" if style == "euro" else "_" + style
        jobs.append((v + end, [v, style]))
        if v in SECOND:
            jobs.append((v + "_b" + end, [v, style, "b"]))
with ThreadPoolExecutor(4) as pool:
    for line in pool.map(make, jobs):
        print(line, flush=True)
