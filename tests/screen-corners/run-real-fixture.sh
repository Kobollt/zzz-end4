#!/usr/bin/env bash
# Real ScreenCorners and configuration binding on an isolated Wayland server.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d /tmp/zzz-real-corners.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,state,cache,data,home,run,fixture,project}
chmod 700 "$work/run"
printf '%s\n' '{"appearance":{"fakeScreenRounding":0},"sidebar":{"cornerOpen":{"enable":true,"bottom":false,"clickless":false,"clicklessCornerEnd":true,"valueScroll":false}}}' > "$work/config/illogical-impulse/config.json"
for entry in modules services assets defaults scripts translations panelFamilies Wallpapers; do
    ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry"
done
for file in "$repo"/*.qml; do
    [[ ${file##*/} == shell.qml ]] || ln -s "/tmp/qa/project/${file##*/}" "$work/fixture/${file##*/}"
done
cp "$repo/tests/screen-corners/integration.qml" "$work/fixture/shell.qml"
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
    --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$HOME" \
    --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG C.UTF-8 \
    --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state \
    --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data \
    --setenv XDG_RUNTIME_DIR /tmp/qa/run --setenv QT_QPA_PLATFORM wayland \
    --setenv QT_QUICK_BACKEND software --setenv WAYLAND_DISPLAY qa-wayland \
    --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv DISPLAY \
    --setenv XDG_CURRENT_DESKTOP hyprland -- /bin/bash -c '
        weston --backend=headless --renderer=pixman --socket=qa-wayland --width=1280 --height=800 --idle-time=0 --no-config --log=/tmp/qa/weston.log &
        wp=$!; trap "kill $wp 2>/dev/null || true" EXIT
        for i in $(seq 1 50); do [ -S /tmp/qa/run/qa-wayland ] && break; sleep .1; done
        timeout 15s quickshell --no-color -p /tmp/qa/fixture/shell.qml > /tmp/qa/qs.log 2>&1 || true
        if ! grep -q "QA_PASS_REAL_SCREEN_CORNERS" /tmp/qa/qs.log; then cat /tmp/qa/qs.log; exit 1; fi
        grep -E "QA_|ERROR:|TypeError:|ReferenceError:" /tmp/qa/qs.log | tail -80
    '
