#!/usr/bin/env bash
# Clones the reference repositories at the commits the plan was checked against.
# Usage: tools/fetch-sources.sh [destination, default ./upstream]
set -euo pipefail
dest="${1:-upstream}"
mkdir -p "$dest"
get() {
  local name=$1 url=$2 commit=$3
  if [ -e "$dest/$name" ]; then
    echo "$name: already there, left alone"
    return
  fi
  git clone --quiet --filter=blob:none "$url" "$dest/$name"
  git -C "$dest/$name" checkout --quiet "$commit"
  echo "$name: $commit"
}
get unfr0zen https://github.com/unfr0zen/unfr0zen 2b62d5e43c2d5d7dacd7793a8fa5d554d829307c
get homeassistant-unfr0zen https://github.com/unfr0zen/homeassistant-unfr0zen 811469d9b69ac7eb0590710142b4134b1ec6b297
get muart https://github.com/muart-group/esphome-components 5a1c7a20a9486fb1d91ea1877faa19ce35740af4
get esphome https://github.com/esphome/esphome 6b24b5fc046b69b70cf89b9a981c78cfb0e5eb1f
get esp-protocols https://github.com/espressif/esp-protocols f1806890de68fe1c4d30434d00be1e8514c6ca3d
get nest-home-assistant https://github.com/Moinster/Nest-Home-Assistant e84f4f202399c4ad1ba7cb4d03b6afee330091d2
