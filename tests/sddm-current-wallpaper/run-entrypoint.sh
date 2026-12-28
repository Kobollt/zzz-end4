#!/usr/bin/env bash
# Real SDDM Options under isolated Wayland; no host settings touched.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d /tmp/zzz-sddm-current.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,config/niri,state,cache,data,home,run,fixture,project,bin}
chmod 700 "$work/run"
printf "" > "$work/state/actions"
printf '{}\n' > "$work/config/illogical-impulse/config.json"
for entry in modules services assets defaults scripts translations panelFamilies Wallpapers; do
    ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry"
done
for file in "$repo"/*.qml; do
    [[ ${file##*/} == shell.qml ]] || ln -s "/tmp/qa/project/${file##*/}" "$work/fixture/${file##*/}"
done
cp "$repo/tests/sddm-current-wallpaper/entrypoint.qml" "$work/fixture/shell.qml"
cp "$repo/tests/niri-overview/mock-niri.py" "$work/bin/niri"
chmod +x "$work/bin/niri"
mkdir -p "$work/installed/Backgrounds"
python3 - "$work" <<'PYIMG'
from PIL import Image
from pathlib import Path
import sys
p=Path(sys.argv[1])
for name,color in [("current.png","#226699"),("next.png","#992266"),("lock.png","#446633"),("installed/Backgrounds/laying.png","#555555")]:
    Image.new("RGB",(320,180),color).save(p/name)
(p/"installed/Main.qml").write_text("// synthetic installed theme\n")
(p/"installed/Login.ini").write_text("[General]\nfollow=0\nbackground=0\n")
PYIMG
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
    --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --ro-bind "$work/installed" /usr/share/sddm/themes/zzz-sddm-theme --tmpfs "$HOME" \
    --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG C.UTF-8 \
    --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state \
    --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data \
    --setenv XDG_RUNTIME_DIR /tmp/qa/run --setenv QT_QPA_PLATFORM wayland \
    --setenv QT_QUICK_BACKEND software --setenv WAYLAND_DISPLAY qa-wayland \
    --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv DISPLAY \
    --unsetenv XDG_SESSION_DESKTOP --unsetenv NIRI_SOCKET --setenv XDG_CURRENT_DESKTOP niri --setenv PATH "/tmp/qa/bin:$PATH" -- /bin/bash -c '
        if command -v weston >/dev/null; then
            weston --backend=headless --renderer=pixman --socket=qa-wayland --width=1280 --height=800 --idle-time=0 --no-config --log=/tmp/qa/compositor.log &
            wp=$!
            for i in $(seq 1 50); do [ -S /tmp/qa/run/qa-wayland ] && break; sleep .1; done
        elif command -v sway >/dev/null; then
            printf "output HEADLESS-1 resolution 1280x800\nxwayland disable\n" >/tmp/qa/sway.conf
            env -u WAYLAND_DISPLAY WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 sway --config /tmp/qa/sway.conf >/tmp/qa/compositor.log 2>&1 &
            wp=$!
            for i in $(seq 1 50); do
                socket=$(find /tmp/qa/run -maxdepth 1 -name "wayland-*" -type s -print -quit)
                if [ -n "$socket" ]; then export WAYLAND_DISPLAY=${socket##*/}; break; fi
                sleep .1
            done
        else
            echo "No isolated Wayland compositor (Weston/Sway) installed" >&2; exit 1
        fi
        trap "kill $wp 2>/dev/null || true" EXIT
        test -S "/tmp/qa/run/$WAYLAND_DISPLAY" || { cat /tmp/qa/compositor.log; exit 1; }
        timeout 40s quickshell --no-color -p /tmp/qa/fixture/shell.qml > /tmp/qa/qs.log 2>&1 || true
        grep -E "QA_|ERROR:|TypeError:|ReferenceError:" /tmp/qa/qs.log | tail -80
        grep -q "QA_PASS_SDDM_CURRENT 6" /tmp/qa/qs.log
    '
if [[ $# -gt 0 ]]; then mkdir -p -- "$1"; cp -- "$work/current-wallpaper.png" "$1/"; fi
