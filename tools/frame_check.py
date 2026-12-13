#!/usr/bin/env python3
"""Frame-time check: flies scripted scenes (main.gd --frame-check: the bot at the helm, its
ship kept whole) with --fixed-fps 60, so each frame is one tick and a run plays the same every
time, and reports each scene's frames: the draw calls (exact, the same every run: what a browser
pays for most), the frames over 20, 33 and 50 ms, the median, 99th centile and worst, and where
the script time went (the sim's sections and each layer's drawing, Probe). Under xvfb with the
GL renderer by default, so draw calls are counted (frame times there include software
rasterising, so read them as relative); --headless for scripts' time alone.

  GODOT=godot python3 tools/frame_check.py               every scene
  GODOT=godot python3 tools/frame_check.py high_far      one of them
  GODOT=godot python3 tools/frame_check.py --frames 900  a shorter run (default 1800, 30 s)
  GODOT=godot python3 tools/frame_check.py --check       fail if a scene is over its limits
                                                         (tools/frames/limits.json)
  GODOT=godot python3 tools/frame_check.py --save        write the limits from this run (with
                                                         HEADROOM), on a commit that made frames
                                                         faster; never to make a failing check pass
  GODOT=godot python3 tools/frame_check.py --hide hud,smoke high
                                                         leave layers out, to see what each costs
                                                         (world, fx, smoke, dust, stars, hud,
                                                         post; station, rocks, ships, debris, flash)

A player's report (F8 in the game, or the pause menu's "Report lag": a .json.gz) carries their
machine's frame times and a replay of the flight:

  GODOT=godot python3 tools/frame_check.py --report FILE [--from TICK] [--frames N]
      prints the player's numbers (their slowest frames with where they were, and a timeline),
      then plays the flight again here, drawn from --from (default: 10 s before their slowest
      frame; the world runs undrawn up to it) for --frames, at their window size, and reports
      it like a scene.

Run it alone: another heavy job on the machine slows every frame. Standard library only.
"""
import gzip
import json
import os
import shutil
import statistics
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIMITS = os.path.join(ROOT, "tools", "frames", "limits.json")
SCENES = ["home", "home_far", "high", "high_far", "severe_far"]
# What --check judges: the draw calls (exact run to run) and the worst frames. The counts of
# slow frames grow with the run's length, and under xvfb they are mostly software rasterising.
KEYS = ["draw_calls", "p99", "max"]
HEADROOM = 1.5


def play(scene, frames, gl=True, hide="", extra=(), size=(1280, 720)):
    godot = os.environ.get("GODOT", "godot")
    with tempfile.TemporaryDirectory() as tmp:
        out = os.path.join(tmp, "frames.json")
        args = ["--fixed-fps", "60", "--path", ROOT]
        if gl:
            cmd = ["xvfb-run", "-a", "-s", "-screen 0 %dx%dx24" % size, godot] + args + [
                "--rendering-driver", "opengl3", "--resolution", "%dx%d" % size]
        else:
            cmd = [godot, "--headless"] + args
        cmd += ["--", "--frames=%d" % frames, "--frame-out=" + out] + list(extra)
        if scene:
            cmd.append("--frame-check=" + scene)
        if hide:
            cmd.append("--fc-hide=" + hide)
        subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3600)
        if not os.path.exists(out):
            sys.exit("%s: no result (did the game start?)" % (scene or "replay"))
        with open(out) as f:
            return json.load(f)["frames"]


