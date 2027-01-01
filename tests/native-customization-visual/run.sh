#!/usr/bin/env bash
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d /tmp/zzz-native-visual.XXXXXX)
trap 'if [[ -n ${QA_OUTPUT:-} ]]; then mkdir -p "$QA_OUTPUT"; cp -f "$work"/*.log "$work/visual.png" "$QA_OUTPUT/" 2>/dev/null || true; fi; rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,state,cache,data/applications,home,run,fixture,project}
chmod 700 "$work/run"; printf '{}\n' > "$work/config/illogical-impulse/config.json"
cat > "$work/data/applications/qa-synthetic.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Synthetic App
Exec=/usr/bin/true
Icon=/tmp/qa/app.png
DESKTOP
python3 - "$work" <<'PY'
from pathlib import Path
from PIL import Image,ImageDraw
import sys
p=Path(sys.argv[1]); im=Image.new('RGBA',(80,80),(220,44,90,255)); d=ImageDraw.Draw(im); d.ellipse((25,16,55,47),fill=(255,220,210,255)); im.save(p/'avatar.png'); im=Image.new('RGBA',(64,64),(30,155,128,255));d=ImageDraw.Draw(im);d.rectangle((20,20,44,44), fill=(240,240,240,255));im.save(p/'app.png')
PY
for entry in modules services assets defaults scripts translations panelFamilies Wallpapers; do ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry"; done
for file in "$repo"/*.qml; do [[ ${file##*/} == shell.qml ]] || ln -s "/tmp/qa/project/${file##*/}" "$work/fixture/${file##*/}"; done
cp "$repo/tests/native-customization-visual/entrypoint.qml" "$work/fixture/shell.qml"
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
 --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$HOME" \
 --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG C.UTF-8 --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data --setenv XDG_RUNTIME_DIR /tmp/qa/run \
 --setenv QSG_RENDER_LOOP basic --setenv QT_QPA_PLATFORM wayland --setenv LIBGL_ALWAYS_SOFTWARE 1 \
 --unsetenv QT_QUICK_BACKEND --unsetenv QSG_RHI_BACKEND --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv DISPLAY --unsetenv XDG_SESSION_DESKTOP --unsetenv NIRI_SOCKET --unsetenv WAYLAND_DISPLAY --setenv XDG_CURRENT_DESKTOP hyprland -- dbus-run-session -- /bin/bash -c '
 set -euo pipefail
 weston --backend=headless --renderer=gl --socket=qa-wayland --width=1280 --height=800 --idle-time=0 --no-config --log=/tmp/qa/weston.log & compositor=$!; trap "kill $compositor 2>/dev/null || true" EXIT
 for i in $(seq 1 50); do [[ -S "$XDG_RUNTIME_DIR/qa-wayland" ]] && break; kill -0 "$compositor"; sleep .1; done
 export WAYLAND_DISPLAY=qa-wayland
 timeout 28s quickshell --no-color -p /tmp/qa/fixture/shell.qml >/tmp/qa/qs.log 2>&1 || { cat /tmp/qa/qs.log; exit 1; }
 grep -E "QA_|ERROR:|TypeError:|ReferenceError:" /tmp/qa/qs.log | tail -60
 grep -q "QA_PASS_NATIVE_VISUALS" /tmp/qa/qs.log; test -s /tmp/qa/visual.png
 '
