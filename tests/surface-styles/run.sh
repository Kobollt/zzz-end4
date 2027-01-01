#!/bin/bash
# Real compositor in a disposable runtime, Quickshell in a private HOME and mount/network namespace.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
backend=${1:-niri}; : "${QA_OUTPUT:?}"; mkdir -p "$QA_OUTPUT"; QA_OUTPUT=$(realpath "$QA_OUTPUT")
[[ "$backend" = niri || "$backend" = hyprland ]]
work=$(mktemp -d /tmp/zm.XXXXXX)
wp= compositor= shellpid=
cleanup(){ for child in "$shellpid" "$compositor" "$wp";do [[ -z "$child" ]]||kill "$child" 2>/dev/null||true;done;wait 2>/dev/null||true;rm -rf -- "$work"; }
trap cleanup EXIT
mkdir -p "$work"/{home/Pictures/Wallpapers,config/illogical-impulse,state,cache,data,run,fixture,bin}; chmod 700 "$work/run"
printf '%s\n' '{"appearance":{"wallpaperTheming":{"enableAppsAndShell":false},"palette":{"type":"scheme-tonal-spot"},"transparency":{"enable":false}}}' > "$work/config/illogical-impulse/config.json"
python3 - "$work" <<'PY'
from pathlib import Path
from PIL import Image,ImageDraw
import sys
r=Path(sys.argv[1]);
for i in range(24):
 im=Image.new('RGB',(1920,1080),(25+i*4,55+i*3,98+i*2));ImageDraw.Draw(im).ellipse((250,200,1250,900),fill=(160,65+i*4,72));im.save(r/'home/Pictures/Wallpapers'/f'fixture-{i:02}.png')
PY
for entry in modules services assets defaults scripts translations panelFamilies Wallpapers;do ln -s "/tmp/project/$entry" "$work/fixture/$entry";done
for file in "$repo"/*.qml;do [[ ${file##*/} == shell.qml ]]||ln -s "/tmp/project/${file##*/}" "$work/fixture/${file##*/}";done
cp "$repo/tests/surface-styles/entrypoint.qml" "$work/fixture/shell.qml"
export HOME="$work/home" XDG_CONFIG_HOME="$work/config" XDG_STATE_HOME="$work/state" XDG_CACHE_HOME="$work/cache" XDG_DATA_HOME="$work/data" XDG_RUNTIME_DIR="$work/run" XDG_CURRENT_DESKTOP="$backend"
unset WAYLAND_DISPLAY DISPLAY DBUS_SESSION_BUS_ADDRESS HYPRLAND_INSTANCE_SIGNATURE NIRI_SOCKET XDG_SESSION_DESKTOP
if [[ "$backend" == niri ]];then
 : "${NIRI_TEST_BIN:?Provide verified isolated Niri executable}"
 cat > "$work/niri.kdl" <<'KDL'
layout { gaps 8; }
hotkey-overlay { skip-at-startup; }
gestures { hot-corners { off; }; }
screenshot-path null
output "winit" { scale 1.75; }
blur {
    passes 3
    offset 2
    noise 0.0
}
layer-rule {
    match namespace="^quickshell:(settings|launchpad)$"
    background-effect { blur true; xray false; }
}
KDL
 weston --backend=headless --renderer=gl --socket=qa-parent --width=2560 --height=1664 --shell=kiosk-shell.so --idle-time=0 --fake-seat --debug --no-config --log="$QA_OUTPUT/weston.log" & wp=$!
 for i in {1..100};do [[ -S "$XDG_RUNTIME_DIR/qa-parent" ]]&&break;kill -0 "$wp";sleep .1;done
 export WAYLAND_DISPLAY=qa-parent
 "$NIRI_TEST_BIN" --config "$work/niri.kdl" > "$QA_OUTPUT/compositor.log" 2>&1 & compositor=$!
 for i in {1..200};do NIRI_SOCKET=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'niri.*.sock' -print -quit);[[ -n "$NIRI_SOCKET" ]]&&break;kill -0 "$compositor";sleep .1;done
 export NIRI_SOCKET; test -S "$NIRI_SOCKET"
 # The PC can run Niri via QEMU; do not bind the real home into the shell
 # sandbox just to execute the matching CLI. Proxy only genuine read-only IPC.
 cp "$repo/tests/menu-overlay-qa/niri-readonly.py" "$work/bin/niri";chmod +x "$work/bin/niri"
 export PATH="$work/bin:$PATH"
