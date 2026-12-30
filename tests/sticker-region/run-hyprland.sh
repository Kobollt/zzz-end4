#!/usr/bin/env bash
# Real fractional Hyprland window snap; compositor sits in private host runtime,
# QML client, screenshot /tmp, user data and clipboard remain sandboxed.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
if [[ ${ZZZ_STICKER_HYPR_OUTER:-0} != 1 ]];then
 : "${QA_POINTER:?Set isolated native qa-pointer test executable}"
 : "${QA_OUTPUT:=$repo/qa/sticker-region-hyprland}"
 mkdir -p "$QA_OUTPUT";QA_OUTPUT=$(realpath "$QA_OUTPUT")
 work=$(mktemp -d /tmp/zh.XXXXXX);trap 'cp -a "$work"/*.log "$work"/*.png "$work"/*.json "$QA_OUTPUT" 2>/dev/null||true;rm -rf -- "$work"' EXIT
 mkdir -p "$work"/{config/illogical-impulse,state,cache,data,home,run,fixture,bin,saved};chmod 700 "$work/run";printf '{}\n' > "$work/config/illogical-impulse/config.json"
 for entry in modules services assets defaults scripts translations panelFamilies Wallpapers;do ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry";done
 for file in "$repo"/*.qml;do [[ ${file##*/} == shell.qml ]]||ln -s "/tmp/qa/project/${file##*/}" "$work/fixture/${file##*/}";done
 cp "$repo/tests/sticker-region/entrypoint.qml" "$work/fixture/shell.qml";cp "$QA_POINTER" "$work/bin/qa-pointer"
 env -i PATH=/usr/local/bin:/usr/bin:/bin LANG=C.UTF-8 GIO_USE_VFS=local GSETTINGS_BACKEND=memory HOME="$work/home" XDG_CONFIG_HOME="$work/config" XDG_DATA_HOME="$work/data" XDG_CACHE_HOME="$work/cache" XDG_STATE_HOME="$work/state" XDG_RUNTIME_DIR="$work/run" DBUS_SYSTEM_BUS_ADDRESS="unix:path=$work/no-system-bus" PULSE_SERVER="unix:path=$work/no-pulse" ZZZ_STICKER_HYPR_OUTER=1 QA_WORK="$work" QA_REPO="$repo" QA_HOST_HOME="$HOME" timeout 150s dbus-run-session -- bash "$0"
 exit
