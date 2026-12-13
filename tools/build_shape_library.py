"""Build and smoke-test the standalone Windows x64 shape library with Godot."""

import argparse
import json
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "builds/GeometryInk-M3.4-ShapeLibrary.exe"
SCENE = "scenes/weapon_shape_library.tscn"
REFERENCE_IDS = {
    "shape_f0081af2904f755245aa21c99849bd80",  # 锤子
    "shape_28308dd7ba528c4755e5fd3db9365f3f",  # 长棍
    "shape_403edea1708c34b63e15eb27ceb5accb",  # 接长长棍
    "shape_4ece882aa111d9e916504a26f5274450",  # 折角
    "shape_d3f9a39ab93dc854f50afdb4ba1ded04",  # 尖束三角
    "shape_2c30364d5885a77b13e911fb6cf45921",  # 广角三角
    "shape_adb2f22b269d162cefa103e38740206a",  # 多节鞭
    "shape_d62756281747573e273d7761b2d130f3",  # 不规则重锤
    "shape_aace4fccdf2fed2e2e0a260a43c810bb",  # 广角三角 · 单尾
}
SCRIPTS = (
    "scripts/shape_library/shape_library.gd",
    "scripts/shape_library/shape_canvas.gd",
    "scripts/shape_library/shape_gallery.gd",
    "scripts/shape_library/shape_store.gd",
    "scripts/shape_library/shape_geometry.gd",
    "scripts/shape_library/shape_identity.gd",
    "scripts/ui/ink_type.gd",
    "scripts/core/ink_art.gd",
)
PRESET = """[preset.0]
name="Shape Library"
platform="Windows Desktop"
runnable=true
custom_features="shape_library"
export_filter="all_resources"
include_filter="reference_shapes.json"
exclude_filter=""

[preset.0.options]
debug/export_console_wrapper=0
binary_format/embed_pck=true
binary_format/architecture="x86_64"
application/modify_resources=false
"""


def find_editor():
    for name in ("godot", "godot4"):
        if path := shutil.which(name):
            return path
    metadata = ROOT / ".godot/editor/project_metadata.cfg"
    if metadata.is_file():
        match = re.search(r'^executable_path="([^"]+)"', metadata.read_text(encoding="utf-8"), re.M)
        if match and Path(match[1]).is_file():
            return match[1]
    return None


def unique_json_keys(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"Duplicate JSON key: {key}")
        result[key] = value
    return result


def reference_shapes(directory):
    selected = {}
    for volume in sorted(directory.glob("tier_*.json")):
        shapes = json.loads(volume.read_text(encoding="utf-8"), object_pairs_hook=unique_json_keys)["shapes"]
        for key, shape in shapes.items():
            if key not in REFERENCE_IDS and shape.get("id") not in REFERENCE_IDS:
                continue
            if shape.get("id") != key:
                raise ValueError(f"{volume.name}: reference ID does not match its key {key}")
            if key in selected:
                raise ValueError(f"{volume.name}: duplicate reference ID {key}")
            selected[key] = shape
    missing = REFERENCE_IDS - selected.keys()
    if missing:
        raise ValueError(f"Missing reference shapes: {', '.join(sorted(missing))}")
    # Match ShapeStore.load_all(), including its tie-break for equal timestamps.
    return sorted(selected.values(), key=lambda shape: (-shape["updated_at"], shape["id"]))


def stage_project(project):
    project.mkdir()
    for resource in (SCENE, *SCRIPTS, *(script + ".uid" for script in SCRIPTS)):
        target = project / resource
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / resource, target)

    references = reference_shapes(ROOT / "design/weapon_shapes")
    (project / "reference_shapes.json").write_text(json.dumps(references, ensure_ascii=False), encoding="utf-8")

    # Only inherit the version, window setup and renderer from the game.
    source = (ROOT / "project.godot").read_text(encoding="utf-8")
    version = re.search(r'^config/version="[^"]+"$', source, re.M)[0]
    settings = f'''config_version=5

[application]
config/name="GeometryInkShapeLibrary"
{version}
run/main_scene="res://{SCENE}"
'''
    for section in ("display", "rendering"):
        options = source.split(f"[{section}]\n", 1)[1].split("\n[", 1)[0].strip()
        settings += f"\n[{section}]\n{options}\n"
    (project / "project.godot").write_text(settings, encoding="utf-8")
    (project / "export_presets.cfg").write_text(PRESET, encoding="utf-8")


def verify_startup(editor, executable, work):
    # Launch the packaged tool with an empty profile and no source project nearby.
    env = os.environ.copy()
    profile = work / "profile"
    env["APPDATA" if os.name == "nt" else "XDG_DATA_HOME"] = str(profile)
    launch = [executable] if os.name == "nt" else [editor, "--main-pack", executable]
    log = work / "startup.log"
    subprocess.run([*launch, "--headless", "--fixed-fps", "60", "--quit-after", "12", "--log-file", log],
                   cwd=work, env=env, check=True, timeout=60)
    startup = log.read_text(encoding="utf-8", errors="replace")
    app_directory = "Godot" if os.name == "nt" else "godot"
    library = profile / app_directory / "app_userdata/GeometryInkShapeLibrary/weapon_shapes"
    if "ERROR:" in startup:  # Also matches GDScript's "SCRIPT ERROR:".
        raise RuntimeError(f"The packaged tool reported a startup error.\n{startup}")
    if not library.is_dir() or any(library.glob("*.json")):
        raise RuntimeError(f"The packaged tool did not open an empty user library.\n{startup}")


def build(editor):
    OUTPUT.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="geometry-ink-shape-library-") as scratch:
        work = Path(scratch)
        project = work / "project"
        stage_project(project)
        engine = [editor, "--headless", "--path", project]
        subprocess.run([*engine, "--editor", "--import"], cwd=work, check=True, timeout=120)
        # Keep the candidate on the output volume for an atomic final replacement.
        with tempfile.TemporaryDirectory(dir=OUTPUT.parent, prefix=".shape-export-") as staging:
            executable = Path(staging) / OUTPUT.name
            subprocess.run([*engine, "--export-release", "Shape Library", executable],
                           cwd=work, check=True, timeout=180)
            if set(executable.parent.iterdir()) != {executable}:
                raise RuntimeError("Expected one self-contained Windows executable.")
            verify_startup(editor, executable, work)
            executable.replace(OUTPUT)
    print(f"Built {OUTPUT}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", help="Path to the Godot editor with Windows x64 release templates")
    editor = parser.parse_args().godot or find_editor()
    if not editor:
        parser.error("Supply --godot or put Godot on PATH.")
    build(shutil.which(editor) or str(Path(editor).resolve()))
