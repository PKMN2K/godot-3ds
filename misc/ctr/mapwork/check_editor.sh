#!/usr/bin/env bash
# Tests authoring and the 3DS build interface. No game or save files are required.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export XDG_DATA_HOME="$work/data" XDG_CACHE_HOME="$work/cache" XDG_CONFIG_HOME="$work/config"

python3 -B -m unittest mapwork.tests.blender_tile_color

# Copy exactly what the Windows editor ships. Keep the host runtime and
# test fixtures out of the files being evaluated.
python3 -B - "$work" <<'PY'
import json
import re
import shutil
import sys
from pathlib import Path

sys.path.insert(0, "mapwork")
from build import EDITOR_FILES, check_editor, editor_dependency

assert editor_dependency("ctr/makerom.exe")
for unrelated in ("ctr/runtime.elf", "ctr/game.rsf", "ctr/3dsxtool.exe", "ctr/single_screen.elf"):
    assert not editor_dependency(unrelated)
startup = Path("dual_runtime/runtime.c").read_text(encoding="utf-8")
assert "gfxGetFramebuffer(GFX_TOP" in startup and "gfxGetFramebuffer(GFX_BOTTOM" in startup
assert "play(top, bottom," in startup

source = Path("fieldkit")
dest = Path(sys.argv[1]) / "fieldkit"
check_editor(source)
# The ARM reader validates each ID and dimension. Reject catalog drift before packaging.
slots = [json.loads(line.strip().rstrip(",")) for line in (source / "mte/ui_slots.gd").read_text(encoding="utf-8").splitlines() if line.strip().startswith('["or_')]
header = Path("standalone/ui_slots.h").read_text(encoding="utf-8")
ids = re.findall(r"^\s*(UI_[A-Z0-9_]+),", header.split("UI_COUNT", 1)[0], re.MULTILINE)
sizes = re.findall(r"\[(UI_\w+)\] = \{ (\d+), (\d+) \}, // (or_\w+)", header)
assert len(slots) == len(ids) == len(sizes) > 0
assert sizes == [(symbol, str(row[3]), str(row[4]), row[0]) for symbol, row in zip(ids, slots)]
for name in sorted(EDITOR_FILES):
    path = Path(name)
    assert path.parts[0] not in {"game", "dual_screen", "world", "art", "ui", "tests"}, name
    assert path.name not in {"main.tscn", "preview.gd", "preview.tscn", "export_presets.cfg"}, name
    assert path.suffix not in {".pck", ".exe", ".3ds", ".cci", ".mted", ".mtepack"}, name
    (dest / path).parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source / path, dest / path)
assert "[preset." not in (source / "export_presets.cfg").read_text(encoding="utf-8")
for alias in ("main.tscn", "dual_screen/dual.tscn", "addons/map_painter/preview.tscn"):
    assert "res://mte/studio.tscn" in (source / alias).read_text(encoding="utf-8"), alias
check_editor(dest)
PY

function editor_check() {
    timeout 120s "${GODOT:-godot}" --headless --path "$work/fieldkit" "$@" 2>&1 | tee "$work/output"
    if grep -Eq '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|FAIL )' "$work/output"; then
        return 1
    fi
}
# Check button boundaries without running a game or distributing test art.
c++ -std=c++20 -fsyntax-only standalone/tests/ultra_rules.cpp
cc -std=c11 standalone/tests/ui_controls.c -o "$work/ui_controls"
"$work/ui_controls"
editor_check --import
editor_check --quit-after 3
mkdir -p "$work/fieldkit/tests"
cp fieldkit/tests/studio_fixture.gd "$work/fieldkit/tests/"
for name in rom_launcher console_menu ctr_source ultra_sun ctr_maps mte_project paint_tools paint_document terrain scenery opening standalone home_menu ui_art pokemon battle_database ability_rules motion field_battle multi_battle evolution audio sound_banks world world_capacity navigation asset_backup project_open; do
    file="tests/${name}_test.gd"
    cp "fieldkit/$file" "$work/fieldkit/$file"
    editor_check --script "res://$file"
done
# Exercise the card writer with generated data, including a record split across chunks.
if [[ "${MTE_TEST_FULL_CARD:-0}" == 1 ]]; then
    python3 -B fieldkit/tests/ultra_fixture.py generate "$work"
    editor_check --script res://mte/ctr_cli.gd -- inspect "$work/fixture.3ds"
    grep -q '"product":"CTR-P-A2AA"' "$work/output"
    timeout 360s "${GODOT:-godot}" --headless --path "$work/fieldkit" --script res://tests/ultra_sun_test.gd -- "$work" 2>&1 | tee "$work/output"
    if grep -Eq '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|FAIL )' "$work/output"; then
        exit 1
    fi
    python3 -B fieldkit/tests/ultra_fixture.py verify "$work"
fi
# Private integration checks need developer-supplied assets and emulator captures.
# Check that both scripts load against the packaged editor here.
for name in ui_gameplay ui_capture; do
    file="tests/${name}_test.gd"
    cp "fieldkit/$file" "$work/fieldkit/$file"
    editor_check --check-only --script "res://$file"
done
echo "MTE-3DS editor and 3DS build interface passed."
