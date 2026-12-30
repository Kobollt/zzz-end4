#!/usr/bin/env bash
# Real GPU-backed Options scrolling on isolated headless Sway.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
render=${ZZZ_QA_RENDER_NODE:-/dev/dri/renderD128}
fixture=${1:-scroll}
case "$fixture" in scroll|scroll-heavy|search|artwork|osd-search|heavy|bar-preview|layout-menu|approved-layout) ;; *) exit 2 ;; esac
work=$(mktemp -d /tmp/zzz-overview-gpu.XXXXXX)
trap 'if [[ -n ${ZZZ_QA_LOG_PATH:-} && -f "$work/qs.log" ]]; then cp "$work/qs.log" "$ZZZ_QA_LOG_PATH"; fi; if [[ -n ${ZZZ_QA_ARTWORK_DIR:-} && -f "$work/baked.png" ]]; then cp "$work"/{legacy,baked}.png "$ZZZ_QA_ARTWORK_DIR/"; fi; if [[ -n ${ZZZ_QA_HEAVY_DIR:-} && -f "$work/shape-grid.png" ]]; then mkdir -p "$ZZZ_QA_HEAVY_DIR"; cp "$work/shape-grid.png" "$ZZZ_QA_HEAVY_DIR/"; fi; rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,config/niri,state,cache,data,home,run,fixture,project,bin}
chmod 700 "$work/run"
printf '{}\n' > "$work/config/illogical-impulse/config.json"
cat > "$work/sway.conf" <<'CONF'
output HEADLESS-1 resolution 2560x1664 scale 1.75
seat seat0 fallback true
xwayland disable
CONF
for entry in modules services assets defaults scripts translations panelFamilies Wallpapers; do
    ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry"
done
for file in "$repo"/*.qml; do
    [[ ${file##*/} == shell.qml ]] || ln -s "/tmp/qa/project/${file##*/}" "$work/fixture/${file##*/}"
done
if [[ "$fixture" == search ]]; then
    cp "$repo/tests/settings-search/inline-options.qml" "$work/fixture/shell.qml"
elif [[ "$fixture" == osd-search ]]; then
    cp "$repo/tests/options-scroll/osd-search.qml" "$work/fixture/shell.qml"
elif [[ "$fixture" == approved-layout ]]; then
    cp "$repo/tests/options-scroll/approved-layout.qml" "$work/fixture/shell.qml"
elif [[ "$fixture" == layout-menu ]]; then
    cp "$repo/tests/options-scroll/layout-menu.qml" "$work/fixture/shell.qml"
elif [[ "$fixture" == bar-preview ]]; then
    cp "$repo/tests/options-scroll/bar-preview.qml" "$work/fixture/shell.qml"
elif [[ "$fixture" == heavy ]]; then
    cp "$repo/tests/options-scroll/heavy-pages.qml" "$work/fixture/shell.qml"
    cat > "$work/test-wallpaper.svg" <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" width="3840" height="2160" viewBox="0 0 3840 2160"><rect width="3840" height="2160" fill="#252624"/><path fill="#b9e7ae" d="M0 0H2240L954 2160H0Z"/><circle cx="3000" cy="1090" r="730" fill="#eeeadf"/><path fill="#171819" d="M0 1600H3840L3500 2160H0Z"/></svg>
SVG
elif [[ "$fixture" == artwork ]]; then
    cp "$repo/tests/options-scroll/artwork.qml" "$work/fixture/shell.qml"
    # Undo the last compositing rectangle, leaving exactly the original SVG.
    sed '/<rect width="1100" height="750" fill="#080a0c" opacity="0.27058823529411763"/d' "$repo/modules/ii/settings/OptionsBackdrop.svg" > "$work/legacy.svg"
else
    cp "$repo/tests/options-scroll/entrypoint.qml" "$work/fixture/shell.qml"
