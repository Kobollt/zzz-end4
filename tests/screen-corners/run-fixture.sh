#!/usr/bin/env bash
set -eu
work=$(mktemp -d /tmp/zzz-corners.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir -m 700 "$work/runtime"
env -i HOME="$work" PATH="$PATH" XDG_RUNTIME_DIR="$work/runtime" \
    QT_QUICK_BACKEND=software QT_QPA_PLATFORM=offscreen \
    /usr/lib/qt6/bin/qmltestrunner -input "$(dirname "$0")/tst_ScreenCorners.qml" -o -,txt
