#!/bin/bash
# Install the bundled static greeter on machines without a ZZZ theme.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
dest=/usr/share/sddm/themes/zzz-sddm-theme
uid=$(id -u)
if (( uid == 0 )); then echo 'Run as your desktop user, without sudo.' >&2; exit 1; fi
if [[ -e "$dest" || -L "$dest" ]]; then echo "Already installed: $dest" >&2; exit 1; fi
command -v sddm-greeter-qt6 >/dev/null
python3 -c 'from PIL import Image'
getent group sddm >/dev/null
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
python3 ../sddm-options.py stage "$stage"
sudo install -d -m 0755 /usr/share/sddm/themes /var/lib/zzz-end4
sudo install -d -m 2750 -o "$uid" -g sddm "/var/lib/zzz-end4/$uid"
sudo install -d -m 0755 -o "$uid" -g "$(id -g)" "/var/lib/zzz-end4/ui-locale-$uid"
sudo mkdir -m 0755 "$dest"
sudo cp -R --no-preserve=ownership "$stage/." "$dest/"
sudo chmod -R a+rX "$dest"
echo 'Installed. To activate, set Current=zzz-sddm-theme in the [Theme] section of SDDM configuration.'
