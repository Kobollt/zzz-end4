#!/usr/bin/env bash
# Real Cheatsheet + local IPC on isolated Weston; no host settings touched.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d /tmp/zzz-niri-cheatsheet.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,config/niri,state,cache,data,home,run,fixture,project,bin}
chmod 700 "$work/run"
printf '{}\n' > "$work/config/illogical-impulse/config.json"
cat > "$work/config/niri/config.kdl" <<'KDL'
include "binds.kdl"
binds { Mod+Slash { spawn "qs" "-c" "zzz-end4" "ipc" "call" "cheatsheet" "toggle"; }; }
KDL
cat > "$work/config/niri/binds.kdl" <<'KDL'
binds {
    Mod+A { spawn "/home/qa/.config/niri/scripts/zzz-keybind.py" "scratchpad"; }
    Mod+Return { spawn "kitty"; }
    Mod+2 { focus-workspace 2; }
}
KDL
for entry in modules services assets defaults scripts translations panelFamilies Wallpapers; do
    ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry"
done
for file in "$repo"/*.qml; do
    [[ ${file##*/} == shell.qml ]] || ln -s "/tmp/qa/project/${file##*/}" "$work/fixture/${file##*/}"
done
cp "$repo/tests/niri-cheatsheet/entrypoint.qml" "$work/fixture/shell.qml"
cp "$repo/tests/dock-visibility/mock-niri.py" "$work/bin/niri"
chmod +x "$work/bin/niri"
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
    --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$HOME" \
    --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG C.UTF-8 \
    --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state \
    --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data \
    --setenv XDG_RUNTIME_DIR /tmp/qa/run --setenv QT_QPA_PLATFORM wayland \
    --setenv QT_QUICK_BACKEND software --setenv WAYLAND_DISPLAY qa-wayland \
    --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv DISPLAY \
    --unsetenv XDG_SESSION_DESKTOP --unsetenv NIRI_SOCKET --setenv XDG_CURRENT_DESKTOP niri --setenv PATH "/tmp/qa/bin:$PATH" -- /bin/bash -c '
        weston --backend=headless --renderer=pixman --socket=qa-wayland --width=1280 --height=800 --idle-time=0 --no-config --log=/tmp/qa/weston.log &
        wp=$!; trap "kill $wp 2>/dev/null || true" EXIT
        for i in $(seq 1 50); do [ -S /tmp/qa/run/qa-wayland ] && break; sleep .1; done
        timeout 40s quickshell --no-color -p /tmp/qa/fixture/shell.qml > /tmp/qa/qs.log 2>&1 || true
        grep -E "QA_|ERROR:|TypeError:|ReferenceError:" /tmp/qa/qs.log | tail -80
        grep -q "QA_PASS_NIRI_CHEATSHEET" /tmp/qa/qs.log
    '
