#!/usr/bin/env bash
# Real ZZZ region selector + crop through an isolated native Niri, no user clipboard.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
niri_bin=$(realpath "${1:-$(command -v niri)}")
work=$(mktemp -d /tmp/zzz-region-qa.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,state,cache,data,home,run,fixture,project,bin}
chmod 700 "$work/run"
printf '{}\n' > "$work/config/illogical-impulse/config.json"
for entry in modules services assets defaults scripts translations panelFamilies Wallpapers; do
    ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry"
done
for file in "$repo"/*.qml; do
    [[ ${file##*/} == shell.qml ]] || ln -s "/tmp/qa/project/${file##*/}" "$work/fixture/${file##*/}"
done
cp "$repo/tests/niri-region/entrypoint.qml" "$work/fixture/shell.qml"
cp "$niri_bin" "$work/bin/niri"
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
 --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$HOME" \
 --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG C.UTF-8 \
 --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state \
 --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data \
 --setenv XDG_RUNTIME_DIR /tmp/qa/run --setenv QT_QPA_PLATFORM wayland \
 --setenv QT_QUICK_BACKEND software --unsetenv WAYLAND_DISPLAY \
 --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv DISPLAY \
 --unsetenv XDG_SESSION_DESKTOP --unsetenv NIRI_SOCKET --setenv XDG_CURRENT_DESKTOP niri \
 --setenv PATH "/tmp/qa/bin:$PATH" -- /bin/bash -c '
 set -eu
 printf "output HEADLESS-1 resolution 1280x720\nxwayland disable\n" >/tmp/qa/sway.conf
 env WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 sway --config /tmp/qa/sway.conf >/tmp/qa/sway.log 2>&1 & sp=$!
 trap "kill ${np:-99999999} ${qp:-99999999} ${fp:-99999999} $sp 2>/dev/null || true" EXIT
 for i in $(seq 1 50); do [ -S /tmp/qa/run/wayland-1 ] && break; sleep .1; done
 printf "layout { background-color \"#123456\"; }\nhotkey-overlay { skip-at-startup; }\nbinds { }\n" >/tmp/qa/niri.kdl
 env WAYLAND_DISPLAY=wayland-1 LIBGL_ALWAYS_SOFTWARE=1 niri -c /tmp/qa/niri.kdl >/tmp/qa/niri.log 2>&1 & np=$!
 for i in $(seq 1 50); do [ -S /tmp/qa/run/wayland-2 ] && break; sleep .1; done
 export WAYLAND_DISPLAY=wayland-2
 export NIRI_SOCKET=$(find /tmp/qa/run -name "niri.*.sock" -print -quit)
 test -S "$NIRI_SOCKET"
 printf "[main]\nfont=monospace:size=12\n[colors-dark]\nbackground=ff00ff\nforeground=000000\n" >/tmp/qa/foot.conf
 foot --config /tmp/qa/foot.conf --app-id region-synthetic sh -c "printf synthetic; sleep 40" >/tmp/qa/foot.log 2>&1 & fp=$!
 qs -p /tmp/qa/fixture/shell.qml >/tmp/qa/qs.log 2>&1 & qp=$!
 for i in $(seq 1 60); do grep -q QA_REGION_READY /tmp/qa/qs.log && break; sleep .2; done
 grep QA_REGION_READY /tmp/qa/qs.log
 qs -p /tmp/qa/fixture/shell.qml ipc call region screenshot
 for i in $(seq 1 30); do screenshot=$(find /tmp/quickshell/media/screenshot -name "image-winit-*.png" -print -quit 2>/dev/null||true); [[ -n "$screenshot" ]] && test -s "$screenshot" && break; sleep .1; done
 test -s "$screenshot"
 cp "$screenshot" /tmp/qa/synthetic-full.png
 for i in $(seq 1 60); do grep -q QA_REGION_PASS /tmp/qa/qs.log && break; sleep .2; done
 grep -E "QA_REGION|QA_COPY|TypeError|ReferenceError|ERROR" /tmp/qa/qs.log | tail -25
 grep -q QA_REGION_PASS /tmp/qa/qs.log
 wl-paste --type image/png > /tmp/qa/synthetic-crop.png
 identify /tmp/qa/synthetic-{full,crop}.png
 test "$(identify -format "%wx%h" /tmp/qa/synthetic-crop.png)" = "100x80"
 '
