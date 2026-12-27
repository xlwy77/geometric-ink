"""Run the complete M3 sandbox matrix. Ink counts drawings only, excluding slots."""

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import csv
import json
import math
import os
from pathlib import Path
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
FIELDS = ("index,name,path,seconds,ink,kills,damage,taken,defeats,first_death_s,"
          "alive,spawned,slams,missed_slams").split(",")
PATHS = ("clockwise", "counter")
# Form index minus one, in mount order. Keep earlier comparisons alongside
# crowd control, defensive, long-range and high-density trace combinations.
GROUPS = (
    (14, 18),          # fork and piercing bow
    (15, 17),          # seal and delayed bomb
    (7, 21),           # hammer with a mobile square shield
    (24, 41),          # stationary octagon and orbiting lantern
    (27, 31, 46),      # pull into trap and crossing links
    (34, 47, 52),      # rotating blades, pickup ring and sun
    (0, 20, 22, 38),   # starter, three-way shot, panel and ice window
    (18, 39, 53, 55),  # piercing shot, refraction and two curved attacks
)


def parse_log(output, loadout, path, args):
    records = [line for line in output.splitlines() if line.startswith("TRIAL,")]
    rows = list(csv.reader(records))
    if not rows or rows[0] != ["TRIAL", *FIELDS]:
        raise ValueError("missing or unexpected TRIAL header")
    times = [*range(args.interval, args.seconds, args.interval), args.seconds]
    if len(rows) != len(times) + 1:
        raise ValueError(f"expected {len(times)} samples, got {len(rows) - 1}")
    result = []
    previous = {}
    for row, time in zip(rows[1:], times):
        if len(row) != len(FIELDS) + 1:
            raise ValueError(f"malformed row {row}")
        data = dict(zip(FIELDS, row[1:]))
        if (data["index"] != "+".join(map(str, loadout)) or data["path"] != path
                or float(data["seconds"]) != time or not data["name"]):
            raise ValueError(f"unexpected trial identity or time {row}")
        columns = ["kills", "spawned", "damage", "taken", "defeats"]
        if loadout in ((6,), (7,)):
            columns += ["slams", "missed_slams"]
            if int(data["missed_slams"]) > int(data["slams"]):
                raise ValueError("missed slams exceed total slams")
        for key in columns:
            value = float(data[key])
            if not math.isfinite(value) or value < previous.get(key, 0):
                raise ValueError(f"invalid cumulative {key} in {row}")
            previous[key] = value
        if int(data["alive"]) != int(data["spawned"]) - int(data["kills"]) or int(data["alive"]) < 0:
            raise ValueError(f"inconsistent enemy count {row}")
        if bool(int(data["defeats"])) != bool(data["first_death_s"]):
            raise ValueError(f"inconsistent death count {row}")
        if data["first_death_s"] and not 0 <= float(data["first_death_s"]) <= time:
            raise ValueError(f"invalid first death time {row}")
        result.append(data)
    return result


def run_trial(loadout, path, args):
    selection = ([f"--start={loadout[0]}", "--count=1"] if len(loadout) == 1
                 else ["--pair=" + ",".join(map(str, loadout))])
    with tempfile.TemporaryDirectory(prefix="geometry-ink-m3-") as scratch:
        log = Path(scratch) / "trial.log"
        env = os.environ.copy()
        for key in ("APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
            env[key] = scratch
        command = [str(args.godot), "--headless", "--path", str(ROOT), "--log-file", str(log),
                   "--fixed-fps", "60", "--quit-after", str(args.seconds * 60 + 300),
                   "--script", "res://tests/sandbox_trials.gd", "--", *selection,
                   f"--path={path}", f"--seconds={args.seconds}", f"--interval={args.interval}"]
        proc = subprocess.run(command, env=env, capture_output=True, timeout=max(120, args.seconds * 3))
        console = (proc.stdout + proc.stderr).decode("utf-8", errors="replace")
        output = log.read_text(encoding="utf-8") if log.is_file() else console
        if proc.returncode or "ERROR:" in output or "ERROR:" in console:
            raise RuntimeError(f"Godot exited {proc.returncode}\n{output[-1800:]}\n{console[-900:]}")
        return parse_log(output, loadout, path, args)


def validate_matrix(results, profiles):
    singles = [results[(i,), PATHS[0]][0] for i in range(len(profiles))]
    if sorted(r["name"] for r in singles) != sorted(p["title"] for p in profiles.values()):
        raise ValueError("single-weapon coverage differs from workshop profiles")
    for (loadout, path), samples in results.items():
        expected_name = "+".join(singles[i]["name"] for i in loadout)
        expected_cost = sum(round(float(singles[i]["ink"]) * 100) for i in loadout)
        for row in samples:
            if row["name"] != expected_name or round(float(row["ink"]) * 100) != expected_cost or expected_cost <= 0:
                raise ValueError(f"{loadout} {path} has inconsistent weapon names or drawing cost")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--jobs", type=int, default=6)
    parser.add_argument("--seconds", type=int, default=90)
    parser.add_argument("--interval", type=int, default=30)
    args = parser.parse_args()
    if min(args.jobs, args.seconds, args.interval) < 1:
        parser.error("--jobs, --seconds and --interval must be positive integers")
    if not args.godot.is_file():
        parser.error(f"Godot executable not found at {args.godot}")
    profiles = json.loads((ROOT / "data/workshop/slice.json").read_text(encoding="utf-8"))["profiles"]
    if len(profiles) != 58:
        parser.error("M3 expects 58 drawable profiles including two fallbacks. Check the trial indices.")
    loadouts = [*((i,) for i in range(len(profiles))), *GROUPS]
    trials = [(loadout, path) for loadout in loadouts for path in PATHS]
    results = {}
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        pending = {pool.submit(run_trial, *key, args): key for key in trials}
        for future in as_completed(pending):
            key = pending[future]
            try:
                results[key] = future.result()
            except Exception as error:
                for task in pending:
                    task.cancel()
                raise SystemExit(f"Trial {key} failed. {error}") from error
            if len(results) % 12 == 0:
                print(f"{len(results)}/{len(trials)} trials complete", flush=True)
    if len(results) != len(trials):
        raise SystemExit("Duplicate or missing trials")
    validate_matrix(results, profiles)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=FIELDS)
        writer.writeheader()
        for key in trials:
            writer.writerows(results[key])
    print(f"{len(loadouts)} loadouts, {len(trials)} trials, {sum(map(len, results.values()))} rows in {args.output}")


if __name__ == "__main__":
    main()
