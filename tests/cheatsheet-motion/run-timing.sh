#!/usr/bin/env bash
# Real QML shortcuts sheet, 117 synthetic Niri shortcuts, isolated Weston.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
fixture=${1:-timing}
case "$fixture" in timing|lifecycle) desktop=niri ;; hyprland) desktop=hyprland ;; *) exit 2 ;; esac
work=$(mktemp -d /tmp/zzz-cheatsheet-timing.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,config/niri,config/hypr/hyprland,config/hypr/custom,state,cache,data,home,run,fixture,project,bin}
chmod 700 "$work/run"
printf '{}\n' > "$work/config/illogical-impulse/config.json"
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
cat > "$work/config/hypr/hyprland/keybinds.lua" <<'LUA'
hl.bind("SUPER + Slash", hl.dsp.global("quickshell:cheatsheetToggle"), { description = "Synthetic shortcuts" })
LUA
cat > "$work/config/hypr/custom/keybinds.lua" <<'LUA'
hl.bind("SUPER + F8", hl.dsp.exec_cmd("true"), { description = "Synthetic custom" })
LUA
for entry in modules services assets defaults scripts translations panelFamilies Wallpapers; do
    ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry"
done
for file in "$repo"/*.qml; do
    [[ ${file##*/} == shell.qml ]] || ln -s "/tmp/qa/project/${file##*/}" "$work/fixture/${file##*/}"
done
cp "$repo/tests/cheatsheet-motion/$fixture.qml" "$work/fixture/shell.qml"
cp "$repo/tests/dock-visibility/mock-niri.py" "$work/bin/niri"
chmod +x "$work/bin/niri"
# The editor really updates an isolated Lua config. Only the compositor's
# reload acknowledgement is simulated, since Weston has no Hyprland socket.
if [[ "$desktop" == hyprland ]]; then
    printf '#!/usr/bin/env bash\n[[ $1 == reload ]]\n' > "$work/bin/hyprctl"
    chmod +x "$work/bin/hyprctl"
fi
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
    --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$HOME" \
    --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG C.UTF-8 \
    --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state \
    --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data \
    --setenv XDG_RUNTIME_DIR /tmp/qa/run --setenv QT_QPA_PLATFORM wayland \
    --setenv QT_QUICK_BACKEND software --setenv WAYLAND_DISPLAY qa-wayland \
    --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv DISPLAY \
    --unsetenv XDG_SESSION_DESKTOP --unsetenv NIRI_SOCKET --setenv XDG_CURRENT_DESKTOP "$desktop" --setenv QA_FIXTURE "$fixture" --setenv PATH "/tmp/qa/bin:$PATH" -- /bin/bash -c '
        set -euo pipefail
        weston --backend=headless --renderer=pixman --fake-seat --socket=qa-wayland --width=1280 --height=800 --idle-time=0 --no-config --log=/tmp/qa/weston.log &
        compositor=$!; trap "kill $compositor 2>/dev/null || true" EXIT
        for i in $(seq 1 50); do [ -S /tmp/qa/run/qa-wayland ] && break; sleep .1; done
        timeout 35s quickshell --no-color -p /tmp/qa/fixture/shell.qml > /tmp/qa/qs.log 2>&1 || true
        grep -E "QA_|ERROR:|TypeError:|ReferenceError:" /tmp/qa/qs.log | tail -80
        case "$QA_FIXTURE" in
            timing) grep -q "QA_PASS_CHEATSHEET_TIMING" /tmp/qa/qs.log ;;
            lifecycle) grep -q "QA_PASS_CHEATSHEET_LIFECYCLE" /tmp/qa/qs.log ;;
            hyprland) grep -q "QA_PASS_CHEATSHEET_EDITOR" /tmp/qa/qs.log
                grep -Fq "SUPER + F9" /tmp/qa/config/hypr/custom/keybinds.lua ;;
        esac
    '
