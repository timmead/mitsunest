#!/usr/bin/env bash
# Renders every scene in theme/preview/scenes.json with unfr0zen's own theme engine.
# Usage: unfr0zen/render-theme.sh <unfr0zen checkout> [output directory]
# Needs Rust and a C compiler. The checkout is patched for the run, then restored.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
src="$(cd "$1" && pwd)"
mkdir -p "${2:-$here/theme/preview/out}"
out="$(cd "${2:-$here/theme/preview/out}" && pwd)"
patch="$here/test-patches/theme-preview-test.patch"

# The engine resolves require("common:...") beside the theme, so stage the two together.
root="$(mktemp -d)"
trap 'rm -rf "$root"' EXIT
cp -r "$here/theme/minisplit" "$root/minisplit"
cp -r "$src/crates/nestlocal/themes/common" "$root/common"

git -C "$src" apply --check "$patch"
git -C "$src" apply "$patch"
trap 'git -C "$src" apply -R "$patch"; rm -rf "$root"' EXIT
cd "$src"
SCENE_ROOT="$root" SCENE_OUT="$out" SCENE_FILE="$here/theme/preview/scenes.json" \
  cargo test --locked -p nestlocal-theme scene_file -- --ignored
echo "Rendered $(ls "$out"/*.png | wc -l | tr -d ' ') scenes to $out"
