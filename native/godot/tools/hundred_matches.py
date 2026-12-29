#!/usr/bin/env python3
"""Plays tools/hundred-matches.gd many times side by side and adds up what the matches found.

  python3 hundred_matches.py run OUT --from 1 --to 100 [--jobs 4] [--cap 1500] [--wall 300]
  python3 hundred_matches.py run OUT --only 5,14,31 --endless      (these alone; no win by the treasury)
  python3 hundred_matches.py report OUT [--examples 2]

GODOT names the engine (default: godot). Results: build/OUT/<n>.json; a match that has its file is not played again.
"""
import argparse, collections, glob, json, os, subprocess, tempfile, time
from concurrent.futures import ThreadPoolExecutor

PROJECT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.path.abspath(os.path.join(PROJECT, "..", "..", "build"))


def play(a, n):
    target = os.path.join(BUILD, a.out, "%03d.json" % n)
    if os.path.exists(target):
        return n, "kept"
    os.makedirs(os.path.dirname(target), exist_ok=True)
    long = 2 if n % 8 == 0 else 1   # every eighth match goes on into the late game
    cap, wall = a.cap * long, a.wall * long
    home = tempfile.mkdtemp()
    env = dict(os.environ, XDG_DATA_HOME=home, XDG_CONFIG_HOME=home)
    cmd = [os.environ.get("GODOT", "godot"), "--headless", "--fixed-fps", "10", "--path", PROJECT, "--script", "res://tools/hundred-matches.gd", "--",
           f"n={n}", f"out={a.out}", f"cap={cap}", f"wall={wall}"] + (["endless=1"] if a.endless else [])
    with open(target[:-5] + ".log", "w") as log:
        try:
            subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, env=env, timeout=wall + 240)
        except subprocess.TimeoutExpired:
            return n, "HUNG"
    return n, "done" if os.path.exists(target) else "NO RESULT"


def report(a):
    ms = [json.load(open(f)) for f in sorted(glob.glob(os.path.join(BUILD, a.out, "*.json")))]
    print(f"{len(ms)} matches, {sum(m['t'] for m in ms) / 3600:.1f} hours of play, {len({m['nation'] for m in ms})} nations, {len({m['config']['map'] for m in ms})} maps")
    print("ended:", dict(collections.Counter(m["result"] or "open" for m in ms)), " slowest step, ms of work per game second:", sorted(((m["slowest_ms"], m["n"]) for m in ms), reverse=True)[:5])
    kept = collections.defaultdict(collections.Counter)
    pressed = collections.defaultdict(lambda: [0, 0])
    finds = collections.defaultdict(list)
    for m in ms:
        for k, v in m["promises"].items():
            kept[k].update(v)
        for k, v in m["pressed"].items():
            pressed[k][0] += v[0]
            pressed[k][1] += v[1]
        for k, v in m["finds"].items():
            finds[k].append((m, v))
    print("\npromises:")
    for k, v in sorted(kept.items()):
        print(f"  {k}: kept {v['kept']:.0f}, broken {v['broken']:.0f}, ended otherwise {v['void']:.0f}")
    print(f"\nbuttons: {len(pressed)} different, pressed {sum(v[0] for v in pressed.values())} times; without any effect (3 or more tries):")
    for k, v in sorted(pressed.items()):
        if v[0] >= 3 and v[1] == v[0]:
            print("  ", k, v)
    acts = collections.Counter()
    for m in ms:
        acts.update(m["acts"])
    print("\ndone:", ", ".join(f"{k} {v:.0f}" for k, v in acts.most_common()))
    print("\nfound:")
    for k, rows in sorted(finds.items(), key=lambda r: -len(r[1])):
        print(f"* {k}: {sum(v['count'] for _, v in rows)} times in {len(rows)} matches")
        for m, v in rows[:a.examples]:
            print(f"     n={m['n']} {m['plan']} {m['config']['map']}: {v['examples'][0][:330]}")


p = argparse.ArgumentParser()
sub = p.add_subparsers(dest="what", required=True)
r = sub.add_parser("run")
r.add_argument("out")
for flag, default in (("from", 1), ("to", 100), ("jobs", 4), ("cap", 1200), ("wall", 170)):
    r.add_argument("--" + flag, type=int, default=default, dest="first" if flag == "from" else flag)
r.add_argument("--only", default="")
r.add_argument("--endless", action="store_true")
s = sub.add_parser("report")
s.add_argument("out")
s.add_argument("--examples", type=int, default=2)
a = p.parse_args()
if a.what == "report":
    report(a)
else:
    with ThreadPoolExecutor(a.jobs) as pool:
        for n, how in pool.map(lambda n: play(a, n), [int(n) for n in a.only.split(',')] if a.only else range(a.first, a.to + 1)):
            print(time.strftime("%H:%M:%S"), n, how, flush=True)
