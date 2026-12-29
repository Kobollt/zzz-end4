#!/usr/bin/env bash
# Real OSD QML + brightness IPC and mocked hardware/audio. Never use live backlight or PipeWire.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d /tmp/zzz-osd.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,state,cache,data,home,run,fixture,project,bin}
chmod 700 "$work/run"
printf '{}\n' > "$work/config/illogical-impulse/config.json"
printf '210\n' > "$work/state/brightness"
scale=${ZZZ_OSD_TEST_SCALE:-1}
[[ $scale =~ ^[0-9]+([.][0-9]+)?$ ]]
render=${ZZZ_OSD_TEST_RENDER_NODE:-}
use_gpu=0
device_args=()
backend_args=(--setenv QT_QUICK_BACKEND software)
if [[ -n "$render" ]]; then
    test -c "$render"
    use_gpu=1
    device_args=(--dir /dev/dri --dev-bind "$render" /dev/dri/renderD128)
    backend_args=(--unsetenv QT_QUICK_BACKEND --unsetenv QSG_RHI_BACKEND --setenv QSG_INFO 1)
fi
use_palette=0
if [[ $# -ge 2 ]]; then cp -- "$2" "$work/palette.json"; use_palette=1; fi
for entry in modules assets defaults scripts translations panelFamilies Wallpapers; do
    ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry"
done
cp -a "$repo/services" "$work/fixture/services"
cp "$repo/tests/osd/Audio.qml" "$work/fixture/services/Audio.qml"
for f in "$repo"/*.qml; do [[ ${f##*/} == shell.qml ]] || ln -s "/tmp/qa/project/${f##*/}" "$work/fixture/${f##*/}"; done
cp "$repo/tests/osd/fixture.qml" "$work/fixture/shell.qml"
cat > "$work/bin/brightnessctl" <<'MOCK'
#!/bin/sh
case "$*" in
 '--class backlight get') cat /tmp/qa/state/brightness;;
 '--class backlight max') echo 500;;
 *) printf '%s\n' "$*" >> /tmp/qa/state/unexpected-brightness-write; exit 1;;
