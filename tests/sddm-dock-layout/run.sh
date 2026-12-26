#!/bin/sh
set -eu
here=$(dirname -- "$(readlink -f -- "$0")")
root=$(dirname -- "$(dirname -- "$here")")
presentation="$root/scripts/sddm-presentation"
installed=/usr/share/sddm/themes/zzz-sddm-theme
work=$(mktemp -d "${TMPDIR:-/tmp}/zzz-sddm-dock-layout.XXXXXX")
trap 'rm -rf -- "$work"' EXIT HUP INT TERM
mkdir "$work/theme"
for f in "$installed"/*; do
  case "${f##*/}" in Main.qml|AccessFace.qml|SessionBar.qml|ClockPlate.qml|AccessStrings.js|GearMask.js|Login.ini) ;; *) ln -s "$f" "$work/theme/${f##*/}";; esac
done
for f in AccessFace.qml SessionBar.qml ClockPlate.qml AccessStrings.js GearMask.js; do
  ln -s "$presentation/$f" "$work/theme/$f"
done
sed -e 's@"file:///var/lib/zzz-end4/ui-locale-1001/locale.ini"@Qt.resolvedUrl("test-locale.ini")@' \
    -e 's@"file:///var/lib/zzz-end4/1001/session.ini"@Qt.resolvedUrl("test-session.ini")@' \
    "$presentation/Main.qml" > "$work/theme/Main.qml"
printf '[General]\nvideo=0\nphoto=0\nfollow=0\nlanguage=en\n' > "$work/theme/Login.ini"
cp "$here/tst_layout.qml" "$work/tst_layout.qml"
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache" /usr/lib/qt6/bin/qmltestrunner -input "$work/tst_layout.qml"
