#!/usr/bin/env bash
# Actual panel content entrypoints, synthetic data and separate compositor.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d /tmp/zzz-panel-perf.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,state,cache,data,home,run,fixture,project}
chmod 700 "$work/run"
mkdir -p "$work/home/Pictures/Wallpapers" "$work/cache/quickshell/notifications"
python3 - "$work" <<'PYDATA'
from pathlib import Path
from PIL import Image,ImageDraw
import json,sys,time
root=Path(sys.argv[1])
for i in range(24):
    im=Image.new("RGB",(1920,1080),(25+i*4,55+i*3,98+i*2))
    draw=ImageDraw.Draw(im);draw.ellipse((250,200,1250,900),fill=(160,65+i*4,72))
    im.save(root/"home/Pictures/Wallpapers"/f"fixture-{i:02}.png")
records=[dict(notificationId=i+1, appName=f"Synthetic app {i%24}",appIcon="",summary="Synthetic notification",body=f"Fixture notification {i}",image="",time=int(time.time()*1000),urgency="normal") for i in range(120)]
(root/"cache/quickshell/notifications/notifications.json").write_text(json.dumps(records))
PYDATA
printf '{}\n' > "$work/config/illogical-impulse/config.json"
for entry in modules services assets defaults scripts translations panelFamilies Wallpapers; do
    ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry"
done
for file in "$repo"/*.qml; do
    [[ ${file##*/} == shell.qml ]] || ln -s "/tmp/qa/project/${file##*/}" "$work/fixture/${file##*/}"
done
cp "$repo/tests/panel-performance/fixture.qml" "$work/fixture/shell.qml"
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
    --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$HOME" \
    --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG C.UTF-8 \
    --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state \
    --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data \
    --setenv XDG_RUNTIME_DIR /tmp/qa/run --setenv QT_QPA_PLATFORM wayland \
    --setenv QT_QUICK_BACKEND software --setenv WAYLAND_DISPLAY qa-wayland \
    --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv DISPLAY \
    --setenv XDG_CURRENT_DESKTOP hyprland -- /bin/bash -c '
        weston --backend=headless --renderer=pixman --socket=qa-wayland --width=1280 --height=800 --idle-time=0 --no-config --log=/tmp/qa/weston.log &
        wp=$!; trap "kill $wp 2>/dev/null || true" EXIT
        for i in $(seq 1 50); do [ -S /tmp/qa/run/qa-wayland ] && break; sleep .1; done
        quickshell --no-color -p /tmp/qa/fixture/shell.qml > /tmp/qa/qs.log 2>&1 &
        qp=$!
        (sleep 28; kill "$qp" 2>/dev/null || true) & timeoutPid=$!
        peak=0; workers=0
        while kill -0 "$qp" 2>/dev/null; do
            rss=$(awk "/VmRSS:/ {print \$2}" /proc/"$qp"/status 2>/dev/null || echo 0)
            n=$(ps -C magick -o pid= | wc -l)
            [[ ${rss:-0} -gt $peak ]] && peak=$rss
            [[ $n -gt $workers ]] && workers=$n
            sleep .1
        done
        wait "$qp" || true; kill "$timeoutPid" 2>/dev/null || true
        echo "QA_RESOURCE_PEAK rss_kib=$peak magick_workers=$workers" | tee /tmp/qa/resource.txt
        grep -E "QA_|ERROR:|TypeError:|ReferenceError:" /tmp/qa/qs.log | tail -80
        grep -q "QA_PASS_PANEL_PERFORMANCE" /tmp/qa/qs.log
    '

if [[ $# -gt 0 ]]; then mkdir -p "$1"; cp "$work"/*.png "$work/qs.log" "$1/"; fi