esac
MOCK
printf '#!/bin/sh\nexit 0\n' > "$work/bin/ddcutil"
cp "$repo/tests/niri-overview/mock-niri.py" "$work/bin/niri"
chmod +x "$work/bin/"*
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev "${device_args[@]}" \
    --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$HOME" \
    --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG C.UTF-8 \
    --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state \
    --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data \
    --setenv ZZZ_OSD_TEST_PALETTE "$use_palette" \
    --setenv ZZZ_OSD_TEST_SCALE "$scale" \
    --setenv ZZZ_OSD_TEST_GPU "$use_gpu" \
    --setenv XDG_RUNTIME_DIR /tmp/qa/run --setenv QT_QPA_PLATFORM wayland \
    "${backend_args[@]}" --setenv WAYLAND_DISPLAY qa-wayland \
    --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv DISPLAY \
    --unsetenv XDG_SESSION_DESKTOP --unsetenv NIRI_SOCKET --setenv XDG_CURRENT_DESKTOP niri \
    --setenv PATH "/tmp/qa/bin:$PATH" -- /bin/bash -c '
        set -euo pipefail
        if command -v weston >/dev/null && [[ "$ZZZ_OSD_TEST_SCALE" = 1 && "$ZZZ_OSD_TEST_GPU" = 0 ]]; then
            weston --backend=headless --renderer=pixman --socket=qa-wayland --width=1280 --height=800 --idle-time=0 --no-config --log=/tmp/qa/compositor.log & wp=$!
            for i in $(seq 1 50); do [ -S /tmp/qa/run/qa-wayland ] && break; sleep .1; done
        else
            printf "output HEADLESS-1 resolution 1280x800 scale %s\nxwayland disable\n" "$ZZZ_OSD_TEST_SCALE" >/tmp/qa/sway.conf
            if [[ "$ZZZ_OSD_TEST_GPU" = 1 ]]; then
                env -u WAYLAND_DISPLAY WLR_BACKENDS=headless WLR_RENDERER=gles2 WLR_RENDER_DRM_DEVICE=/dev/dri/renderD128 WLR_LIBINPUT_NO_DEVICES=1 sway --unsupported-gpu --config /tmp/qa/sway.conf >/tmp/qa/compositor.log 2>&1 & wp=$!
            else
                env -u WAYLAND_DISPLAY WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 sway --config /tmp/qa/sway.conf >/tmp/qa/compositor.log 2>&1 & wp=$!
            fi
            for i in $(seq 1 50); do socket=$(find /tmp/qa/run -maxdepth 1 -name "wayland-*" -type s -print -quit); if [ -n "$socket" ]; then export WAYLAND_DISPLAY=${socket##*/}; break; fi; sleep .1; done
        fi
        qp=""; trap "[ -z \"\$qp\" ] || kill \"\$qp\" 2>/dev/null || true; kill $wp 2>/dev/null || true" EXIT
        test -S "/tmp/qa/run/$WAYLAND_DISPLAY"
        quickshell --no-color -p /tmp/qa/fixture/shell.qml >/tmp/qa/qs.log 2>&1 & qp=$!
        for i in $(seq 1 100); do grep -q "QA_READY" /tmp/qa/qs.log && break; kill -0 "$qp" || { cat /tmp/qa/qs.log; exit 1; }; sleep .1; done
        grep -q "QA_READY 0.42 normal false" /tmp/qa/qs.log || { cat /tmp/qa/qs.log; exit 1; }
        ipc() { qs -p /tmp/qa/fixture/shell.qml ipc call "$@"; }
        if [[ "$ZZZ_OSD_TEST_PALETTE" = 1 ]]; then
            grep -q "QA_PALETTE" /tmp/qa/qs.log; ipc qaOsd captureDate; sleep .25
            grep -q "QA_DATE_IMAGE true" /tmp/qa/qs.log
        fi
        initial=$(ipc qaOsd probeState); echo "PROBE_INITIAL $initial"
        python3 -c "import json,sys,math;s=json.loads(sys.argv[1]);assert abs(s[\"painted\"]-.42)<.001 and abs(s[\"fill\"]-s[\"width\"]*.42)<.001,s" "$initial"
        ipc qaOsd probeMotion
        for i in $(seq 1 50); do grep -q "QA_METER_MOTION" /tmp/qa/qs.log && break; sleep .05; done
        grep "QA_METER_MOTION" /tmp/qa/qs.log | tail -1 | python3 /tmp/qa/project/tests/osd/check-motion.py
        ipc qaOsd probeLifecycle
        for i in $(seq 1 70); do grep -q "QA_LIFECYCLE" /tmp/qa/qs.log && break; sleep .05; done
        grep "QA_LIFECYCLE" /tmp/qa/qs.log | tail -1 | python3 /tmp/qa/project/tests/osd/check-lifecycle.py
        ipc qaOsd captureProbe meter-wide; sleep .2
        ipc qaOsd probeResize 260 .25; sleep .2; ipc qaOsd captureProbe meter-narrow; sleep .2
        capture() {
            ipc qaOsd capture "$1"
            for i in $(seq 1 50); do grep -q "QA_IMAGE $1 true" /tmp/qa/qs.log && break; sleep .05; done
            grep -q "QA_IMAGE $1 true" /tmp/qa/qs.log
        }
        check() {
            sleep .25; state=$(ipc qaOsd state); echo "$state";
            python3 -c "import json,sys,math;s=json.loads(sys.argv[1]);assert s[\"open\"] and s[\"type\"]==sys.argv[2] and s[\"style\"]==sys.argv[3] and math.isclose(s[\"value\"],float(sys.argv[4]),abs_tol=.001) and s[\"width\"]>200 and s[\"height\"]>20 and s[\"screen\"] and (s[\"style\"]!=\"sticker\" or (math.isclose(s[\"painted\"],s[\"fraction\"],abs_tol=.002) and math.isclose(s[\"fill\"],s[\"meterWidth\"]*s[\"fraction\"],abs_tol=.01))),s" "$state" "$1" "$2" "$3"
        }
        printf "300\n" >/tmp/qa/state/brightness; ipc brightness refresh; check brightness normal .6; capture brightness-normal
        ipc qaOsd volume .73; check volume normal .73; capture volume-normal
        ipc qaOsd style sticker; sleep .15; check volume sticker .73; capture volume-sticker
        printf "125\n" >/tmp/qa/state/brightness; ipc brightness refresh; check brightness sticker .25; capture brightness-sticker
        printf "0\n" >/tmp/qa/state/brightness; ipc brightness refresh; check brightness sticker 0; capture brightness-zero
        ipc qaOsd volume 1.0; check volume sticker 1; capture volume-full
        ipc qaOsd volume 1.3; check volume sticker 1.3
        ipc qaOsd mute true; sleep .15; ipc qaOsd state | python3 -c "import json,sys;s=json.load(sys.stdin);assert s[\"icon\"]==\"volume_off\" and abs(s[\"painted\"]-1)<.001,s"; capture volume-muted
        sleep .3; test ! -f /tmp/qa/state/unexpected-brightness-write
        python3 -c "import json; assert json.load(open(\"/tmp/qa/config/illogical-impulse/config.json\"))[\"osd\"][\"style\"]==\"sticker\""
        sleep 3.2; ipc qaOsd state | python3 -c "import json,sys; assert not json.load(sys.stdin)[\"open\"]"
        ipc qaOsd volume .55; state=$(ipc qaOsd state); echo "REOPEN $state"
        python3 -c "import json,sys; s=json.loads(sys.argv[1]);assert s[\"open\"] and abs(s[\"painted\"]-.55)<.001,s" "$state"
        grep -q "QA_IMAGE brightness-normal true" /tmp/qa/qs.log; grep -q "QA_IMAGE brightness-sticker true" /tmp/qa/qs.log
        grep -q "QA_IMAGE volume-normal true" /tmp/qa/qs.log; grep -q "QA_IMAGE volume-sticker true" /tmp/qa/qs.log
        ! grep -E "(Brightness.qml|OnScreenDisplay.qml|OsdValueIndicator.qml|OsdStickerIndicator.qml).*(TypeError|ReferenceError|Binding loop|Cannot assign)" /tmp/qa/qs.log
        if [[ "$ZZZ_OSD_TEST_GPU" = 1 ]]; then
            grep -q "Creating QRhi with backend OpenGL" /tmp/qa/qs.log
            grep -m1 "Creating QRhi with backend OpenGL" /tmp/qa/qs.log
            grep -m1 "OpenGL VENDOR:" /tmp/qa/qs.log
        fi
        ipc qaOsd quit || true; wait "$qp" || true; qp=""
        echo QA_PASS_OSD_BRIGHTNESS_AND_VOLUME_BOTH_STYLES
    ' || { cat "$work/qs.log" 2>/dev/null || true; exit 1; }
if [[ $# -gt 0 ]]; then
    mkdir -p -- "$1"; cp -- "$work"/{brightness,volume}-{normal,sticker}.png "$1/"
    cp -- "$work"/meter-{wide,narrow}.png "$work"/{brightness-zero,volume-full,volume-muted}.png "$1/"
    if [[ "$use_palette" = 1 ]]; then cp -- "$work/date-sticker.png" "$1/"; fi
fi
