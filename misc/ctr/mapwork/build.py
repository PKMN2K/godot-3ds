#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Package the MTE-OR project editor and a separate, project-aware Porymap3D process."""

import argparse
import hashlib
import io
import os
import subprocess
import tempfile
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

ROOT = Path(__file__).resolve().parent
PORY = "34a6f21ee6da5e8237ce6f5d597c23bc3c7f2394019dadd0662f9b6400e45fba"
GODOT = "3bb6f61990672c9ed6c2ed314e807685a8e4401328afa6e8df3b1240b74d6f62"
BANNERTOOL = "e4259c08fe8944ebadd5f4b96f9a8603e5427338074cfc46323fbbc3410d51ed"
MAIN = "ctrmap.setup.MteMaps"


def checked(path, expected):
    if hashlib.sha256(path.read_bytes()).hexdigest() != expected:
        raise ValueError(f"Unexpected release {path.name}. See mapwork/README.md for pinned inputs.")
    return ZipFile(path)


def change(source, before, after):
    if source.count(before) != 1:
        raise ValueError("Source no longer matches " + before)
    return source.replace(before, after)


def integrate(path, s):
    if path == "Workspace.java":
        return change(s, '"Porymap3D/Workspace"', '"MTE-OR/MapWorkshop"')
    if path == "CtrmapMainframe.java":
        s = change(
            s,
            "Workspace.loadWorkspace();",
            """Workspace.loadWorkspace();
        String root = System.getProperty("mte.mapRoot");
        if (root != null) {
            Workspace.WORKSPACE_PATH = new java.io.File(root, "Workspace").getAbsolutePath();
            Workspace.GAMEDIR_PATH = new java.io.File(root, "RomFS").getAbsolutePath();
            Workspace.TILESET_DEFAULT = true;
        }""",
        )
        s = change(s, 'new JFrame("Porymap3D")', 'new JFrame("MTE-OR  ·  Maps & events  |  Porymap3D")')
        s = change(
            s,
            "mZonePnl.loadEverything();\n\t\t\tmTextEditor.loadGarc();",
            """String selected = System.clearProperty("mte.zone");
            if (selected == null) mZonePnl.loadEverything();
            else mZonePnl.loadEverything(() -> {
                int zone = Integer.parseInt(selected);
                desk.reveal(zone);
                mZonePnl.selectZone(zone);
            });
            mTextEditor.loadGarc();""",
        )
        # The MTE session must never silently switch to an unrelated workspace.
        for method in ("setupGame", "workspaceSettingsAction"):
            entry = "private void " + method + "() {"
            s = change(
                s,
                entry,
                entry
                + """
        if (System.getProperty("mte.mapRoot") != null) {
            JOptionPane.showMessageDialog(frame, "Save and close Maps & events, then switch projects in MTE-OR.");
            return;
        }""",
            )
        return s
    if path == "NewMapWizard.java":
        # Both creation and linking must use the same native tile and occupancy checks.
        s = change(s, "private static int door(", "public static int door(")
        return change(s, "private static void checkRegionOwners(", "public static void checkRegionOwners(")
    if path != "humaninterface/LayoutDesigner.java":
        return s
    default = 'Paths.get(System.getProperty("user.home"),"Porymap3D","Layouts")'
    s = change(s, default, 'Paths.get(System.getProperty("mte.layouts",' + default + ".toString()))")
    s = change(
        s,
        "private final LayoutCanvas canvas;",
        """private final LayoutCanvas canvas;
    private final MapTilesets sets = new MapTilesets();""",
    )
    s = change(
        s,
        "toggles.add(guides);",
        """if (!patch && System.getProperty("mte.layouts") != null)
            toggles.add(button("Tileset…", () -> { if (sets.manage(this)) applySet(); }));
        toggles.add(guides);""",
    )
    s = change(
        s,
        "target=live;\n        offline=problem;",
        """target=live;
        offline=problem;
        if (!patch && live != null && System.getProperty("mte.layouts") != null) {
            sets.attach(this, live.zone);
            applySet();
        }""",
    )
    s = change(
        s,
        "private void filter() {",
        """private void applySet() {
        tiles.setListData(sets.terrain());
        tiles.setSelectedIndex(0);
        search.setText("");
        filter();
    }

    private void filter() {""",
    )
    return change(s, "if (!e.auto && (e.name+", "if (!e.auto && sets.includes(e) && (e.name+")


