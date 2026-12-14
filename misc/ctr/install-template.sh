#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Install a matching runtime and both host tools beside an editor build.
set -euo pipefail
base="$(cd "$(dirname "$0")" && pwd)"
: "${DEVKITPRO:?Set DEVKITPRO to your devkitPro installation directory}"
target="${1:-$base/../../bin}/ctr"
suffix=""
case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*) suffix=".exe" ;;
esac
rom="${MAKEROM:-$(command -v makerom || true)}"
hb="$DEVKITPRO/tools/bin/3dsxtool$suffix"
if [[ ! -x "$rom" || ! -x "$hb" ]]; then
    echo "Install 3ds-dev and set MAKEROM to the host makerom executable." >&2
    exit 1
fi
make -B -C "$base/runtime" runtime.elf
mkdir -p "$target"
install -m 644 "$base/runtime/game.rsf" "$base/runtime/runtime.elf" "$target/"
install -m 755 "$rom" "$target/makerom$suffix"
install -m 755 "$hb" "$target/3dsxtool$suffix"
printf 'Installed the 3DS export template in %s\n' "$target"