fi
cp "$repo/tests/dock-visibility/mock-niri.py" "$work/bin/niri"
chmod +x "$work/bin/niri"
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev --dir /dev/dri --dev-bind "$render" /dev/dri/renderD128 \
    --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$HOME" \
    --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG C.UTF-8 \
    --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state \
    --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data \
    --setenv XDG_RUNTIME_DIR /tmp/qa/run --setenv QT_QPA_PLATFORM wayland \
    --setenv WLR_BACKENDS headless --setenv WLR_LIBINPUT_NO_DEVICES 1 --setenv WLR_RENDERER gles2 --setenv WLR_RENDER_DRM_DEVICE /dev/dri/renderD128 \
    --setenv QSG_INFO 1 --setenv QSG_RENDER_TIMING 1 --setenv QT_LOGGING_RULES 'qt.scenegraph.time.*=true;qt.scenegraph.general=true' \
    --unsetenv QT_QUICK_BACKEND --unsetenv QSG_RHI_BACKEND --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv DISPLAY \
    --unsetenv XDG_SESSION_DESKTOP --unsetenv NIRI_SOCKET --unsetenv WAYLAND_DISPLAY --setenv XDG_CURRENT_DESKTOP niri --setenv QA_FIXTURE "$fixture" --setenv QA_SCROLL_PAGES "$([[ "$fixture" == scroll-heavy ]] && echo heavy || echo normal)" --setenv QA_OPTIMIZED "${ZZZ_QA_OPTIMIZED:-1}" --setenv PATH "/tmp/qa/bin:$PATH" -- /bin/bash -c '
        set -euo pipefail
        sway -d --unsupported-gpu -c /tmp/qa/sway.conf > /tmp/qa/sway.log 2>&1 &
        compositor=$!; trap "kill $compositor 2>/dev/null || true" EXIT
        for i in $(seq 1 50); do
            socket=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -name "wayland-*" -type s -printf "%f\n"|head -1)
            [[ -n "$socket" ]] && break
            kill -0 "$compositor" 2>/dev/null || break
            sleep .1
        done
        [[ -n "$socket" ]] || { tail -40 /tmp/qa/sway.log; exit 1; }
        export WAYLAND_DISPLAY="$socket"
        timeout 38s quickshell --no-color -p /tmp/qa/fixture/shell.qml > /tmp/qa/qs.log 2>&1 || true
        grep -E "QA_|QRhi|OpenGL renderer|GL_RENDERER|RHI backend|TypeError:|ReferenceError:|ShaderEffect.*[Ee]rror|Failed.*shader" /tmp/qa/qs.log | tail -100
        grep -Ei "GL renderer|GL_RENDERER|EGL vendor|GLES2 renderer|DRM device" /tmp/qa/sway.log | head -15 || true
        if [[ "$QA_FIXTURE" == approved-layout ]]; then
            grep -q "QA_PASS_APPROVED_LAYOUT" /tmp/qa/qs.log
            exit
        fi
        if [[ "$QA_FIXTURE" == layout-menu ]]; then
            grep -q "QA_PASS_LAYOUT_MENU" /tmp/qa/qs.log
            exit
        fi
        if [[ "$QA_FIXTURE" == bar-preview ]]; then
            grep -q "QA_PASS_BAR_PREVIEW" /tmp/qa/qs.log
            exit
        fi
        if [[ "$QA_FIXTURE" == heavy ]]; then
            grep -q "QA_PASS_HEAVY_PAGES" /tmp/qa/qs.log
            exit
        fi
        if [[ "$QA_FIXTURE" == search ]]; then
            grep -q "QA_PASS_REAL_OPTIONS" /tmp/qa/qs.log
            exit
        fi
        if [[ "$QA_FIXTURE" == osd-search ]]; then
            grep -q "QA_PASS_OSD_SEARCH" /tmp/qa/qs.log
            exit
        fi
        if [[ "$QA_FIXTURE" == artwork ]]; then
            grep -q "QA_PASS_ARTWORK" /tmp/qa/qs.log
            python3 - /tmp/qa/legacy.png /tmp/qa/baked.png <<"PY"
from PIL import Image,ImageChops
import sys
old,new=[Image.open(path).convert("RGBA") for path in sys.argv[1:]]
assert old.size==new.size
hist=ImageChops.difference(old,new).histogram()
for channel,counts in zip("RGBA",[hist[i:i+256] for i in range(0,len(hist),256)]):
    n=sum(counts); mean=sum(i*c for i,c in enumerate(counts))/n
    upper=max(i for i,c in enumerate(counts) if c)
    over3=sum(counts[4:])/n
    print("QA_ARTWORK_DELTA",channel,"mean",round(mean,4),"max",upper,"over3",round(over3,6))
    assert mean <= 1.0 and over3 < .002
PY
            exit
        fi
        grep -q "QA_PASS_OPTIONS_SCROLL" /tmp/qa/qs.log
        python3 - /tmp/qa/qs.log <<"PY"
import re,sys
data=open(sys.argv[1]).read()
for page,section in re.findall(r"QA_SCROLL_BEGIN (\w+)[^\n]*\n(.*?)QA_SCROLL_END \1",data,re.S):
    frames=[tuple(map(int,m)) for m in re.findall(r"frame rendered in (\d+)ms, sync=(\d+), render=(\d+), swap=(\d+)",section)]
    if frames:
        def p95(values): return sorted(values)[int(len(values)*.95)]
        totals=[f[0] for f in frames]
        print("QA_GPU_FRAMES",page,"count",len(frames),"p95",p95(totals),"max",max(totals),
              "sync_p95",p95([f[1] for f in frames]),"render_p95",p95([f[2] for f in frames]),"swap_p95",p95([f[3] for f in frames]))
PY
    '