def compile_jar(pory, tmp):
    original = pory.read("Porymap3D/app/Porymap3D.jar")
    (tmp / "app.jar").write_bytes(original)
    libs = tmp / "lib"
    libs.mkdir()
    for name in pory.namelist():
        if name.startswith("Porymap3D/app/lib/") and name.endswith(".jar"):
            (libs / Path(name).name).write_bytes(pory.read(name))
    sources = list(sorted((ROOT / "src").glob("*.java")))
    classes = tmp / "classes"
    classes.mkdir()
    with ZipFile(io.BytesIO(pory.read("Porymap3D/source/Porymap3D-0.5-source.zip"))) as source:
        from motion_patch import project_studio, standalone_exporter
        from tiles_patch import patch

        root = "Porymap3D/src/ctrmap/"
        for name, result in (
            ("humaninterface/AnimationStudio.java", "ProjectAnimationStudio.java"),
            ("formats/animation/GfMotion.java", "GfMotion.java"),
            ("formats/animation/BlenderBridge.java", "BlenderBridge.java"),
        ):
            text = source.read(root + name).decode("utf-8").replace("\r\n", "\n")
            if result == "BlenderBridge.java":
                text = change(
                    text,
                    'getResourceAsStream("/ctrmap/resources/porymap_animation.py")',
                    'getResourceAsStream(Boolean.getBoolean("mte.glbRig") ? "/ctrmap/resources/mte_animation.py" : "/ctrmap/resources/porymap_animation.py")',
                )
            elif result == "GfMotion.java":
                text = change(text, "private Skeleton(int count)", "public Skeleton(int count)")
            else:
                text = project_studio(text, change)
            dest = tmp / result
            dest.write_text(text, encoding="utf-8")
            sources.append(dest)

        for name in (
            "Workspace.java",
            "CtrmapMainframe.java",
            "NewMapWizard.java",
            "MapLayout.java",
            "MapPainter.java",
            "humaninterface/LayoutCanvas.java",
            "humaninterface/LayoutDesigner.java",
            "humaninterface/LayoutTarget.java",
            "humaninterface/PaintForm.java",
            "humaninterface/LayoutPreview.java",
        ):
            text = source.read("Porymap3D/src/ctrmap/" + name).decode("utf-8").replace("\r\n", "\n")
            dest = tmp / Path(name).name
            dest.write_text(patch(name, integrate(name, text)), encoding="utf-8")
            sources.append(dest)
    subprocess.run(
        [
            "java",
            "-m",
            "jdk.compiler/com.sun.tools.javac.Main",
            "-source",
            "17",
            "-target",
            "17",
            "-encoding",
            "UTF-8",
            "-proc:none",
            "-d",
            str(classes),
            "-cp",
            str(tmp / "app.jar") + os.pathsep + str(libs / "*"),
            *map(str, sources),
        ],
        check=True,
    )
    modified = {f.relative_to(classes).as_posix(): f.read_bytes() for f in classes.rglob("*.class")}
    script = pory.read("Porymap3D/blender/porymap_animation.py").decode("utf-8").replace("\r\n", "\n")
    modified["ctrmap/resources/mte_animation.py"] = standalone_exporter(script, change).encode("utf-8")
    modified["ctrmap/resources/mte_tiles.py"] = (ROOT / "blender/mte_tiles.py").read_bytes()
    modified["ctrmap/resources/road_masks.txt"] = (
        ROOT.parent / "fieldkit/addons/map_painter/road_masks.txt"
    ).read_bytes()
    jar = io.BytesIO()
    with ZipFile(jar, "w", ZIP_DEFLATED) as out, ZipFile(io.BytesIO(original)) as old:
        for name in old.namelist():
            if name not in modified:
                out.writestr(name, old.read(name))
        for name, data in sorted(modified.items()):
            out.writestr(name, data)
    return jar.getvalue()


