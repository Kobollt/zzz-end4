#!/usr/bin/env bash
# Test the real SDDM Qt6 entry point with a synthetic account/session model.
# No active display manager, user profile, or system configuration is modified.
set -euo pipefail
here=$(dirname -- "$(readlink -f -- "$0")")
root=$(dirname -- "$(dirname -- "$here")")
out=$(realpath -m "${1:-$(mktemp -d /tmp/zzz-sddm-render.XXXXXX)}")
mkdir -p "$out"
work=$(mktemp -d /tmp/zzz-sddm-test-mode.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/theme"
python3 "$root/scripts/sddm-options.py" stage "$work/theme"
printf '[General]\nvideo=1\nphoto=0\nfollow=0\nlanguage=en_US\n' >"$work/theme/Login.ini"
mkdir -p "$work/theme/sessions"
for entry in '00-hyprland:Hyprland' '01-plasma:Plasma Wayland' '02-custom:A Custom Session With A Really Long Name'; do
    printf '[Desktop Entry]\nName=%s\nType=Application\nExec=/usr/bin/true\nTryExec=/usr/bin/true\n' "${entry#*:}" >"$work/theme/sessions/${entry%:*}.desktop"
done
printf '[Users]\nMinimumUid=1000\nMaximumUid=60000\n[X11]\nSessionDir=/tmp/theme/sessions\n[Wayland]\nSessionDir=/tmp/theme/sessions\n' >"$work/config"
printf 'root:x:0:0:root:/root:/bin/false\nsddm-fixture:x:%s:%s:Demo User:/tmp/home:/bin/bash\n' "$(id -u)" "$(id -g)" >"$work/passwd"
printf 'root:x:0:\nsddm-fixture:x:%s:\n' "$(id -g)" >"$work/group"
# Capture only the staged copy. The application's own QML renders all controls.
python3 - "$work/theme/Main.qml" <<'PY'
from pathlib import Path
import re,sys
p=Path(sys.argv[1])
s=p.read_text()
s=re.sub(r'"file:///var/lib/zzz-end4/ui-locale-\d+/locale.ini"', 'Qt.resolvedUrl("PreviewLocale.ini")', s)
s=re.sub(r'"file:///var/lib/zzz-end4/\d+/session.ini"', 'Qt.resolvedUrl("PreviewSession.ini")', s)
probe='''
    property int qaStep: 0
    function qaFind(item, target) {
        if (item.objectName === target) return item
        for (const child of item.children) {
            const found = qaFind(child, target)
            if (found) return found
        }
        return null
    }
    function qaAssert(cond, message) {
        if (!cond) {
            console.error("QA_FAIL", message)
            throw new Error(message)
        }
    }
    function qaCapture(name, done) {
        root.grabToImage(function(image) {
            const logicalSize = Math.round(root.width) + "x" + Math.round(root.height)
            qaAssert(image.saveToFile("/tmp/output/" + name + "-" + logicalSize + ".png"), "unable to capture " + name)
            done()
        }, Qt.size(Math.round(root.width), Math.round(root.height)))
    }
    Timer {
        interval: 1500
        repeat: true
        running: true
        onTriggered: {
            if (root.qaStep === 0) {
                qaAssert(root.sessionCount() === 3, "synthetic sessions not loaded: " + root.sessionCount())
                root.currentSessionIndex = 0
                qaAssert(root.getCurrentSessionName() === "Hyprland", "real NameRole returned " + root.getCurrentSessionName())
                qaAssert(sessionBar.intro && !root.qaFind(sessionBar, "accessDockPrint").visible, "intro dock wallpaper leaked")
                qaAssert(root.qaFind(root, "sddmTapToPlay").text === "Tap to play", "intro text")
                console.log("QA_GEOMETRY", root.width, root.height, root.controlScale, sessionBar.height)
                root.qaStep = -1
                root.qaCapture("intro", function() { root.wmMenuOpen = true; root.qaStep = 1 })
            } else if (root.qaStep === 1) {
                qaAssert(root.wmMenuOpen, "session menu did not open")
                qaAssert(root.qaFind(root, "sddmSessionChoiceLabel1").text === "Plasma Wayland", "session menu real display role")
                root.qaStep = -1
                root.qaCapture("sessions", function() {
                    root.currentSessionIndex = 1
                    root.wmMenuOpen = false
                    root.startTvScreen()
                    root.qaStep = 2
                })
            } else if (root.qaStep === 2) {
                qaAssert(!root.showIntro && !root.tvTransition, "login animation")
                qaAssert(root.getCurrentSessionName() === "Plasma Wayland", "selection was not retained")
                qaAssert(sessionBar.showLanguage && root.qaFind(sessionBar, "accessDockPrint").visible, "login dock did not return")
                root.qaStep = -1
                root.qaCapture("login", function() { console.log("QA_PASS_REAL_GREETER"); Qt.quit() })
            }
        }
    }
'''
assert s.rstrip().endswith("}")
s=s.rstrip()[:-1]+probe+"}\n"
p.write_text(s)
PY
cat >"$work/run.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
unset DISPLAY DBUS_SESSION_BUS_ADDRESS
export HOME=/tmp/home XDG_RUNTIME_DIR=/tmp/runtime XDG_CONFIG_HOME=/tmp/home/config XDG_CACHE_HOME=/tmp/home/cache XDG_DATA_HOME=/tmp/home/data
export WAYLAND_DISPLAY=qa-sddm QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software QT_SCALE_FACTOR="$1"
export LIBGL_ALWAYS_SOFTWARE=1
mkdir -p "$HOME" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"
weston --backend=headless-backend.so --renderer=pixman --fake-seat --socket="$WAYLAND_DISPLAY" --idle-time=0 --no-config --width=3024 --height=1964 >/tmp/weston.log 2>&1 &
wp=$!
trap 'kill "$wp" 2>/dev/null || true' EXIT
for n in {1..100}; do [[ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ]] && break; sleep .1; done
test -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" || { cat /tmp/weston.log; exit 1; }
timeout 12s sddm-greeter-qt6 --test-mode --theme /tmp/theme || test "$?" = 124
EOF
chmod +x "$work/run.sh"
for scale in 1 2; do
    variant="$out/dpr-$scale"
    mkdir "$variant"
    bwrap --unshare-all --die-with-parent --ro-bind / / --dev /dev --proc /proc \
        --tmpfs /tmp --tmpfs "$HOME" --tmpfs /var/lib/sddm --tmpfs /var/lib/zzz-end4 \
        --tmpfs /etc/sddm.conf.d --ro-bind "$work/config" /etc/sddm.conf \
        --ro-bind "$work/passwd" /etc/passwd --ro-bind "$work/group" /etc/group \
        --ro-bind "$work/theme" /tmp/theme --ro-bind "$work/run.sh" /tmp/run.sh \
        --bind "$variant" /tmp/output /tmp/run.sh "$scale" >"$variant/greeter.log" 2>&1 || {
            cat "$variant/greeter.log"; exit 1;
        }
    # Some SDDM builds send Qt logging only to journald. The three
    # captures can be written only after the QML assertions pass. The
    # isolated greeter may ignore Qt.quit, so its time limit is also safe.
    if grep -q 'QA_FAIL' "$variant/greeter.log"; then cat "$variant/greeter.log"; exit 1; fi
    python3 - "$variant" "$scale" <<'PYDIM'
from pathlib import Path
from PIL import Image
import sys
folder=Path(sys.argv[1]); scale=int(sys.argv[2])
logical=f"{3024//scale}x{1964//scale}"
for name in ("intro", "sessions", "login"):
    # The QQuickItem image has physical resolution; the filename records
    # actual logical geometry read in the running greeter.
    with Image.open(folder/(name+"-"+logical+".png")) as frame:
        assert frame.size == (3024, 1964), (name, frame.size, scale)
        print(f"PASS_REAL_GREETER DPR={scale} {name} logical={logical} physical={frame.width}x{frame.height}")
PYDIM
done
printf 'Greeter renders: %s\n' "$out"
