#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
dest="$(mktemp -d)"
trap 'rm -rf "$dest"' EXIT
for test in reader texture; do
    "${CXX:-g++}" -std=c++17 -Wall -Wextra ${CXXFLAGS:-} "$test.cpp" -o "$dest/$test"
done
"$dest/reader" ../sample/sunstone.bch wide.bch
"$dest/texture" texture0.bch texture12.bch texture13.bch
"${CC:-cc}" -std=c11 -Wall -Wextra ${CFLAGS:-} motion.c -lm -o "$dest/motion"
"$dest/motion"