else
 cat > "$work/hyprland.lua" <<'LUA'
hl.config({animations={enabled=true}, misc={disable_hyprland_logo=true,disable_splash_rendering=true,disable_watchdog_warning=true}, xwayland={enabled=false}, decoration={blur={enabled=true,size=2,passes=3}}})
hl.monitor({output = "", mode = "preferred", position = "auto", scale = 1.6})
hl.layer_rule({match={namespace="^quickshell:(settings|launchpad)$"}, blur=true, ignore_alpha=0.02, xray=false})
LUA
 kwin_wayland --virtual --width 1920 --height 1080 --socket qa-parent --no-lockscreen --no-kactivities --no-global-shortcuts > "$QA_OUTPUT/kwin.log" 2>&1 & wp=$!
 for i in {1..100};do [[ -S "$XDG_RUNTIME_DIR/qa-parent" ]]&&break;kill -0 "$wp";sleep .1;done
 export WAYLAND_DISPLAY=qa-parent
 Hyprland --verify-config --config "$work/hyprland.lua" > "$QA_OUTPUT/config.log" 2>&1
 env -u XDG_CURRENT_DESKTOP Hyprland --config "$work/hyprland.lua" > "$QA_OUTPUT/compositor.log" 2>&1 & compositor=$!
 for i in {1..200};do sock=$(find "$XDG_RUNTIME_DIR" -maxdepth 3 -type s -name '.socket.sock' -print -quit);[[ -n "$sock" ]]&&break;kill -0 "$compositor";sleep .1;done
 export HYPRLAND_INSTANCE_SIGNATURE=$(basename "$(dirname "$sock")");test -S "$sock"
fi
for i in {1..200};do socket=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'wayland-*' -printf '%f\n'|head -1);[[ -n "$socket" ]]&&break;kill -0 "$compositor";sleep .1;done
export WAYLAND_DISPLAY="$socket";test -S "$XDG_RUNTIME_DIR/$socket"
# Do not expose the real home, runtime bus, session or filesystem writes to QS.
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev --tmpfs /home --tmpfs /run/user --tmpfs /tmp --bind "$work" "$work" --ro-bind "$repo" /tmp/project --setenv USER qa --setenv QT_QPA_PLATFORM wayland --setenv QT_QUICK_BACKEND software --setenv ZZZ_REDUCE_MOTION 1 --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv DISPLAY -- timeout 130s quickshell --no-color -p "$work/fixture/shell.qml" > "$QA_OUTPUT/qs.log" 2>&1 & shellpid=$!
for theme in frosted zzz-native liquid; do
  for stage in options more storage sidebar; do
    tag="$theme-$stage"
    for ((i=0;i<500;i++)); do grep -q "QA_CAPTURE $tag" "$QA_OUTPUT/qs.log" && break; kill -0 "$shellpid" 2>/dev/null || { tail -80 "$QA_OUTPUT/qs.log"; exit 1; }; sleep .1; done
    grep -q "QA_CAPTURE $tag" "$QA_OUTPUT/qs.log"
    grim "$QA_OUTPUT/$tag.png"
  done
done
for tag in liquid-light frosted-light zzz-native-light; do
    for ((i=0;i<500;i++)); do grep -q "QA_CAPTURE $tag" "$QA_OUTPUT/qs.log" && break; kill -0 "$shellpid" 2>/dev/null || { tail -80 "$QA_OUTPUT/qs.log"; exit 1; }; sleep .1; done
    grep -q "QA_CAPTURE $tag" "$QA_OUTPUT/qs.log"
    grim "$QA_OUTPUT/$tag.png"
done
wait "$shellpid"; shellpid=
grep -E 'QA_|TypeError|ReferenceError|Cannot assign|is not a type' "$QA_OUTPUT/qs.log"|tail -65
grep -q QA_PASS_SURFACE_STYLES "$QA_OUTPUT/qs.log"
cp "$work/config/illogical-impulse/config.json" "$QA_OUTPUT/fixture-config.json"
