#!/usr/bin/env bash
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
: "${QA_POINTER:?set native QA pointer}"
out=$(realpath -m "${1:?output directory}");mkdir -p "$out"
if [[ ${ZZZ_TRAY_MULTI_INTERNAL:-0} != 1 ]]; then
 root=$(mktemp -d /tmp/znqa.XXXXXX);trap 'rm -rf -- "$root"' EXIT
 mkdir -m700 "$root"/{home,run,config,data,cache,state,fixture};mkdir "$root/config/illogical-impulse"
 cat > "$root/config/illogical-impulse/config.json" <<'JSON'
{"bar":{"cornerStyle":4,"frameThickness":10,"screenList":[],"bottom":false,"vertical":false,"autoHide":{"enable":false},"layouts":{"leftLayout":[],"middleLayout":["clockWidget"],"rightLayout":["sysTray"]}},"tray":{"invertPinnedItems":true,"pinnedItems":[],"filterPassive":false}}
JSON
 for entry in modules services assets defaults scripts translations panelFamilies Wallpapers;do ln -s "$repo/$entry" "$root/fixture/$entry";done
 for f in "$repo"/*.qml;do [[ ${f##*/} == shell.qml ]]||ln -s "$f" "$root/fixture/${f##*/}";done
 cp "$repo/tests/tray-multimonitor/entrypoint.qml" "$root/fixture/shell.qml"
 env -i PATH=/usr/local/bin:/usr/bin:/bin LANG=C.UTF-8 HOME="$root/home" XDG_CONFIG_HOME="$root/config" XDG_RUNTIME_DIR="$root/run" XDG_DATA_HOME="$root/data" XDG_CACHE_HOME="$root/cache" XDG_STATE_HOME="$root/state" DBUS_SYSTEM_BUS_ADDRESS="unix:path=$root/no-system-bus" PULSE_SERVER="unix:path=$root/no-pulse" XDG_CURRENT_DESKTOP=hyprland QT_QPA_PLATFORM=wayland QA_POINTER="$QA_POINTER" ZZZ_TRAY_MULTI_INTERNAL=1 ZENLESS_NESTED_INTERNAL=1 QA_ROOT="$root" timeout 75s dbus-run-session -- bash "$0" "$out"
 exit
fi
[[ "$XDG_RUNTIME_DIR" == /tmp/znqa.*/run && -O "$XDG_RUNTIME_DIR" ]]
p= c= s=;trap 'for x in "$s" "$c" "$p";do [[ -z "$x" ]]||kill "$x" 2>/dev/null||true;done;wait 2>/dev/null||true' EXIT
cat > "$XDG_CONFIG_HOME/hyprland.lua" <<'LUA'
hl.config({animations={enabled=false}, misc={disable_hyprland_logo=true,disable_splash_rendering=true}, xwayland={enabled=false}})
hl.monitor({output="", mode="preferred", position="auto", scale=1})
LUA
kwin_wayland --virtual --width 960 --height 600 --output-count 2 --socket qa-parent --no-lockscreen --no-kactivities --no-global-shortcuts > "$out/parent.log" 2>&1 & p=$!
for ((i=0;i<100;i++));do [[ -S "$XDG_RUNTIME_DIR/qa-parent" ]]&&break;kill -0 "$p";sleep .1;done
WAYLAND_DISPLAY=qa-parent Hyprland --config "$XDG_CONFIG_HOME/hyprland.lua" > "$out/compositor.log" 2>&1 & c=$!
for ((i=0;i<150;i++));do sock=$(find "$XDG_RUNTIME_DIR" -maxdepth 3 -type s -name '.socket.sock' -print -quit);[[ -n "$sock" ]]&&break;kill -0 "$c";sleep .1;done
export HYPRLAND_INSTANCE_SIGNATURE=$(basename "$(dirname "$sock")")
for ((i=0;i<100;i++));do child=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'wayland-*' -printf '%f\n'|head -1);[[ -n "$child" ]]&&break;kill -0 "$c";sleep .1;done
export WAYLAND_DISPLAY="$child"
for ((i=0;i<100;i++));do hyprctl -j monitors > "$out/monitors.json" && jq -e 'length>=1' "$out/monitors.json" >/dev/null&&break;sleep .1;done
if [[ $(jq length "$out/monitors.json") == 1 ]]; then
  hyprctl output create headless QA2 > "$out/create-output.log" 2>&1 || true
fi
for ((i=0;i<100;i++));do hyprctl -j monitors > "$out/monitors.json" && jq -e 'length==2' "$out/monitors.json" >/dev/null&&break;sleep .1;done
jq -e 'length==2' "$out/monitors.json"
python3 "$repo/tests/tray-clickaway/mock-sni.py" > "$out/sni.log" 2>&1 & s=$!
quickshell --no-color -p "$QA_ROOT/fixture/shell.qml" > "$out/qs.log" 2>&1 || true
grep -E 'TRAY_MULTI|TRAY_POINTER|TypeError|ReferenceError' "$out/qs.log" | tail -30
grep -q 'TRAY_MULTI_PASS' "$out/qs.log";[[ $(grep -c QA_SNI_ACTIVATE "$out/sni.log") == 2 ]];echo TRAY_MULTI_ACTIVATION_PASS
