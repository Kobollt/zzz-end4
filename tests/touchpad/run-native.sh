#!/usr/bin/env bash
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/zzz-touchpad-native.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
# Build the isolated fixture against the installed Qt, not a mock QML signal.
g++ -std=c++17 -fPIC -no-pie "$here/native_wheel.cpp" -o "$work/native-wheel" \
    $(pkg-config --cflags --libs Qt6Quick Qt6Gui Qt6Qml Qt6Test)
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software "$work/native-wheel" "$here/native_fixture.qml"
