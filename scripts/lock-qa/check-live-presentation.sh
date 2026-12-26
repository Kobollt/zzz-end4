#!/bin/sh
set -eu
here=$(dirname -- "$(readlink -f -- "$0")")
d=$(mktemp -d /tmp/zzz-live-presentation.XXXXXX)
mkdir -m 700 "$d/runtime" "$d/home" "$d/config"
PYTHONDONTWRITEBYTECODE=1 python3 "$here/prepare-live-lock-fixture.py" "$d"
runner=${QMLTESTRUNNER:-/usr/lib/qt6/bin/qmltestrunner}
env HOME="$d/home" XDG_CONFIG_HOME="$d/config" XDG_RUNTIME_DIR="$d/runtime" DBUS_SESSION_BUS_ADDRESS="unix:path=$d/no-session" QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QUICK_CONTROLS_STYLE=Basic "$runner" -input "$d/tst_live.qml" >"$d/software.log" 2>&1 || { cat "$d/software.log"; printf '%s\n' "$d"; exit 1; }
cat "$d/software.log"
printf 'Synthetic actual render: %s\n' "$d"
