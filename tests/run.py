"""Run the Godot suites from any working directory and require a completed result."""

import argparse
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def find_engine():
    for candidate in ("godot", "godot4"):
        if path := shutil.which(candidate):
            return path
    metadata = ROOT / ".godot/editor/project_metadata.cfg"
    if metadata.is_file():
        match = re.search(r'^executable_path="([^"]+)"', metadata.read_text(encoding="utf-8"), re.MULTILINE)
        if match and Path(match[1]).is_file():
            return match[1]
    return None


def run(engine, project, logs, name, args, expected=0):
    log = logs / f"{name}.log"
    command = [engine, "--headless", "--path", str(project), "--log-file", str(log), *args]
    env = os.environ.copy()
    # Configuration tests write to user://. Keep that data in this test run.
    env["APPDATA" if os.name == "nt" else "XDG_DATA_HOME"] = str(logs)
    result = subprocess.run(command, capture_output=True, timeout=120, env=env)
    output = (result.stdout + result.stderr).decode("utf-8", errors="replace")
    if log.is_file():
        output = log.read_text(encoding="utf-8", errors="replace")
    if result.returncode != expected or "SCRIPT ERROR:" in output or (expected == 0 and "ERROR:" in output):
        raise RuntimeError(f"{name} exited with {result.returncode}\n{output}")
    for warning in re.findall(r"^WARNING:.*", output, re.MULTILINE):
        print(f"{name} {warning}", flush=True)
    return output


def check_tool_isolation(engine, scratch):
    project = scratch / "isolated"
    project.mkdir()
    for name in ("data", "scenes", "scripts"):
        shutil.copytree(ROOT / name, project / name)
    shutil.copyfile(ROOT / "project.godot", project / "project.godot")
    cache = Path(".godot/global_script_class_cache.cfg")
    (project / cache.parent).mkdir()
    shutil.copyfile(ROOT / cache, project / cache)
    (project / "data/weapons/patterns/slice.json").write_text("[", encoding="utf-8")
    args = ["--fixed-fps", "60", "--quit-after", "5"]
    output = run(engine, project, scratch, "isolated-library", [*args, "res://scenes/weapon_shape_library.tscn"])
    if "JSON parse error" in output or not (project / "design/weapon_shapes").is_dir():
        raise RuntimeError(f"shape library failed to initialize independently\n{output}")
    for scene in ("main_menu", "workshop_game", "inkhouse_trial", "weapon_sandbox", "game"):
        output = run(engine, project, scratch, "isolated-" + scene, [*args, f"res://scenes/{scene}.tscn"], expected=1)
        if "patterns/slice.json" not in output or "JSON parse error" not in output:
            raise RuntimeError(f"{scene} did not diagnose the invalid rule file\n{output}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", help="Path to the Godot executable")
    engine = parser.parse_args().godot or find_engine()
    if not engine:
        parser.error("Supply --godot or add Godot to PATH.")
    suites = sorted((ROOT / "tests").glob("*_test.gd"))
    if not suites:
        raise RuntimeError("No Godot test suites found")
    total = 0
    with tempfile.TemporaryDirectory(prefix="geometry-ink-tests-") as directory:
        scratch = Path(directory)
        run(engine, ROOT, scratch, "import", ["--editor", "--import"])
        for suite in suites:
            output = run(engine, ROOT, scratch, suite.stem, [
                "--fixed-fps", "60", "--script", "res://tests/" + suite.name,
            ])
            label = suite.stem.removesuffix("_test").replace("_", " ").upper()
            marker = re.search(rf"^INK {re.escape(label)} PASS \(([1-9][0-9]*) assertions\)$", output, re.MULTILINE)
            if not marker:
                raise RuntimeError(f"{suite.name} exited without its completion marker\n{output}")
            print(marker[0], flush=True)
            total += int(marker[1])
        check_tool_isolation(engine, scratch)
    print(f"{len(suites)} suites, {total} assertions. Startup isolation passed.")


if __name__ == "__main__":
    main()
