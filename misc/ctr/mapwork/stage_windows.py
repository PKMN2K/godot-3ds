"""Stage the shared editor, Godot host and standalone compiler for the Windows CI artifact."""

import shutil
import sys
from pathlib import Path
from zipfile import ZipFile

from build import BANNERTOOL, EDITOR_FILES, ROOT, check_editor, checked

GODOT_HOST = "a7e86c1dcbf8a1846f5f26c3d35a2bdd222459b5fc74c52f13f4422941e38001"
MAKEROM = "88df4455e60556374e202d507f54ee03fac7493ec9554ab853157524b6d69db0"


def extract(tool: ZipFile, name: str, target: Path):
    matches = [path for path in tool.namelist() if Path(path).name == name]
    if len(matches) != 1:
        raise ValueError(f"Expected exactly one {name}")
    data = tool.read(matches[0])
    if data[:2] != b"MZ":
        raise ValueError(name)
    target.write_bytes(data)


def stage(inputs: Path, output: Path):
    output.mkdir()
    editor = output / "fieldkit"
    tools = output / "ctr"
    tools.mkdir()
    notices = output / "notices"
    notices.mkdir()
    source = ROOT.parent / "fieldkit"
    check_editor(source)
    for name in sorted(EDITOR_FILES):
        (editor / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source / name, editor / name)
    check_editor(editor)
    with checked(inputs / "host.zip", GODOT_HOST) as host:
        extract(host, "Godot_v4.8-stable_win64.exe", output / "Godot-CTR.exe")
        extract(host, "Godot_v4.8-stable_win64_console.exe", output / "Godot-CTR.console.exe")
    with checked(inputs / "makerom-win.zip", MAKEROM) as maker:
        extract(maker, "makerom.exe", tools / "makerom.exe")
    with checked(inputs / "bannertool.zip", BANNERTOOL) as banner:
        (tools / "bannertool.exe").write_bytes(banner.read("windows-x86_64/bannertool.exe"))
    runtime = ROOT.parent / "standalone/build/mte.elf"
    if runtime.read_bytes()[:6] != b"\x7fELF\x01\x01":
        raise ValueError("Missing standalone runtime")
    shutil.copyfile(runtime, tools / "mte.elf")
    shutil.copyfile(ROOT / "bannertool.txt", notices / "bannertool.txt")
    shutil.copyfile(ROOT / "makerom.txt", notices / "makerom.txt")
    shutil.copyfile(ROOT.parent / "standalone/citro3d.txt", notices / "citro3d.txt")
    shutil.copyfile(ROOT.parents[2] / "LICENSE.txt", notices / "Godot.txt")
    shutil.copyfile(ROOT.parents[2] / "COPYRIGHT.txt", notices / "Godot-third-party.txt")
    shutil.copyfile(source / "mte/README.md", output / "START-HERE.md")
    for edition in ("3DS", "OR"):
        (output / f"Open-MTE-{edition}.cmd").write_bytes(b'@echo off\r\ncall "%~dp0fieldkit\\Open-MTE-3DS.cmd"\r\n')


if __name__ == "__main__":
    stage(Path(sys.argv[1]), Path(sys.argv[2]))