def summary(rows):
    ms = sorted(r["frame"] / 1000.0 for r in rows)
    n = len(ms)
    dc = sorted(r.get("draw_calls", 0) for r in rows)
    out = {
        "frames": n,
        "draw_calls": dc[n // 2],
        "draw_calls_max": dc[-1],
        "over_20ms": sum(1 for m in ms if m > 20),
        "over_33ms": sum(1 for m in ms if m > 33),
        "over_50ms": sum(1 for m in ms if m > 50),
        "median": round(statistics.median(ms), 2),
        "p99": round(ms[min(n - 1, int(n * 0.99))], 2),
        "max": round(ms[-1], 2),
    }
    parts = {}
    for r in rows:
        for k, v in r.items():
            if k.startswith(("sim", "draw.", "ui", "proc", "bot")):
                parts[k] = parts.get(k, 0) + v
    out["avg_ms"] = {k: round(v / n / 1000.0, 2) for k, v in sorted(parts.items(), key=lambda kv: -kv[1])}
    for k in ["ships", "cells", "shots", "pickups", "rocks", "puffs"]:
        out["avg_" + k] = round(sum(r.get(k, 0) for r in rows) / n)
    return out


def show(name, s):
    print("%-11s %5d frames  draw calls %4d (max %d)  >20ms %4d  >33ms %4d  >50ms %4d  median %6.2f  p99 %6.2f  max %6.2f" % (
        name, s["frames"], s["draw_calls"], s["draw_calls_max"], s["over_20ms"], s["over_33ms"], s["over_50ms"],
        s["median"], s["p99"], s["max"]))
    print("            ships %d  cells %d  shots %d  pickups %d  rocks %d  smoke %d" % (
        s["avg_ships"], s["avg_cells"], s["avg_shots"], s["avg_pickups"], s["avg_rocks"], s["avg_puffs"]))
    print("            ms a frame: " + "  ".join("%s %.2f" % kv for kv in s["avg_ms"].items()))


def take_arg(args, name, default=None):
    if name in args:
        i = args.index(name)
        v = args[i + 1]
        del args[i:i + 2]
        return v
    return default


def report(path, frames, start, gl, hide):
    with open(path, "rb") as f:
        raw = f.read()
    info = json.loads(gzip.decompress(raw) if raw[:2] == b"\x1f\x8b" else raw)
    p = info.get("perf", {})
    print("report written %s (%s), engine %s" % (info.get("written"), info.get("version"), info.get("engine")))
    print("  their machine: %s, %s, %s %s, window %s, scale %s" % (p.get("os"), p.get("browser", ""), p.get("gpu_vendor"),
                                                                 p.get("gpu"), p.get("window"), p.get("device_pixel_ratio", p.get("screen_scale"))))
    print("  settings: %s" % info.get("settings"))
    print("  %d frames flying: >20ms %d  >33ms %d  >50ms %d  >100ms %d   p50 %s  p90 %s  p99 %s ms" % (
        p.get("frames", 0), p.get("over_20ms", 0), p.get("over_33ms", 0), p.get("over_50ms", 0), p.get("over_100ms", 0),
        p.get("p50"), p.get("p90"), p.get("p99")))
    worst = p.get("worst", [])
    if worst:
        print("  their slowest frames:")
        for w in worst[:10]:
            print("    %7.1f ms  tick %6d  %4.1f km  danger %.1f  zoom %.2f  draw calls %4d  ships %3d  cells %4d  shots %3d  rocks %3d  smoke %3d" % (
                w["ms"], w["tick"], w["km"], w["danger"], w["zoom"], w["draw_calls"], w["ships"], w["cells"], w["shots"], w["rocks"], w["smoke"]))
    tl = p.get("timeline", [])
    if tl:
        print("  timeline (every %d samples of 5 s):" % max(1, len(tl) // 20))
        for smp in tl[::max(1, len(tl) // 20)]:
            print("    tick %6d  %4.1f km  danger %.1f  zoom %.2f  mean %5.1f ms  max %6.1f ms  draw calls %4d  ships %3d  cells %4d" % (
                smp["tick"], smp["km"], smp["danger"], smp["zoom"], smp["mean_ms"], smp["max_ms"], smp["draw_calls"], smp["ships"], smp["cells"]))
    rp = info.get("replay", {})
    if not rp.get("ticks"):
        print("no replay in this report (online or arena games aren't recorded)")
        return
    if start is None:
        start = max(int(rp.get("start_tick", 0)), int(worst[0]["tick"]) - 600) if worst else int(rp.get("start_tick", 0))
    win = p.get("window") or rp.get("window") or [1280, 720]
    size = (int(win[0]), int(win[1]))
    print("replaying from tick %d for %d frames at %dx%d..." % (start, frames, size[0], size[1]))
    rows = play(None, frames, gl, hide, ["--replay=" + os.path.abspath(path), "--from=%d" % start], size)
    s = summary(rows)
    show("replay", s)
    slow = sorted(rows, key=lambda r: -r["frame"])[:5]
    print("  slowest here:")
    for r in slow:
        print("    %7.1f ms  tick %6d  zoom %.2f  draw calls %4d  ships %3d  cells %4d  " % (
            r["frame"] / 1000.0, r["tick"], r["zoom"], r.get("draw_calls", 0), r["ships"], r["cells"]) +
            "  ".join("%s %.1f" % (k, v / 1000.0) for k, v in sorted(r.items(), key=lambda kv: -kv[1] if isinstance(kv[1], (int, float)) else 0)
                      if k.startswith(("sim.", "draw.", "proc", "bot")) and v > 1000))


def main():
    args = sys.argv[1:]
    frames = int(take_arg(args, "--frames", 1800))
    hide = take_arg(args, "--hide", "")
    path = take_arg(args, "--report")
    start = take_arg(args, "--from")
    gl = "--headless" not in args and shutil.which("xvfb-run") is not None
    if path:
        report(path, frames, int(start) if start is not None else None, gl, hide)
        return
    save = "--save" in args
    check = "--check" in args
    scenes = [a for a in args if not a.startswith("--")] or SCENES
    limits = {}
    if os.path.exists(LIMITS):
        with open(LIMITS) as f:
            limits = json.load(f)
    results = {}
    failed = []
    for sc in scenes:
        s = summary(play(sc, frames, gl, hide))
        results[sc] = s
        show(sc, s)
        lim = limits.get(sc)
        if check and lim:
            over = [k for k in KEYS if k in lim and s[k] > lim[k]]
            if over:
                failed.append("%s: %s" % (sc, ", ".join("%s %s > %s" % (k, s[k], lim[k]) for k in over)))
    if save:
        for sc, s in results.items():
            limits[sc] = {k: round(s[k] * HEADROOM, 1) for k in KEYS}
            # Draw calls don't vary run to run: a little room only.
            limits[sc]["draw_calls"] = int(s["draw_calls"] * 1.1) + 5
        os.makedirs(os.path.dirname(LIMITS), exist_ok=True)
        with open(LIMITS, "w") as f:
            json.dump(limits, f, indent=2, sort_keys=True)
            f.write("\n")
        print("saved", LIMITS)
    if failed:
        print("SLOWER THAN THE LIMITS:\n  " + "\n  ".join(failed))
        sys.exit(1)


if __name__ == "__main__":
    main()
