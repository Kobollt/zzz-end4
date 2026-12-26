#!/bin/sh
set -eu
here=$(dirname -- "$(readlink -f -- "$0")")
root=$(dirname -- "$(dirname -- "$here")")
d=$(mktemp -d /tmp/zzz-lock-qa.XXXXXX)
mkdir -m 700 "$d/runtime" "$d/home" "$d/config"
mkdir "$d/presentation"
cp "$here/tst_access.qml.in" "$d/tst_access.qml"
for name in AccessFace.qml ClockPlate.qml AccessStrings.js GearMask.js SessionBar.qml; do
    cp "$root/scripts/sddm-presentation/$name" "$d/presentation/"
done
for name in LockMediaCard.qml ManualAccentPicker.qml MediaSelection.js; do
    cp "$root/modules/ii/lock/$name" "$d/presentation/"
done
PYTHONDONTWRITEBYTECODE=1 python3 "$here/prepare_player_fixture.py" "$d/presentation"
ln -s /usr/share/sddm/themes/zzz-sddm-theme/Components "$d/presentation/Components"
cp "$root/assets/icons/equipment.png" "$d/equipment.png"
run_test() {
    env HOME="$d/home" XDG_CONFIG_HOME="$d/config" XDG_RUNTIME_DIR="$d/runtime" \
      DBUS_SESSION_BUS_ADDRESS="unix:path=$d/no-session" QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QUICK_CONTROLS_STYLE=Basic \
      "${QMLTESTRUNNER:-/usr/lib/qt6/bin/qmltestrunner}" "$@"
}
run_test -input "$d/tst_access.qml" > "$d/testrun-sddm.log" 2>&1 || { cat "$d/testrun-sddm.log"; exit 1; }
mkdir "$d/sddm-frames"
for name in en-large ru-small ru-large-solo en-small-solo; do mv "$d/$name.png" "$d/sddm-frames/"; done
cp "$root/assets/icons/equipment.png" "$d/equipment.png"
w="$d/imports/qs/modules/common/widgets"
mkdir -p "$w/shapes"
printf 'module qs.modules.common.widgets\nMaterialShape 1.0 MaterialShape.qml\n' > "$w/qmldir"
printf 'module qs.modules.common.widgets.shapes\nShapeCanvas 1.0 ShapeCanvas.qml\n' > "$w/shapes/qmldir"
cp "$root/modules/common/widgets/MaterialShape.qml" "$w/"
cp "$root/modules/common/widgets/shapes/ShapeCanvas.qml" "$w/shapes/"
for rel in material-shapes.js geometry graphics shapes; do ln -s "$root/modules/common/widgets/shapes/$rel" "$w/shapes/$rel"; done
cmp "$root/modules/ii/lock/ClockPlate.qml" "$d/presentation/ClockPlate.qml"
cp "$root/modules/ii/lock/AccessFace.qml" "$root/modules/ii/lock/GearMask.js" "$d/presentation/"
run_test -import "$d/imports" -input "$d/tst_access.qml" > "$d/testrun-qs.log" 2>&1 || { cat "$d/testrun-qs.log"; exit 1; }
PYTHONDONTWRITEBYTECODE=1 python3 "$here/test_sddm_presentation.py" -v > "$d/python-tests.log" 2>&1
mkdir "$d/full-preview"
PYTHONDONTWRITEBYTECODE=1 python3 "$here/prepare-preview.py" "$d/full-preview"
cp "$here/tst_preview.qml.in" "$d/full-preview/tst_preview.qml"
run_test -input "$d/full-preview/tst_preview.qml" > "$d/testrun-full-preview.log" 2>&1 || { cat "$d/testrun-full-preview.log"; exit 1; }
for log in testrun-sddm.log testrun-qs.log python-tests.log testrun-full-preview.log; do
    echo "$log"; tail -n 4 "$d/$log"
done
printf 'Synthetic screenshots/logs: %s\n' "$d"
