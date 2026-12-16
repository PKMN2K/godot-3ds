"""Stage libctru for the Arm GNU toolchain without modifying a source checkout."""

import argparse
import shutil
import subprocess
import tempfile
from pathlib import Path

REVISION = "0347d0da689131a650edee476022ebc64c6cebba"
UPSTREAM = "https://github.com/devkitPro/libctru.git"
BUILD = Path(__file__).resolve().parent / "build"


def stage(source, target):
    root = source / "libctru" if (source / "libctru").is_dir() else source
    for name in ("include", "source"):
        shutil.copytree(root / name, target / name, ignore=shutil.ignore_patterns("*.o", "*.d"))
    if (root.parent / "README.md").is_file():
        shutil.copyfile(root.parent / "README.md", target / "README.md")

    # Stock newlib uses opaque pointers. libctru operates on the in-place
    # lock words of devkitARM's newlib. Only adjust the staged copy.
    header = target / "include/3ds/synchronization.h"
    content = header.read_text()
    changes = {
        "typedef _LOCK_T LightLock;": "typedef s32 LightLock;",
        "typedef _LOCK_RECURSIVE_T RecursiveLock;":
            "typedef struct { LightLock lock; u32 thread_tag, counter; } RecursiveLock;",
    }
    for old, new in changes.items():
        if content.count(old) != 1:
            raise ValueError(f"Expected unmodified libctru at {REVISION}")
        content = content.replace(old, new)
    header.write_text("// Modified for Arm GNU newlib by dual_runtime/setup.py.\n" + content)
    (target / ".ready").write_text(REVISION + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, help="Use a local checkout of the pinned revision")
    args = parser.parse_args()
    BUILD.mkdir(exist_ok=True)
    dest = BUILD / "libctru"
    if dest.exists():
        raise SystemExit(f"{dest} already exists. Remove that staging directory before reinstalling.")
    with tempfile.TemporaryDirectory(dir=BUILD) as tmp:
        checkout = args.source
        if checkout is None:
            checkout = Path(tmp) / "upstream"
            subprocess.run(["git", "init", "-q", checkout], check=True)
            subprocess.run(["git", "fetch", "--depth=1", UPSTREAM, REVISION], cwd=checkout, check=True)
            subprocess.run(["git", "checkout", "-q", "--detach", REVISION], cwd=checkout, check=True)
        staged = Path(tmp) / "staged"
        stage(checkout, staged)
        staged.rename(dest)
    print(f"libctru is ready in {dest}")


if __name__ == "__main__":
    main()
