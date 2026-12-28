#!/usr/bin/env bash
# Real GPU-backed Options scrolling on isolated headless Sway.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
render=${ZZZ_QA_RENDER_NODE:-/dev/dri/renderD128}
fixture=${1:-scroll}
case "$fixture" in scroll|search) ;; *) exit 2 ;; esac
work=$(mktemp -d /tmp/zzz-overview-gpu.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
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
    --unsetenv XDG_SESSION_DESKTOP --unsetenv NIRI_SOCKET --unsetenv WAYLAND_DISPLAY --setenv XDG_CURRENT_DESKTOP niri --setenv QA_FIXTURE "$fixture" --setenv PATH "/tmp/qa/bin:$PATH" -- /bin/bash -c '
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
        timeout 28s quickshell --no-color -p /tmp/qa/fixture/shell.qml > /tmp/qa/qs.log 2>&1 || true
        grep -E "QA_|QRhi|OpenGL renderer|GL_RENDERER|RHI backend|TypeError:|ReferenceError:|ShaderEffect.*[Ee]rror|Failed.*shader" /tmp/qa/qs.log | tail -100
        grep -Ei "GL renderer|GL_RENDERER|EGL vendor|GLES2 renderer|DRM device" /tmp/qa/sway.log | head -15 || true
        if [[ "$QA_FIXTURE" == search ]]; then
            grep -q "QA_PASS_REAL_OPTIONS" /tmp/qa/qs.log
            exit
        fi
        grep -q "QA_PASS_OPTIONS_SCROLL" /tmp/qa/qs.log
        python3 - /tmp/qa/qs.log <<"PY"
import re,sys
data=open(sys.argv[1]).read()
for page,section in re.findall(r"QA_SCROLL_BEGIN (\w+)[^\n]*\n(.*?)QA_SCROLL_END \1",data,re.S):
    frames=[int(v) for v in re.findall(r"frame rendered in (\d+)ms",section)]
    if frames: print("QA_GPU_FRAMES",page,"count",len(frames),"p95",sorted(frames)[int(len(frames)*.95)],"max",max(frames))
PY
    '
