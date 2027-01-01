#!/usr/bin/env bash
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
backend=${1:?niri or hyprland}; out=$(realpath -m "${2:?output}"); mkdir -p "$out"
if [[ ${SPOTLIGHT_QA_INTERNAL:-0} != 1 ]]; then
 root=$(mktemp -d /tmp/znqa.XXXXXX); trap 'rm -rf -- "$root"' EXIT
 mkdir -m700 "$root"/{home,run,config,data,cache,state,fixture}; mkdir "$root/config/illogical-impulse"; echo '{}' > "$root/config/illogical-impulse/config.json"
 for entry in modules services assets defaults scripts translations panelFamilies Wallpapers;do ln -s "$repo/$entry" "$root/fixture/$entry";done
 for f in "$repo"/*.qml;do [[ ${f##*/} == shell.qml ]]|| ln -s "$f" "$root/fixture/${f##*/}";done
 cp "$repo/tests/spotlight-customization/entrypoint.qml" "$root/fixture/shell.qml"
 python3 - "$root/data/wall.png" <<'PY'
from PIL import Image,ImageDraw
import sys
im=Image.new('RGB',(1280,800),'#8030a0');ImageDraw.Draw(im).rectangle((640,0,1279,799),fill='#2aaa88');im.save(sys.argv[1])
PY
 env -i PATH=/usr/local/bin:/usr/bin:/bin LANG=C.UTF-8 HOME="$root/home" XDG_CONFIG_HOME="$root/config" XDG_RUNTIME_DIR="$root/run" XDG_DATA_HOME="$root/data" XDG_DATA_DIRS=/usr/share XDG_STATE_HOME="$root/state" XDG_CACHE_HOME="$root/cache" DBUS_SYSTEM_BUS_ADDRESS="unix:path=$root/no-system-bus" PULSE_SERVER="unix:$root/no-pulse" XDG_CURRENT_DESKTOP="$backend" QT_QPA_PLATFORM=wayland QA_WALLPAPER="$root/data/wall.png" QA_OUTPUT="$out" QA_POINTER="${QA_POINTER:-}" NIRI_TEST_BIN="${NIRI_TEST_BIN:-}" SPOTLIGHT_QA_INTERNAL=1 ZENLESS_NESTED_INTERNAL=1 QA_ROOT="$root" timeout 100s dbus-run-session -- bash "$0" "$backend" "$out"
 exit
fi
[[ "$XDG_RUNTIME_DIR" == /tmp/znqa.*/run && -O "$XDG_RUNTIME_DIR" ]]
p= c= a= b=; trap 'for x in "$a" "$b" "$c" "$p";do [[ -z "$x" ]]||kill "$x" 2>/dev/null||true;done;wait 2>/dev/null||true' EXIT
if [[ "$backend" == niri ]];then
 : "${NIRI_TEST_BIN:?}"
 cat > "$XDG_CONFIG_HOME/niri.kdl" <<'KDL'
layout { gaps 8; }
hotkey-overlay { skip-at-startup; }
gestures { hot-corners { off; }; }
screenshot-path null
KDL
 weston --backend=headless --renderer=gl --socket=qa-parent --width=1280 --height=800 --shell=kiosk-shell.so --idle-time=0 --fake-seat --debug --no-config --log="$out/parent.log" & p=$!
else
 cat > "$XDG_CONFIG_HOME/hyprland.lua" <<'LUA'
hl.config({animations={enabled=false}, misc={disable_hyprland_logo=true,disable_splash_rendering=true}, xwayland={enabled=false}})
hl.monitor({output="",mode="preferred",position="auto",scale=1})
LUA
 kwin_wayland --virtual --width 1280 --height 800 --socket qa-parent --no-lockscreen --no-kactivities --no-global-shortcuts > "$out/parent.log" 2>&1 & p=$!
fi
for ((i=0;i<100;i++)); do [[ -S "$XDG_RUNTIME_DIR/qa-parent" ]]&&break; kill -0 "$p";sleep .1;done
export WAYLAND_DISPLAY=qa-parent
if [[ "$backend" == niri ]];then
 "$NIRI_TEST_BIN" --config "$XDG_CONFIG_HOME/niri.kdl" > "$out/compositor.log" 2>&1 & c=$!
 for ((i=0;i<200;i++));do sock=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'niri.*.sock' -print -quit);[[ -n "$sock" ]]&&break;kill -0 "$c";sleep .1;done
 export NIRI_SOCKET="$sock"; export PATH="$(dirname "$NIRI_TEST_BIN"):$PATH"
 focus(){ "$NIRI_TEST_BIN" msg action focus-workspace "$1"; }
 windows(){ "$NIRI_TEST_BIN" msg -j windows; }
else
 Hyprland --config "$XDG_CONFIG_HOME/hyprland.lua" > "$out/compositor.log" 2>&1 & c=$!
 for ((i=0;i<200;i++));do sock=$(find "$XDG_RUNTIME_DIR" -maxdepth 3 -type s -name '.socket.sock' -print -quit);[[ -n "$sock" ]]&&break;kill -0 "$c";sleep .1;done
 export HYPRLAND_INSTANCE_SIGNATURE=$(basename "$(dirname "$sock")")
 focus(){ hyprctl dispatch "hl.dsp.focus({workspace=$1})"; }
 windows(){ hyprctl -j clients; }
fi
for ((i=0;i<100;i++));do child=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'wayland-*' -printf '%f\n'|head -1);[[ -n "$child" ]]&&break;kill -0 "$c";sleep .1;done
export WAYLAND_DISPLAY="$child"
foot --app-id=qa.mission.one --title=MISSION-ONE /usr/bin/sleep 80 > "$out/window1.log" 2>&1 & a=$!
for ((i=0;i<100;i++));do windows|jq -e 'any(.[];.title=="MISSION-ONE")' >/dev/null&&break;sleep .1;done
focus 2
foot --app-id=qa.mission.two --title=MISSION-TWO /usr/bin/sleep 80 > "$out/window2.log" 2>&1 & b=$!
for ((i=0;i<100;i++));do windows|jq -e 'any(.[];.title=="MISSION-TWO")' >/dev/null&&break;sleep .1;done
quickshell --no-color -p "$QA_ROOT/fixture/shell.qml" > "$out/qs.log" 2>&1 || true
grep -E 'SPOTLIGHT_|TypeError|ReferenceError|Error' "$out/qs.log" | tail -40
grep -q 'SPOTLIGHT_PASS' "$out/qs.log"
