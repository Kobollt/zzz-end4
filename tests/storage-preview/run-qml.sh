#!/usr/bin/env bash
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
root=$(realpath "$here/../..")
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cp -r "$here/qml-fixture/." "$tmp/"
mkdir "$tmp/actual"
ln -s "$root/modules/ii/launchpad/Storage.qml" "$tmp/actual/Storage.qml"
ln -s "$root/modules/common/widgets/StorageChoiceSurface.qml" "$tmp/qs/modules/common/widgets/StorageChoiceSurface.qml"
ln -s "$root/modules/common/widgets/MenuHeading.qml" "$tmp/qs/modules/common/widgets/MenuHeading.qml"
ln -s "$root/modules/common/widgets/TouchpadScroll.qml" "$tmp/qs/modules/common/widgets/TouchpadScroll.qml"
mkdir -p "$tmp/qs/modules/common/functions"
ln -s "$root/modules/common/functions/WheelIntent.js" "$tmp/qs/modules/common/functions/WheelIntent.js"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QML_IMPORT_PATH="$tmp"
/usr/lib/qt6/bin/qmltestrunner -input "$tmp" -import "$tmp" -v1
