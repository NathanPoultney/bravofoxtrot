#!/usr/bin/env bash
# Builds the desktop (Linux) version of #bravofoxtrot into build/desktop and runs it.
# Usage: ./build_desktop.sh [--release] [--no-run] [--define NAME=VALUE]...
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
odin="$root/tools/odin/odin"
out="$root/build/desktop"

release=0
run=1
defines=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --release) release=1 ;;
        --no-run) run=0 ;;
        --define) defines+=("-define:$2"); shift ;;
        *) echo "unknown option: $1" >&2; exit 1 ;;
    esac
    shift
done

if [[ ! -x "$odin" ]]; then
    echo "Odin not found at $odin (see README: Setting up the toolchain)" >&2
    exit 1
fi

mkdir -p "$out"
flags=("-collection:slate=$root/slate/src")
if [[ $release -eq 1 ]]; then flags+=(-o:speed); else flags+=(-debug); fi

"$odin" build "$root/game" "-out:$out/bravofoxtrot" "${flags[@]}" "${defines[@]}"

# Lua and raylib are linked statically on Linux, so only the content folder ships alongside
rm -rf "$out/content"
cp -r "$root/game/content" "$out/content"
echo "Built $out/bravofoxtrot"

if [[ $run -eq 1 ]]; then
    cd "$out" && ./bravofoxtrot
fi
