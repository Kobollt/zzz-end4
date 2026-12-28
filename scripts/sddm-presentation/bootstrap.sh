#!/usr/bin/env bash
# Install if absent, preserve existing greeter assets, and select the ZZZ theme.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
dest=/usr/share/sddm/themes/zzz-sddm-theme
uid=$(id -u)
if (( uid == 0 )); then echo 'Run as your desktop user, without sudo.' >&2; exit 1; fi
command -v sddm-greeter-qt6 >/dev/null || { echo 'Install SDDM with bash install.sh first.' >&2; exit 1; }
python3 -c 'from PIL import Image'
getent group sddm >/dev/null
if [[ -L "$dest" ]]; then echo "Refusing a linked theme: $dest" >&2; exit 1; fi
if [[ ! -e "$dest" ]]; then
    stage=$(mktemp -d)
    trap 'rm -rf -- "$stage"' EXIT
    python3 ../sddm-options.py stage "$stage"
    # Do not expose a half-copied theme to the greeter.
    temp=$(sudo mktemp -d /usr/share/sddm/themes/.zzz-install.XXXXXXXX)
    sudo cp -R --no-preserve=ownership "$stage/." "$temp/"
    sudo chmod -R a+rX "$temp"
    sudo mv -T --no-clobber "$temp" "$dest"
fi
for file in Main.qml metadata.desktop Backgrounds/laying.png Components/Commons/MaterialShape.qml Assets/icons/equipment.png; do
    if [[ ! -s "$dest/$file" ]]; then echo "Incomplete theme, missing $dest/$file" >&2; exit 1; fi
done
python3 ../sddm-options.py upgrade-intro
sudo install -d -m 0755 /var/lib/zzz-end4
sudo install -d -m 2750 -o "$uid" -g sddm "/var/lib/zzz-end4/$uid"
sudo install -d -m 0755 -o "$uid" -g "$(id -g)" "/var/lib/zzz-end4/ui-locale-$uid"
if [[ ${1:-} != --preserve-selection ]]; then
    python3 ../sddm-options.py select-theme
    echo 'Selected zzz-sddm-theme. The current session was not restarted.'
fi