# The Windows distribution hosts Studio and its editing tools. Keep game
# runtimes, scene shortcuts and development tests outside the release.
EDITOR_FILES = {
    "project.godot",
    "Open-MTE-OR.cmd",
    "Open-Monster-Tamer-Essentials.cmd",
    "README.md",
    "mte/studio.tscn",
    "mte/studio.gd",
    "mte/navigation.gd",
    "mte/shell/Nunito_400Regular.ttf",
    "mte/shell/Nunito_700Bold.ttf",
    "mte/shell/OFL.txt",
    "mte/shell/backups.png",
    "mte/shell/bezel.png",
    "mte/shell/brand.png",
    "mte/shell/coast.png",
    "mte/shell/console_theme.gd",
    "mte/shell/cursor.png",
    "mte/shell/deck.png",
    "mte/shell/dismiss.png",
    "mte/shell/keycap.png",
    "mte/shell/lit.png",
    "mte/shell/mark.png",
    "mte/shell/open.png",
    "mte/shell/paper.png",
    "mte/shell/pressed.png",
    "mte/shell/project_menu.gd",
    "mte/shell/quiet.png",
    "mte/shell/restore.png",
    "mte/shell/selected.png",
    "mte/shell/shore.png",
    "mte/shell/source.png",
    "mte/shell/standalone.png",
    "mte/shell/toolbar.png",
    "mte/shell/wordmark.png",
    "mte/zone_data.gd",
    "mte/zone_manager.gd",
    "mte/zone_tiles.gd",
    "mte/zone_preview.gd",
    "mte/audio_bank.gd",
    "mte/audio_card.gd",
    "mte/audio_editor.gd",
    "mte/motion_data.gd",
    "mte/motion_editor.gd",
    "mte/trainer_rig.gd",
    "mte/audio_codec.gd",
    "mte/asset_dialog.gd",
    "mte/asset_catalog.gd",
    "mte/asset_backup.gd",
    "mte/asset_zip.gd",
    "mte/character_registry.gd",
    "mte/github_source.gd",
    "mte/github_default.json",
    "mte/github_archive.gd",
    "mte/github_assets.gd",
    "mte/github_manager.gd",
    "mte/github_settings.gd",
    "mte/home_art.gd",
    "mte/home_menu.gd",
    "mte/home_editor.gd",
    "mte/ui_slots.gd",
    "mte/ui_art.gd",
    "mte/ui_editor.gd",
    "mte/ui_preview.gd",
    "mte/independent.gd",
    "mte/lua_editor.gd",
    "mte/lua_program.gd",
    "mte/battler_materials.gd",
    "mte/independent_art.gd",
    "mte/gameplay_check.gd",
    "mte/ruby_terrain.gd",
    "mte/independent_build.gd",
    "mte/large_cia.gd",
    "mte/memory_monitor.gd",
    "mte/independent_editor.gd",
    "mte/context.gd",
    "mte/project_store.gd",
    "mte/project_open.gd",
    "mte/project_recovery.gd",
    "mte/ctr_editor.gd",
    "mte/ctr_cli.gd",
    "mte/ctr_image.gd",
    "mte/pokemon_rules.gd",
    "mte/regional_forms.gd",
    "mte/regional_card.gd",
    "mte/pokemon_editor.gd",
    "mte/pokemon_card.gd",
    "mte/map_tools.gd",
    "mte/map_panel.gd",
    "mte/database.gd",
    "mte/field_rules.gd",
    "mte/field_actions.gd",
    "mte/field_defaults.gd",
    "mte/native_program.gd",
    "mte/move_profiles.gd",
    "mte/ability_rules.gd",
    "mte/ability_editor.gd",
    "mte/battle_data.gd",
    "mte/battle_editor.gd",
    "mte/type_chart.gd",
    "mte/record_fields.gd",
    "mte/opening_editor.gd",
    "mte/README.md",
    "opening/screen.gd",
    "opening/sequence.gd",
    "addons/map_painter/painter.tscn",
}
EDITOR_FILES.update("data/" + name + ".json" for name in ("adventure", "items", "maps", "moves", "species", "trainers"))
for addon, files in {
    "field_guide": ("plugin.cfg", "plugin.gd", "records.gd", "README.md"),
    "map_painter": (
        "plugin.cfg",
        "plugin.gd",
        "board.gd",
        "brush.gd",
        "borders.gd",
        "terrain.gd",
        "room_plan.gd",
        "room_mesh.gd",
        "room_bake.gd",
        "room_editor.gd",
        "scenery.gd",
        "object_palette.gd",
        "collision_mask.gd",
        "road_masks.txt",
        "document.gd",
        "painter.gd",
        "placements.gd",
        "tiles.gd",
        "underlays/bellshore.webp",
        "underlays/trail.webp",
        "README.md",
    ),
}.items():
    EDITOR_FILES.update(f"addons/{addon}/{name}" for name in files)


def editor_dependency(path):
    # Studio supplies its own dual-screen ARM game. Exclude the separate
    # Godot scene exporter, its runtime, and its optional output formats.
    return path.startswith("notices/") or path in ("Godot-CTR.exe", "Godot-CTR.console.exe", "ctr/makerom.exe")


def check_editor(folder):
    for name in sorted(EDITOR_FILES):
        path = folder / name
        if not path.is_file() or path.is_symlink():
            raise ValueError(f"Missing required editor file {name}")
        if path.suffix in (".tscn", ".gd", ".godot"):
            text = path.read_text(encoding="utf-8")
            if any(token in text for token in ("res://game/", "res://dual_screen/", "preview.tscn", "bellshore_demo")):
                raise ValueError(f"Desktop game reference in {name}")
            normalized = text.lower().replace("_", "").replace("-", "").replace(" ", "")
            if "singlescreen" in normalized or "onescreenmode" in normalized:
                raise ValueError(f"MTE-OR requires both Nintendo 3DS displays in {name}")


