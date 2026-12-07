#!/usr/bin/env bash
# Builds the desktop (Linux) version of a #bravofoxtrot game and runs it.
# Usage: ./build_desktop.sh [--game game|survivors] [--release] [--no-run] [--define NAME=VALUE]...
#   --game game (default)  Don't Quote Me On That -> build/desktop
#   --game survivors       Bloom Survivors       -> build/desktop-survivors
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
odin="$root/tools/odin/odin"
game=game

release=0
run=1
defines=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --release) release=1 ;;
        --no-run) run=0 ;;
        --define) defines+=("-define:$2"); shift ;;
        --game) game="$2"; shift ;;
        *) echo "unknown option: $1" >&2; exit 1 ;;
    esac
    shift
done

if [[ ! -x "$odin" ]]; then
    echo "Odin not found at $odin (see README: Setting up the toolchain)" >&2
    exit 1
fi

case "$game" in
    game) out="$root/build/desktop"; exe=bravofoxtrot ;;
    survivors) out="$root/build/desktop-survivors"; exe=bloomsurvivors ;;
    *) echo "unknown game: $game (expected game or survivors)" >&2; exit 1 ;;
esac

mkdir -p "$out"
flags=("-collection:slate=$root/slate/src")
if [[ $release -eq 1 ]]; then flags+=(-o:speed); else flags+=(-debug); fi

"$odin" build "$root/$game" "-out:$out/$exe" "${flags[@]}" "${defines[@]}"

# Lua and raylib are linked statically on Linux, so only the content folder ships alongside
rm -rf "$out/content"
cp -r "$root/$game/content" "$out/content"
echo "Built $out/$exe"

if [[ $run -eq 1 ]]; then
    cd "$out" && "./$exe"
fi
