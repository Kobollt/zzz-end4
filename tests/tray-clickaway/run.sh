#!/usr/bin/env bash
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d /tmp/zzz-tray-clickaway.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,state,cache,data,home,run,fixture,project,bin,app}
chmod 700 "$work/run"
printf '{}' > "$work/config/illogical-impulse/config.json"
wayland-scanner client-header "$repo/tests/tray-clickaway/virtual-pointer.xml" "$work/pointer.h"
wayland-scanner private-code "$repo/tests/tray-clickaway/virtual-pointer.xml" "$work/pointer-protocol.c"
cc -I"$work" "$repo/tests/tray-clickaway/pointer.c" "$work/pointer-protocol.c" -lwayland-client -o "$work/pointer"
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
cp "$repo/tests/tray-clickaway/entrypoint.qml" "$work/fixture/shell.qml"
cp "$repo/tests/tray-clickaway/foreground.qml" "$work/app/shell.qml"
cp "$repo/tests/dock-visibility/mock-niri.py" "$work/bin/niri"
chmod +x "$work/bin/niri"
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev --dir /dev/dri --dev-bind "${ZZZ_QA_RENDER_NODE:-/dev/dri/renderD128}" /dev/dri/renderD128 \
  --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$HOME" \
  --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG C.UTF-8 \
  --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data --setenv XDG_RUNTIME_DIR /tmp/qa/run \
  --setenv QSG_RENDER_LOOP basic --setenv QT_QPA_PLATFORM wayland --setenv WLR_BACKENDS headless --setenv WLR_LIBINPUT_NO_DEVICES 1 --setenv WLR_RENDERER gles2 --setenv WLR_RENDER_DRM_DEVICE /dev/dri/renderD128 \
  --unsetenv QT_QUICK_BACKEND --unsetenv QSG_RHI_BACKEND --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv DISPLAY --unsetenv XDG_SESSION_DESKTOP --unsetenv NIRI_SOCKET --unsetenv WAYLAND_DISPLAY \
  --setenv XDG_CURRENT_DESKTOP niri --setenv PATH "/tmp/qa/bin:$PATH" -- dbus-run-session -- /bin/bash -c '
    set -euo pipefail
    sway -d --unsupported-gpu -c /tmp/qa/sway.conf >/tmp/qa/sway.log 2>&1 & compositor=$!
    trap "kill $compositor 2>/dev/null || true" EXIT
    for i in $(seq 1 50); do
        socket=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -name "wayland-*" -type s -printf "%f\n"|head -1)
        [[ -n "$socket" ]] && break
        sleep .1
    done
    export WAYLAND_DISPLAY="$socket"
    wtype -s 28000 & keyboard=$!
    /tmp/qa/pointer hold & pointer=$!
    python3 /tmp/qa/project/tests/tray-clickaway/mock-sni.py >/tmp/qa/sni.log 2>&1 & sni=$!
    trap "kill $pointer $keyboard $sni $compositor 2>/dev/null || true" EXIT
    quickshell --no-color -p /tmp/qa/app/shell.qml >/tmp/qa/app.log 2>&1 & app=$!
    trap "kill $app $pointer $keyboard $sni $compositor 2>/dev/null || true" EXIT
    sleep .4
    WAYLAND_DEBUG=client timeout 25s quickshell --no-color -p /tmp/qa/fixture/shell.qml >/tmp/qa/qs.log 2>&1 || true
    grep -E "QA_TRAY|QA_SNI_READY|QA_STACK|QA_PASS|ERROR|TypeError:|ReferenceError:" /tmp/qa/qs.log | grep -v QA_CMD_ERROR || true
    grep QA_OUTSIDE_CLICK /tmp/qa/app.log
    grep -q "QA_PASS_TRAY_CLICKAWAY" /tmp/qa/qs.log
  ' || result=$?

if [[ -n ${ZZZ_QA_TRAY_SHOT:-} && -f "$work/tray.png" ]]; then cp "$work/tray.png" "$ZZZ_QA_TRAY_SHOT"; cp "$work/qs.log" "$ZZZ_QA_TRAY_SHOT.log"; fi

exit "${result:-0}"
