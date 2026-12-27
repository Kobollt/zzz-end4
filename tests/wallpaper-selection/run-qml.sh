#!/usr/bin/env bash
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
root=$(realpath "$here/../..")
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/services" "$tmp/tests/wallpaper-selection"
ln -s "$root/services/WallpaperSelectionState.qml" "$tmp/services/WallpaperSelectionState.qml"
cp "$here/tst_wallpaperSelection.qml" "$tmp/tests/wallpaper-selection/"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
/usr/lib/qt6/bin/qmltestrunner -input "$tmp/tests/wallpaper-selection" -v1
