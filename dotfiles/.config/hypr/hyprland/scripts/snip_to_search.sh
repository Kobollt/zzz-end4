#!/usr/bin/env bash
set -euo pipefail
region=$(slurp) || exit 0
image=$(mktemp --suffix=.png)
trap 'rm -f -- "$image"' EXIT
grim -g "$region" "$image"
kdialog --yesno "Upload this screenshot to uguu.se and open it in Google Lens?" || exit 0
url=$(curl -fsS -F "files[]=@$image" https://uguu.se/upload | jq -er '.files[0].url | @uri')
xdg-open "https://lens.google.com/uploadbyurl?url=$url"