def include_bannertool(out, tools):
    out.writestr("MTE-OR/ctr/bannertool.exe", tools.read("windows-x86_64/bannertool.exe"))
    out.write(ROOT / "bannertool.txt", "MTE-OR/notices/bannertool.txt")


def package(pory, godot, tools, output, jar, runtime):
    header = runtime.read_bytes()[:20]
    if header[:6] != b"\x7fELF\x01\x01" or header[18:] != b"\x28\x00":
        raise ValueError("Expected the 32-bit ARM standalone runtime")
    lua = runtime.with_name("mte-lua.exe")
    if not lua.is_file() or lua.read_bytes()[:2] != b"MZ":
        raise ValueError("Build mte-lua.exe alongside mte.elf with make -C misc/ctr/standalone build/mte-lua.exe")
    check_editor(ROOT.parent / "fieldkit")
    with ZipFile(output, "x", ZIP_DEFLATED) as out:
        out.write(runtime, "MTE-OR/ctr/mte.elf")
        out.write(ROOT.parent / "standalone/tools/battler_materials.py", "MTE-OR/tools/battler_materials.py")
        out.write(lua, "MTE-OR/ctr/mte-lua.exe")
        out.write(ROOT.parent / "standalone" / "lua.txt", "MTE-OR/notices/lua.txt")
        include_bannertool(out, tools)
        for name in godot.namelist():
            path = name.removeprefix("Godot-CTR/")
            if editor_dependency(path):
                out.writestr("MTE-OR/" + path, godot.read(name))
        for name in pory.namelist():
            path = name.removeprefix("Porymap3D/")
            data = pory.read(name)
            if path == "app/Porymap3D.cfg":
                data = data.replace(b"ctrmap.CtrmapMainframe", MAIN.encode()).replace(b"-Xmx1024m", b"-Xmx1536m")
            elif path == "app/Porymap3D.jar":
                data = jar
            out.writestr("MTE-OR/MapWorkshop/" + path, data)
        for base, prefix in [(ROOT, "MapWorkshop/source/mapwork"), (ROOT.parent / "fieldkit", "fieldkit")]:
            for f in sorted(base.rglob("*")):
                rel = f.relative_to(base)
                if prefix == "fieldkit" and rel.as_posix() not in EDITOR_FILES:
                    continue
                if not f.is_file() or f.is_symlink() or any(x.startswith(".") for x in rel.parts):
                    continue
                if not (
                    prefix == "fieldkit" and rel.parts[:2] == ("mte", "shell") and f.suffix.lower() in (".ttf", ".png")
                ) and f.suffix.lower() not in (
                    ".gd",
                    ".tscn",
                    ".json",
                    ".cfg",
                    ".godot",
                    ".webp",
                    ".md",
                    ".cmd",
                    ".py",
                    ".java",
                    ".txt",
                ):
                    continue
                if "models" in rel.parts or "build" in rel.parts:
                    continue
                out.write(f, "MTE-OR/" + prefix + "/" + rel.as_posix())
        out.writestr("MTE-OR/Open-MTE-OR.cmd", '@echo off\r\ncall "%~dp0fieldkit\\Open-MTE-OR.cmd"\r\n')
        if "MTE-OR/notices/citro3d.txt" not in out.namelist():
            out.write(ROOT.parent / "standalone" / "citro3d.txt", "MTE-OR/notices/citro3d.txt")
        out.writestr("MTE-OR/START-HERE.md", (ROOT / "README.md").read_bytes())


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("porymap", type=Path)
    args.add_argument("--godot", type=Path)
    args.add_argument("--bannertool", type=Path, default=Path("bannertool.zip"), help="Epicpkmn11 v1.2.2 ZIP")
    args.add_argument("--windows-editor", "--windows", dest="windows", type=Path, help="Windows authoring tools only")
    args.add_argument("--jar", type=Path)
    args.add_argument("--runtime", type=Path, default=ROOT.parent / "standalone/build/mte.elf")
    a = args.parse_args()
    if not (a.jar or a.windows) or bool(a.windows) != bool(a.godot):
        args.error("Supply --jar PATH or both --godot ZIP --windows-editor NEW_ZIP")
    with checked(a.porymap, PORY) as pory, tempfile.TemporaryDirectory() as work:
        jar = compile_jar(pory, Path(work))
        if a.jar:
            a.jar.parent.mkdir(parents=True, exist_ok=True)
            a.jar.write_bytes(jar)
        if a.windows:
            with checked(a.godot, GODOT) as godot, checked(a.bannertool, BANNERTOOL) as tools:
                package(pory, godot, tools, a.windows, jar, a.runtime)


if __name__ == "__main__":
    main()
