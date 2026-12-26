#!/usr/bin/env bash
set -eu
env -i HOME="$HOME" PATH="$PATH" QT_QUICK_BACKEND=software QT_QPA_PLATFORM=offscreen \
    /usr/lib/qt6/bin/qmltestrunner -input "$(dirname "$0")/tst_Frame.qml" -o -,txt
