#!/usr/bin/env bash
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d /tmp/zzz-sticky-preview.XXXXXX)
trap 'if [[ -n ${ZZZ_QA_CAPTURE_DIR:-} ]]; then mkdir -p "$ZZZ_QA_CAPTURE_DIR"; cp "$work"/sticky-*.png "$ZZZ_QA_CAPTURE_DIR/" 2>/dev/null || true; cp "$work"/qa-*.log "$ZZZ_QA_CAPTURE_DIR/" 2>/dev/null || true; fi; rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,state,cache,data,home,run,fixture,bin}
chmod 700 "$work/run"
printf '{}\n' > "$work/config/illogical-impulse/config.json"
cat > "$work/synthetic.svg" <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" width="960" height="540"><rect width="960" height="540" fill="#232b24"/><path fill="#a4d396" d="M0 0H620L360 540H0Z"/><circle cx="780" cy="180" r="180" fill="#e6dfc7"/></svg>
SVG
for entry in modules services assets defaults scripts translations panelFamilies Wallpapers; do ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry"; done
for file in "$repo"/*.qml; do [[ ${file##*/} == shell.qml ]] || ln -s "/tmp/qa/project/${file##*/}" "$work/fixture/${file##*/}"; done
cp "$repo/tests/options-scroll/sticky-preview.qml" "$work/fixture/shell.qml"
cp "$repo/tests/niri-overview/mock-niri.py" "$work/bin/niri"; chmod +x "$work/bin/niri"
for dimensions in '1180 864 1.75 hyprland' '960 760 1.5 niri'; do
    read -r width height scale desktop <<< "$dimensions"
    bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$HOME" \
        --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG C.UTF-8 --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data --setenv XDG_RUNTIME_DIR /tmp/qa/run \
        --setenv QT_QPA_PLATFORM wayland --setenv QT_QUICK_BACKEND software --setenv WAYLAND_DISPLAY qa-wayland --setenv QT_SCALE_FACTOR "$scale" --setenv QA_WIDTH "$width" --setenv QA_HEIGHT "$height" --setenv QA_CAPTURE 1 \
        --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv DISPLAY --unsetenv NIRI_SOCKET --unsetenv XDG_SESSION_DESKTOP --setenv XDG_CURRENT_DESKTOP "$desktop" --setenv PATH "/tmp/qa/bin:$PATH" -- /bin/bash -c '
        set -euo pipefail
        weston --backend=headless --renderer=pixman --socket=qa-wayland --width=2400 --height=1800 --idle-time=0 --no-config --log=/tmp/qa/weston.log &
        wp=$!; trap "kill $wp 2>/dev/null || true" EXIT
        for i in $(seq 1 50); do [ -S /tmp/qa/run/qa-wayland ] && break; sleep .1; done
        timeout 35s quickshell --no-color -p /tmp/qa/fixture/shell.qml > "/tmp/qa/qa-$QA_WIDTH.log" 2>&1 || true
        grep -E "QA_|ERROR:|TypeError:|ReferenceError:" "/tmp/qa/qa-$QA_WIDTH.log" | tail -60
        grep -q "QA_PASS_STICKY_PREVIEW" "/tmp/qa/qa-$QA_WIDTH.log"
    '
    rm -f "$work/run/qa-wayland" "$work/run/qa-wayland.lock"
done
