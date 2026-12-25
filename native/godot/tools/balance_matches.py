#!/usr/bin/env python3
"""Runs tools/balance-matches.gd many times side by side and adds the matches up.

  python3 balance_matches.py run OUT --maps small,steppe --levels easy,normal,hard --seeds 1,2 [--jobs 4] [--cap 3600] [--style standard] [--set key=value]
  python3 balance_matches.py report OUT [OUT2 ...]

GODOT names the engine (default: godot). Results: build/OUT/<map>-<level>-<seed>.json.
"""
import argparse, collections, glob, json, os, statistics as st, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
BUILD = os.path.abspath(os.path.join(PROJECT, "..", "..", "build"))


def play(job):
    out, name, args = job
    target = os.path.join(BUILD, out, name + ".json")
    if os.path.exists(target):
        return name, "kept"
    os.makedirs(os.path.join(BUILD, out), exist_ok=True)
    home = tempfile.mkdtemp()
    env = dict(os.environ, XDG_DATA_HOME=home, XDG_CONFIG_HOME=home)
    cmd = [os.environ.get("GODOT", "godot"), "--headless", "--fixed-fps", "10", "--path", PROJECT, "--script", "res://tools/balance-matches.gd", "--",
           f"name={name}", f"out={out}"] + args
    with open(target[:-5] + ".log", "w") as log:
        subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, env=env, timeout=5400)
    return name, "done" if os.path.exists(target) else "NO RESULT"


def run(a):
    jobs = []
    for seed in a.seeds.split(","):
        for m in a.maps.split(","):
            for level in a.levels.split(","):
                tag = "" if a.style == "standard" else a.style + "-"
                jobs.append((a.out, f"{tag}{m}-{level}-{seed}", [f"map={m}", f"level={level}", f"seed={seed}", f"cap={a.cap}", f"players={a.players}", f"style={a.style}"] + a.set))
    with ThreadPoolExecutor(a.jobs) as pool:
        for name, how in pool.map(play, jobs):
            print(time.strftime("%H:%M:%S"), name, how, flush=True)


def med(values):
    return round(st.median(values), 2) if values else "-"


def ending(m):
    if m["result"] == "":
        return "open"
    words = m["end"].lower()
    path = next((p for p in ("dominance", "technology", "economic", "diplomatic") if p + " victory" in words), None)
    return f"{m['result']}: {path or 'conquest'}"


def report(outs):
    for out in outs:
        matches = [json.load(open(f)) for f in sorted(glob.glob(os.path.join(BUILD, out, "*.json")))]
        print(f"\n## {out}: {len(matches)} matches")
        groups = collections.defaultdict(list)
        for m in matches:
            groups[(m["config"]["style"], m["level"])].append(m)
        for (style, level), ms in sorted(groups.items()):
            print(f"\n### {style}, {level} ({len(ms)})")
            print("endings:", dict(collections.Counter(ending(m) for m in ms)))
            print("length, minutes:", sorted(round(m["t"] / 60) for m in ms))
            if style != "standard":
                print("last state:", [m["rows"][-1].get("mode") for m in ms])
            last = [n for m in ms for n in m["rows"][-1]["nations"]]
            every = [n for m in ms for r in m["rows"] for n in r["nations"] if not n["out"]]
            for who, f in (("you", lambda n: n["id"] == 0), ("rival", lambda n: n["id"] > 0)):
                mine, end = [n for n in every if f(n)], [n for n in last if f(n)]
                if not mine:
                    continue
                line = {"army": med([n["army"] for n in end]), "buildings": med([n["buildings"] for n in end]), "towns": med([n["towns"] for n in end]), "money": med([n["money"] for n in end]), "lost": med([n["lost"] for n in end]),
                        "minutes at war %": round(100 * sum(n["wars"] > 0 for n in mine) / len(mine)), "approval": med([n.get("approval", 0) for n in mine]), "support": med([n["support"] for n in mine]),
                        "governments fallen": sum(n.get("fell", 0) for n in end), "elections won": sum(n.get("won", 0) for n in end),
                        "sanctioned % of minutes": round(100 * sum(n["power_income"] < 0.99 for n in mine) / len(mine)), "income when sanctioned": med([n["power_income"] for n in mine if n["power_income"] < 0.99]),
                        "production cut %": round(100 * sum(n["power_production"] < 0.99 for n in mine) / len(mine)), "politics income": med([n.get("politics_income", 1) for n in mine]), "town income": med([n["town_income"] for n in mine])}
                print(who, line)
                held = [n["unrest"] for n in mine if n["occupied"] > 0]
                if held:
                    print("   unrest while occupying:", med(held), "max", max(held), "samples", len(held))
            fallen = sum(n["out"] for n in last)
            print("rivals fallen:", fallen, "of", sum(n["id"] > 0 for n in last))
            words = collections.Counter()
            for m in ms:
                for _, line in m["news"]:
                    for key in ("declared war", "ceasefire", " took ", "liberated", "REVOLT", "sabotaged", "CRISIS:", "ELECTION WON", "ELECTION LOST", "COUP", "a coup in", "votes its government out", "resigns", "surrender", "nuclear", "NEW ERA", "anctions"):
                        if key in line and not line.startswith("ANSWER"):
                            words[key] += 1
            print("news per match:", {k: round(v / len(ms), 1) for k, v in words.most_common()})


p = argparse.ArgumentParser()
sub = p.add_subparsers(dest="what", required=True)
r = sub.add_parser("run")
r.add_argument("out")
for flag, default in (("maps", "small,steppe"), ("levels", "easy,normal,hard"), ("seeds", "1"), ("cap", "3600"), ("players", "4"), ("style", "standard")):
    r.add_argument("--" + flag, default=default)
r.add_argument("--jobs", type=int, default=4)
r.add_argument("--set", action="append", default=[])
s = sub.add_parser("report")
s.add_argument("out", nargs="+")
a = p.parse_args()
run(a) if a.what == "run" else report(a.out)
