#!/usr/bin/env bash
# Real wl-copy/wl-paste and cliphist in an isolated Weston with synthetic data.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d /tmp/zzz-notification-copy.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,state,cache,data,home,run,fixture,project}
chmod 700 "$work/run"
printf '{}\n' > "$work/config/illogical-impulse/config.json"
for entry in modules services assets defaults scripts translations panelFamilies Wallpapers; do
    ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry"
done
for file in "$repo"/*.qml; do
    [[ ${file##*/} == shell.qml ]] || ln -s "/tmp/qa/project/${file##*/}" "$work/fixture/${file##*/}"
done
cp "$repo/tests/notification-clipboard/entrypoint.qml" "$work/fixture/shell.qml"
python3 - "$work/expected" <<'PY'
import sys
with open(sys.argv[1], 'wb') as f:
    f.write('Synthetic notification · Копирование\nquotes: \' " $() \\ ; &\n'.encode())
PY
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
    --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$HOME" \
    --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG C.UTF-8 \
    --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state \
    --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data \
    --setenv XDG_RUNTIME_DIR /tmp/qa/run --setenv QT_QPA_PLATFORM wayland \
    --setenv QT_QUICK_BACKEND software --setenv WAYLAND_DISPLAY qa-wayland \
    --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv DISPLAY \
    --unsetenv XDG_SESSION_DESKTOP --unsetenv NIRI_SOCKET --setenv XDG_CURRENT_DESKTOP niri -- /bin/bash -c '
        set -euo pipefail
        weston --backend=headless --renderer=pixman --fake-seat --socket=qa-wayland --idle-time=0 --no-config --log=/tmp/qa/weston.log &
        compositor=$!; trap "kill $compositor 2>/dev/null || true" EXIT
        for i in $(seq 1 50); do [ -S /tmp/qa/run/qa-wayland ] && break; sleep .1; done
        timeout 18 quickshell --no-color -p /tmp/qa/fixture/shell.qml > /tmp/qa/qs.log 2>&1 || { cat /tmp/qa/qs.log; exit 1; }
        grep -E "QA_|ERROR:|TypeError:|ReferenceError:" /tmp/qa/qs.log | tail -30
        grep -q "QA_PASS_NOTIFICATION_CLIPBOARD" /tmp/qa/qs.log
        timeout 2 wl-paste --type text --no-newline > /tmp/qa/copied
        cmp /tmp/qa/expected /tmp/qa/copied
        cliphist list | cliphist decode > /tmp/qa/history
        cmp /tmp/qa/expected /tmp/qa/history
        printf "QA_PASS_CLIPBOARD_HISTORY_EXACT_BYTES\n"
    '
