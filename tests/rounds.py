#!/usr/bin/env python3
"""Plays whole rounds of Closing Ground between bots, several at once, and sums up how they went.

Run: python3 tests/rounds.py [<godot>] [--salts 1-12] [--jobs 6] [--save before.json] [--against before.json]
Each round is a Godot of its own, running `tests/royale.tscn -- bots`. `--save` keeps the numbers, and `--against`
shows those of an earlier run beside the new ones. Chance plays a part even with the same salts, so compare many rounds.
"""
import argparse, json, os, re, statistics, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def play(godot, salt):
    """The numbers of one round, and what was wrong with it."""
    done = subprocess.run([godot, "--headless", "--fixed-fps", "60", "--path", ROOT, "res://tests/royale.tscn", "--", "bots"],
                          env={**os.environ, "SALTS": str(salt), "PEOPLE": "0"}, capture_output=True, text=True, timeout=1500)
    out = done.stdout + done.stderr
    wrong = re.findall(r"^(?:FAIL.*|.*SCRIPT ERROR.*)$", out, re.M)
    line = re.search(r"^NUMBERS (.*)$", out, re.M)
    if not line:
        wrong.append("no numbers, exit %d" % done.returncode)
    print("      round %s done%s" % (salt, "".join("\n      " + w[:300] for w in wrong)), file=sys.stderr, flush=True)
    return json.loads(line[1]) if line else None, wrong


def sums(rounds):
    """name -> (middle, least, most) or a text, over all rounds."""
    def of(get):
        v = [x for x in map(get, rounds) if x is not None]
        return (statistics.median(v), min(v), max(v)) if v else "-"
    out = {
        "round ends, s": of(lambda r: r["ends"]),
        "first landing, s": of(lambda r: r["landed"]),
        "half are armed, s after landing": of(lambda r: r["armed"]),
        "first hit, s after first landing": of(lambda r: r["first_hit"] - r["landed"] if r["first_hit"] >= 0 else None),
        "first death, s after first landing": of(lambda r: r["first_death"] - r["landed"] if r["first_death"] >= 0 else None),
        "longest quiet stretch, s": of(lambda r: r["quiet"]),
        "it begins, s after first landing": of(lambda r: r["quiet_from"] - r["landed"]),
    }
    for i in range(max(len(r["left"]) for r in rounds)):
        out["squads left when area %d has closed" % (i + 1)] = of(lambda r: r["left"][i][0] if i < len(r["left"]) else None)
        out["people left when area %d has closed" % (i + 1)] = of(lambda r: r["left"][i][1] if i < len(r["left"]) else None)
    deaths = sum(len(r["deaths"]) for r in rounds)
    share = lambda n: "%d of %d (%.0f%%)" % (n, deaths, 100.0 * n / max(deaths, 1))
    for how in sorted({h for r in rounds for h in r["causes"]}):
        out["deaths by " + how] = share(sum(r["causes"].get(how, 0) for r in rounds))
    out["died with empty hands"] = share(sum(r["bare"] for r in rounds))
    out["died with a squadmate alive"] = share(sum(r["mated"] for r in rounds))
    out["and one within 30 m"] = share(sum(r["near"] for r in rounds))
    downs = sum(r.get("downs", 0) for r in rounds)
    if downs:
        out["wounded, in each round"] = "%.1f" % (downs / len(rounds))
        out["of them helped up"] = "%.0f%%" % (100.0 * sum(r["helped"] for r in rounds) / downs)
    if any(r.get("calls") for r in rounds):
        out["calls by radio, in each round"] = "%.1f" % (sum(len(r["calls"]) for r in rounds) / len(rounds))
        out["people called back, in each round"] = "%.1f" % (sum(r["back"] for r in rounds) / len(rounds))
    alone = [a for r in rounds for a in r["alone"]]
    out["squad's first death to its last, s"] = (statistics.median(alone), min(alone), max(alone)) if alone else "-"
    for name, key in (("nearest enemy on landing, m", "apart"), ("distance of a kill by gun, m", "reach")):
        every = [x for r in rounds for x in r.get(key, [])]
        if every:
            out[name] = (statistics.median(every), min(every), max(every))
    out["largest message to a player, bytes"] = of(lambda r: r.get("packet"))
    out["rounds whose last death was the area's"] = "%d of %d" % (sum(r["last"] == "area" for r in rounds), len(rounds))
    return out


def text(v):
    return v if isinstance(v, str) else "%.0f  (%.0f to %.0f)" % tuple(v)


def main():
    a = argparse.ArgumentParser()
    a.add_argument("godot", nargs="?", default="godot")
    a.add_argument("--salts", default="1-12")
    a.add_argument("--jobs", type=int, default=6)
    a.add_argument("--save")
    a.add_argument("--against")
    a = a.parse_args()
    salts = []
    for part in a.salts.split(","):
        ends = part.split("-")
        salts += range(int(ends[0]), int(ends[-1]) + 1)
    began = time.time()
    with ThreadPoolExecutor(a.jobs) as pool:
        played = list(pool.map(lambda s: play(a.godot, s), salts))
    rounds = [r for r, _ in played if r]
    if rounds:
        old = sums(json.load(open(a.against))) if a.against else {}
        new = sums(rounds)
        print("%d rounds in %.0f s: the middle value (least to most)\n" % (len(rounds), time.time() - began))
        for name in list(new) + [n for n in old if n not in new]:
            print("%-42s %-26s %s" % (name, text(new.get(name, "-")), text(old[name]) if name in old else ""))
        if a.save:
            json.dump(rounds, open(a.save, "w"))
    wrong = sum(bool(w) for _, w in played)
    print("\n%d rounds with something wrong" % wrong)
    sys.exit(1 if wrong else 0)


main()
