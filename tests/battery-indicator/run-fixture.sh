#!/usr/bin/env bash
# Real indicator under a headless compositor, isolated from the host battery.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d /tmp/zzz-battery.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,state,cache,data,home,run,fixture,project}
chmod 700 "$work/run"
printf '{}\n' > "$work/config/illogical-impulse/config.json"
for entry in modules services assets defaults scripts translations panelFamilies Wallpapers; do
    ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry"
done
for file in "$repo"/*.qml; do
    [[ ${file##*/} == shell.qml ]] || ln -s "/tmp/qa/project/${file##*/}" "$work/fixture/${file##*/}"
done
cp "$repo/tests/battery-indicator/fixture.qml" "$work/fixture/shell.qml"
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
    --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$HOME" \
    --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG C.UTF-8 \
    --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state \
    --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data \
    --setenv XDG_RUNTIME_DIR /tmp/qa/run --setenv QT_QPA_PLATFORM wayland \
    --setenv QT_QUICK_BACKEND software --setenv WAYLAND_DISPLAY qa-wayland \
    --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv DISPLAY \
    --setenv XDG_CURRENT_DESKTOP hyprland -- /bin/bash -c '
        weston --backend=headless --renderer=pixman --socket=qa-wayland --width=800 --height=500 --idle-time=0 --no-config --log=/tmp/qa/weston.log &
        wp=$!; trap "kill $wp 2>/dev/null || true" EXIT
        for i in $(seq 1 50); do [ -S /tmp/qa/run/qa-wayland ] && break; sleep .1; done
        timeout 20s quickshell --no-color -p /tmp/qa/fixture/shell.qml > /tmp/qa/qs.log 2>&1 || true
        grep -E "QA_|ERROR:|TypeError:|ReferenceError:" /tmp/qa/qs.log | tail -80
        grep -q "QA_PASS_BATTERY 66" /tmp/qa/qs.log
        ! grep -q "QA_FAIL_BATTERY" /tmp/qa/qs.log
    '
if [[ $# -gt 0 ]]; then
    mkdir -p -- "$1"
    cp -- "$work"/battery-*.png "$1/"
fi
