#!/usr/bin/env bash
# Renders every scene in preview/scenes.json with unfr0zen's own theme engine.
# Usage: tools/render-theme.sh <unfr0zen checkout> [output directory]
# Needs Rust and a C compiler. The checkout is patched for the run, then restored.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
src="$(cd "$1" && pwd)"
mkdir -p "${2:-$here/preview/out}"
out="$(cd "${2:-$here/preview/out}" && pwd)"
patch="$here/patches/theme-preview-test.patch"
git -C "$src" apply --check "$patch"
git -C "$src" apply "$patch"
trap 'git -C "$src" apply -R "$patch"' EXIT
cd "$src"
SCENE_ROOT="$here/theme" SCENE_OUT="$out" SCENE_FILE="$here/preview/scenes.json" \
  cargo test -p nestlocal-theme scene_file -- --ignored
echo "Rendered $(ls "$out"/*.png | wc -l | tr -d ' ') scenes to $out"
