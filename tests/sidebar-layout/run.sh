#!/usr/bin/env bash
# Real GPU-backed QML on isolated headless Sway; exclusively synthetic clipboard.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
render=${ZZZ_QA_RENDER_NODE:-/dev/dri/renderD128}
fixture=overview
case "$fixture" in overview|lifecycle) ;; *) exit 2 ;; esac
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
python3 - "$work/config/niri/config.kdl" <<'PY'
import itertools,string,sys
chords=list(itertools.product(('Mod','Mod+Shift','Mod+Ctrl','Mod+Alt'),string.ascii_uppercase+string.digits))[:117]
actions=('close-window','focus-workspace 2','spawn "kitty"','spawn-sh "playerctl next"','screenshot','power-off-monitors')
with open(sys.argv[1],'w') as f:
    f.write('binds {\n')
    for i,(mods,key) in enumerate(chords):
        f.write(f'    {mods}+{key} hotkey-overlay-title="Synthetic shortcut {i+1}" {{ {actions[i%len(actions)]}; }}\n')
    f.write('}\n')
PY
for entry in modules services assets defaults scripts translations panelFamilies Wallpapers; do
    ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry"
done
for file in "$repo"/*.qml; do
    [[ ${file##*/} == shell.qml ]] || ln -s "/tmp/qa/project/${file##*/}" "$work/fixture/${file##*/}"
done
if [[ "$fixture" == lifecycle ]]; then
    cp "$repo/tests/cheatsheet-motion/lifecycle.qml" "$work/fixture/shell.qml"
else
    cp "$repo/tests/sidebar-layout/entrypoint.qml" "$work/fixture/shell.qml"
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
        timeout 38s quickshell --no-color -p /tmp/qa/fixture/shell.qml > /tmp/qa/qs.log 2>&1 || true
        grep -E "QA_|QRhi|OpenGL renderer|GL_RENDERER|RHI backend|TypeError:|ReferenceError:" /tmp/qa/qs.log
        grep -Ei "GL renderer|GLES2 renderer" /tmp/qa/sway.log | head -5 || true
        grep -q "QA_PASS_SIDEBAR_LAYOUT" /tmp/qa/qs.log
    '
