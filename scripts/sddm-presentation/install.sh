#!/bin/sh
set -eu
root=$(dirname -- "$(readlink -f -- "$0")")
dest=/usr/share/sddm/themes/zzz-sddm-theme
for name in Main.qml AccessFace.qml SessionBar.qml GearMask.js AccessStrings.js ClockPlate.qml; do
    test -f "$root/$name"
done
test -d "$dest"
# Do not overwrite another edit made after this reviewed snapshot.
while read -r expected name; do
    if ! cmp -s "$root/$name" "$dest/$name"; then
        actual=$(sha256sum "$dest/$name" | cut -d' ' -f1)
        if [ "$actual" != "$expected" ]; then
            echo "SDDM presentation changed since review; stop and recheck." >&2
            exit 1
        fi
    fi
done < "$root/before.sha256"
for name in GearMask.js ClockPlate.qml; do
    if [ -e "$dest/$name" ] && ! cmp -s "$root/$name" "$dest/$name"; then
        echo "Existing presentation asset differs; stop and recheck." >&2
        exit 1
    fi
done
# Only this user's locale code (not the private background cache) becomes
# publicly readable by the display-manager process. Do not chmod the old dir.
uid=$(id -u)
gid=$(id -g)
locale_dir="/var/lib/zzz-end4/ui-locale-$uid"
if ! grep -Fq "file://$locale_dir/locale.ini" "$root/Main.qml"; then
    echo "Presentation is for a different configured user; stop and recheck." >&2
    exit 1
fi
# Read just the selected UI language field; never print config contents.
cfg="${XDG_CONFIG_HOME:-$HOME/.config}/illogical-impulse/config.json"
selected=auto
if [ -f "$cfg" ]; then
    selected=$(jq -er '.language.ui // "auto"' "$cfg")
fi
if [ -e "$locale_dir" ] || [ -L "$locale_dir" ]; then
    test ! -L "$locale_dir" && test -d "$locale_dir" &&
        test "$(stat -c '%u:%a' "$locale_dir")" = "$uid:755" ||
        { echo "Existing UI locale path has unexpected owner/type/mode." >&2; exit 1; }
else
    sudo /usr/bin/install -d -m 0755 -o "$uid" -g "$gid" -- "$locale_dir"
fi
PYTHONDONTWRITEBYTECODE=1 python3 "$root/../sddm-options.py" seed-locale "$selected"
# This changes only the presentation, with the existing installed theme's owner/mode.
# Do not install PAM, change SDDM configuration, or restart the display manager.
sudo /usr/bin/install -m 0644 -o root -g root -- \
    "$root/Main.qml" "$root/AccessFace.qml" "$root/SessionBar.qml" "$root/GearMask.js" "$root/AccessStrings.js" "$root/ClockPlate.qml" "$dest/"
for name in Main.qml AccessFace.qml SessionBar.qml GearMask.js AccessStrings.js ClockPlate.qml; do
    cmp "$root/$name" "$dest/$name"
done
printf 'SDDM presentation updated. No session restart.\n'
