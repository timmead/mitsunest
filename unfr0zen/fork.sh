#!/usr/bin/env bash
# Turns the patch series in unfr0zen/patches into a working checkout, and back.
#
#   unfr0zen/fork.sh checkout [dir]   clone upstream at the pinned commit, apply the series
#   unfr0zen/fork.sh export   [dir]   rewrite the series from the commits on top of the pin
#
# dir defaults to upstream/unfr0zen-fork, which git ignores.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
{ read -r url; read -r pin; } < "$here/UPSTREAM"
action="${1:-}"
dir="${2:-$here/../upstream/unfr0zen-fork}"
shopt -s nullglob

case "$action" in
  checkout)
    if [ -e "$dir" ]; then
      echo "$dir already exists; export or remove it first" >&2
      exit 1
    fi
    git clone --quiet --filter=blob:none --no-checkout "$url" "$dir"
    git -C "$dir" checkout --quiet -b mitsunest "$pin"
    patches=("$here"/patches/*.patch)
    if [ ${#patches[@]} -gt 0 ]; then
      git -C "$dir" am --3way "${patches[@]}"
    fi
    echo "unfr0zen ${pin:0:7} + ${#patches[@]} patches in $dir"
    ;;
  export)
    if [ -n "$(git -C "$dir" status --porcelain)" ]; then
      echo "$dir has uncommitted changes; commit them first" >&2
      exit 1
    fi
    git -C "$dir" merge-base --is-ancestor "$pin" HEAD || {
      echo "$dir is not based on the pin ${pin:0:7}; update UPSTREAM to match" >&2
      exit 1
    }
    # Build the new series aside, so a failure leaves the old one in place.
    new="$(mktemp -d)"
    trap 'rm -rf "$new"' EXIT
    git -C "$dir" format-patch --quiet --zero-commit --no-signature --no-numbered \
      --output-directory "$new" "$pin..HEAD"
    rm -f "$here"/patches/*.patch
    patches=("$new"/*.patch)
    if [ ${#patches[@]} -gt 0 ]; then
      cp "${patches[@]}" "$here/patches/"
    fi
    echo "Exported ${#patches[@]} patches"
    ;;
  *)
    sed -n '2,7s/^# \{0,1\}//p' "${BASH_SOURCE[0]}" >&2
    exit 2
    ;;
esac
