#!/usr/bin/env bash
# Real indicator under a headless compositor, isolated from the host battery.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
scale=${ZZZ_BATTERY_TEST_SCALE:-1}
render=${ZZZ_BATTERY_TEST_RENDER_NODE:-}
if command -v sway >/dev/null; then
    compositor=sway
else
    compositor=weston
    [[ "$scale" == 1 && -z "$render" ]] || { echo "Fractional GPU QA needs Sway." >&2; exit 2; }
fi
work=$(mktemp -d /tmp/zzz-battery.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,state,cache,data,home,run,fixture,project}
chmod 700 "$work/run"
cat > "$work/sway.conf" <<CONF
output HEADLESS-1 resolution 1280x800 scale $scale
seat seat0 fallback true
xwayland disable
CONF
renderArgs=()
if [[ -n "$render" ]]; then
    renderArgs=(--dir /dev/dri --dev-bind "$render" /dev/dri/renderD128 --unsetenv QT_QUICK_BACKEND --unsetenv QSG_RHI_BACKEND --setenv WLR_RENDERER gles2 --setenv WLR_RENDER_DRM_DEVICE /dev/dri/renderD128 --setenv QSG_INFO 1)
else
    renderArgs=(--setenv QT_QUICK_BACKEND software --setenv WLR_RENDERER pixman)
fi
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
    "${renderArgs[@]}" --unsetenv WAYLAND_DISPLAY --unsetenv NIRI_SOCKET --unsetenv SWAYSOCK \
    --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv DISPLAY --setenv WLR_BACKENDS headless --setenv WLR_LIBINPUT_NO_DEVICES 1 \
    --setenv XDG_CURRENT_DESKTOP hyprland --setenv QA_COMPOSITOR "$compositor" -- /bin/bash -c '
        if [[ "$QA_COMPOSITOR" == sway ]]; then
        sway --unsupported-gpu -c /tmp/qa/sway.conf > /tmp/qa/sway.log 2>&1 &
        wp=$!; trap "kill $wp 2>/dev/null || true" EXIT
        for i in $(seq 1 50); do socket=$(find /tmp/qa/run -name "wayland-*" -type s -printf "%f\n"|head -1); [[ -n "$socket" ]] && break; sleep .1; done
        [[ -n "$socket" ]] || { cat /tmp/qa/sway.log; exit 1; }
        export WAYLAND_DISPLAY="$socket"
        else
            weston --backend=headless --renderer=pixman --socket=qa-wayland --width=800 --height=500 --idle-time=0 --no-config --log=/tmp/qa/weston.log &
            wp=$!; trap "kill $wp 2>/dev/null || true" EXIT
            for i in $(seq 1 50); do [ -S /tmp/qa/run/qa-wayland ] && break; sleep .1; done
            [[ -S /tmp/qa/run/qa-wayland ]] || { cat /tmp/qa/weston.log; exit 1; }
            export WAYLAND_DISPLAY=qa-wayland
        fi
        timeout 20s quickshell --no-color -p /tmp/qa/fixture/shell.qml > /tmp/qa/qs.log 2>&1 || true
        grep -E "QA_|ERROR:|TypeError:|ReferenceError:|OpenGL VENDOR|OpenGL renderer|QRhi" /tmp/qa/qs.log | tail -80
        grep -q "QA_PASS_BATTERY 66" /tmp/qa/qs.log
        ! grep -q "QA_FAIL_BATTERY" /tmp/qa/qs.log
    '
if [[ $# -gt 0 ]]; then
    mkdir -p -- "$1"
    cp -- "$work"/battery-*.png "$1/"
fi