fi
work="$QA_WORK";repo="$QA_REPO";[[ "$XDG_RUNTIME_DIR" == /tmp/zh.*/run && -O "$XDG_RUNTIME_DIR" ]];ulimit -c 0
kwin_wayland --virtual --width 1280 --height 960 --socket qa-parent --no-lockscreen --no-kactivities --no-global-shortcuts >"$work/parent.log" 2>&1 & wp=$!
trap 'kill "${cp:-99999999}" "$wp" 2>/dev/null||true;wait 2>/dev/null||true' EXIT
for i in $(seq 1 100);do [[ -S "$XDG_RUNTIME_DIR/qa-parent" ]]&&break;kill -0 "$wp";sleep .1;done
cat > "$work/hyprland.lua" <<'LUA'
hl.config({animations={enabled=false}, misc={disable_hyprland_logo=true,disable_splash_rendering=true}, xwayland={enabled=false}})
hl.monitor({output="", mode="preferred", position="0x0", scale=1.25})
LUA
WAYLAND_DISPLAY=qa-parent Hyprland --config "$work/hyprland.lua" >"$work/compositor.log" 2>&1 & cp=$!
for i in $(seq 1 200);do sock=$(find "$XDG_RUNTIME_DIR" -maxdepth 3 -type s -name '.socket.sock' -print -quit);[[ -n "$sock" ]]&&break;kill -0 "$cp";sleep .1;done
sig=$(basename "$(dirname "$sock")")
for i in $(seq 1 200);do display=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'wayland-*' -printf '%f\n'|head -1);[[ -n "$display" ]]&&break;kill -0 "$cp";sleep .1;done
test -S "$sock";test -S "$XDG_RUNTIME_DIR/$display";echo "QA_HYPR_READY $display"
# Same private Wayland and Hypr IPC socket in a separate filesystem namespace.
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$QA_HOST_HOME" \
 --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG C.UTF-8 --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data --setenv XDG_RUNTIME_DIR /tmp/znqa.sticker/run --setenv QT_QPA_PLATFORM wayland --setenv QT_QUICK_BACKEND software --setenv WAYLAND_DISPLAY "$display" --setenv HYPRLAND_INSTANCE_SIGNATURE "$sig" --unsetenv DISPLAY --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv NIRI_SOCKET --unsetenv XDG_SESSION_DESKTOP --setenv XDG_CURRENT_DESKTOP hyprland --setenv ZENLESS_NESTED_INTERNAL 1 --setenv PATH "/tmp/qa/bin:/usr/bin:/bin" -- /bin/bash -c '
 set -euo pipefail;ln -s /tmp/qa /tmp/znqa.sticker;ulimit -c 0
 trap "kill ${qp:-99999999} ${fp:-99999999} 2>/dev/null||true" EXIT
 for i in $(seq 1 100);do hyprctl -j monitors >/tmp/qa/outputs.json&&jq -e "length>0" /tmp/qa/outputs.json >/dev/null&&break;sleep .1;done
 read -r W H < <(jq -r ".[0] | \"\((.width/.scale)|round) \((.height/.scale)|round)\"" /tmp/qa/outputs.json)
 printf "[main]\nfont=monospace:size=12\n[colors-dark]\nbackground=273845\nforeground=e8efe7\n" > /tmp/qa/foot.conf
 foot --config /tmp/qa/foot.conf --app-id region-synthetic sh -c "printf QA; sleep 130" >/tmp/qa/foot.log 2>&1 & fp=$!
 for i in $(seq 1 100);do hyprctl -j clients >/tmp/qa/clients.json&&jq -e "any(.[];.class==\"region-synthetic\")" /tmp/qa/clients.json >/dev/null&&break;sleep .1;done
 qs -p /tmp/qa/fixture/shell.qml >/tmp/qa/qs.log 2>&1 & qp=$!
 for i in $(seq 1 100);do grep -q QA_STICKER_READY /tmp/qa/qs.log&&break;kill -0 "$qp";sleep .2;done
 grep QA_STICKER_READY /tmp/qa/qs.log;sleep 1
 printf hypr-sticker-sentinel|wl-copy --type text/plain
 qs -p /tmp/qa/fixture/shell.qml ipc call region screenshot
 for i in $(seq 1 100);do source=$(find /tmp/quickshell/media/screenshot -name "image-*.png" -print -quit 2>/dev/null||true);[[ -n "$source" ]]&&[[ -s "$source" ]]&&break;sleep .1;done
 test -s "$source";cp "$source" /tmp/qa/synthetic-full.png
 for i in $(seq 1 100);do hyprctl -j layers|jq -e "any(..|objects;.namespace?==\"quickshell:regionSelector\")" >/dev/null&&break;sleep .1;done
 sleep 1
 # Actual WLR window target (not a synthetic guessed snap rectangle).
 read -r x y < <(jq -r ".[]|select(.class==\"region-synthetic\")|\"\((.at[0]+.size[0]/2)|round) \((.at[1]+.size[1]/2)|round)\"" /tmp/qa/clients.json)
 qa-pointer 10 10 "$W" "$H" move;sleep .2;grim /tmp/qa/selector.png
 qa-pointer "$x" "$y" "$W" "$H" move;sleep .25;grim /tmp/qa/selector-snap.png
 qa-pointer 10 10 "$W" "$H" move;sleep .1
 qa-pointer "$x" "$y" "$W" "$H" left
 for i in $(seq 1 100);do preview=$(find "$XDG_RUNTIME_DIR/" -path "*/zzz-sticker-*/preview-0.png" -print -quit);[[ -n "$preview" ]]&&break;sleep .15;done
 test -s "$preview"||{ cat /tmp/qa/qs.log;exit 1; };test "$(wl-paste --type text/plain)" = hypr-sticker-sentinel
 cp "$preview" /tmp/qa/selection.png;sleep .4;grim /tmp/qa/editor-snap.png
 python3 -c "from PIL import Image,ImageChops;import json,math;im=Image.open(\"/tmp/qa/synthetic-full.png\").convert(\"RGB\");crop=Image.open(\"/tmp/qa/selection.png\").convert(\"RGB\");m=json.load(open(\"/tmp/qa/outputs.json\"))[0];c=next(a for a in json.load(open(\"/tmp/qa/clients.json\")) if a[\"class\"]==\"region-synthetic\"); sw,sh=round(m[\"width\"]/m[\"scale\"]),round(m[\"height\"]/m[\"scale\"]);rw,rh=c[\"size\"][0]+10,c[\"size\"][1]+10;x=max(0,min(c[\"at\"][0]-5,sw-rw));y=max(0,min(c[\"at\"][1]-5,sh-rh));rw=min(rw,sw-x);rh=min(rh,sh-y);r=lambda v:math.floor(v+.5);box=(r(x*im.width/sw),r(y*im.height/sh),r((x+rw)*im.width/sw),r((y+rh)*im.height/sh));expected=im.crop(box);print(\"actual window crop\",crop.size,\"expected\",expected.size,\"scale\",m[\"scale\"]);assert crop.size==expected.size and ImageChops.difference(crop,expected).getbbox() is None"
 # Real fractional resize handle. Original snap is padded to 16,16..1008,560
 # for the private 1024x576 output; shrink it and ensure pixel rounding.
 qa-pointer 16 16 "$W" "$H" drag 100 80
 for i in $(seq 1 100);do resized=$(find "$XDG_RUNTIME_DIR/" -path "*/zzz-sticker-*/preview-1.png" -print -quit);[[ -n "$resized" ]]&&break;sleep .1;done
 test -s "$resized";cp "$resized" /tmp/qa/resized.png
 python3 -c "from PIL import Image,ImageChops;im=Image.open(\"/tmp/qa/synthetic-full.png\").convert(\"RGB\");out=Image.open(\"/tmp/qa/resized.png\").convert(\"RGB\");expected=im.crop((125,100,1260,700));assert out.size==expected.size and ImageChops.difference(out,expected).getbbox() is None,(out.size,expected.size);print(\"QA_STICKER_HYPR_RESIZE_PASS\",out.size)"
 qa-pointer 300 80 "$W" "$H" drag 320 90
 for i in $(seq 1 100);do moved=$(find "$XDG_RUNTIME_DIR/" -path "*/zzz-sticker-*/preview-2.png" -print -quit);[[ -n "$moved" ]]&&break;sleep .1;done
 test -s "$moved";cp "$moved" /tmp/qa/moved.png
 python3 -c "from PIL import Image,ImageChops;im=Image.open(\"/tmp/qa/synthetic-full.png\").convert(\"RGB\");out=Image.open(\"/tmp/qa/moved.png\").convert(\"RGB\");expected=im.crop((145,113,1280,713));assert out.size==expected.size and ImageChops.difference(out,expected).getbbox() is None,(out.size,expected.size);print(\"QA_STICKER_HYPR_MOVE_CLAMP_PASS\",out.size)"
 sleep .3;grim /tmp/qa/editor-reshaped.png
 wtype -M ctrl -k c -m ctrl
 for i in $(seq 1 100);do wl-paste --type image/png >/tmp/qa/copied.png 2>/dev/null&&[[ -s /tmp/qa/copied.png ]]&&break;sleep .1;done
 test -s /tmp/qa/copied.png;cmp /tmp/qa/moved.png /tmp/qa/copied.png
 wtype -k Escape;sleep .8
 hyprctl -j layers|jq -e "all(..|objects;.namespace?!=\"quickshell:regionSelector\")" >/dev/null
 echo QML_STICKER_HYPR_PASS actual fractional window snap, exact physical pixels, no implicit copy, Ctrl+C and close
 '
