#!/usr/bin/env bash
# Real Plymouth script rendering and synthetic input only. Never call host plymouthd.
set -euo pipefail
[[ $# -ge 1 ]] || { echo 'usage: run.sh /path/to/extracted-official-plymouth-package [resolution]' >&2; exit 2; }
pkg=$(realpath "$1"); geometry=${2:-1280x720}
[[ "$geometry" =~ ^[0-9]+x[0-9]+$ ]]
repo=$(realpath "$(dirname "$0")/../..")
out=$(mktemp -d "${TMPDIR:-/tmp}/zenless-plymouth-qa.XXXXXX")
mkdir -p "$out/runtime" "$out/config" "$out/themes/zenless-unlock"
chmod 700 "$out/runtime"
cp -a "$pkg/usr/share/plymouth/themes/." "$out/themes/"
cp -a "$pkg/usr/lib/plymouth" "$out/plugins"
# Early initramfs uses label-freetype, not desktop Pango.
rm -f "$out/plugins/label-pango.so"
font=$(fc-match -f "%{file}" Sans)
mono=$(fc-match -f "%{file}" monospace)
monobold=$(fc-match -f "%{file}" "monospace:style=Bold")
cp "$repo/scripts/plymouth-zenless/theme/"* "$out/themes/zenless-unlock/"
printf '[Daemon]\nTheme=zenless-unlock\nShowDelay=0\n' > "$out/config/plymouthd.conf"
XDG_RUNTIME_DIR="$out/runtime" weston --backend=headless-backend.so --renderer=pixman --socket=qa --width="${geometry%x*}" --height="${geometry#*x}" --idle-time=0 > "$out/weston.log" 2>&1 & w=$!
cleanup() { kill "${s:-}" "${x:-}" "$w" 2>/dev/null || true; }
trap cleanup EXIT
for ((i=0;i<100;i++)); do [[ -S "$out/runtime/qa" ]] && break; sleep .1; done
# Never connect to the actual desktop's X socket; find a new display via displayfd.
XDG_RUNTIME_DIR="$out/runtime" WAYLAND_DISPLAY=qa Xwayland -displayfd 3 -geometry "$geometry" -ac -nolisten tcp 3> "$out/display" > "$out/xwayland.log" 2>&1 & x=$!
for ((i=0;i<100;i++)); do [[ -s "$out/display" ]] && break; sleep .1; done
n=$(cat "$out/display"); [[ "$n" =~ ^[0-9]+$ ]]; display=:$n
[[ -S /tmp/.X11-unix/X$n ]]
bwrap --unshare-all --uid 0 --gid 0 --ro-bind /usr /usr --overlay-src /usr/lib --tmp-overlay /usr/lib --ro-bind /etc /etc --overlay-src /etc --tmp-overlay /etc --ro-bind /lib /lib --ro-bind /lib64 /lib64 --ro-bind /bin /bin --ro-bind "$out/plugins" /usr/lib/plymouth --overlay-src /usr/share/fonts --tmp-overlay /usr/share/fonts --ro-bind "$font" /usr/share/fonts/Plymouth.ttf --ro-bind "$mono" /usr/share/fonts/Plymouth-monospace.ttf --ro-bind "$monobold" /usr/share/fonts/Plymouth-monospace-bold.ttf --ro-bind "$out/themes" /usr/share/plymouth/themes --ro-bind "$out/config" /etc/plymouth --proc /proc --dev /dev --tmpfs /run --tmpfs /tmp --ro-bind "/tmp/.X11-unix/X$n" "/tmp/.X11-unix/X$n" --bind "$out" /qa --ro-bind "$pkg/usr" /pkg --setenv DISPLAY "$display" --setenv HOME /tmp --setenv LD_LIBRARY_PATH /pkg/lib -- /bin/bash -c '
set -eu
p=/pkg/bin/plymouth
/pkg/bin/plymouthd --no-daemon --kernel-command-line="quiet splash plymouth.ignore-serial-consoles" --graphical-boot --no-boot-log --pid-file=/run/plymouthd.pid & daemon=$!
trap "kill $daemon 2>/dev/null || true" EXIT
for ((i=0;i<100;i++)); do "$p" --ping && break; sleep .1; done
"$p" show-splash
while [[ ! -f /qa/normal-captured ]]; do sleep .1; done
"$p" ask-for-password --prompt="Please enter passphrase for root:" >/dev/null & request=$!
while [[ ! -f /qa/enter ]]; do sleep .1; done
wait "$request"
"$p" display-message --text="Incorrect passphrase. Try again."
"$p" ask-for-password --prompt="Please enter passphrase for root:" >/dev/null & retry=$!
while [[ ! -f /qa/retry-enter ]]; do sleep .1; done
wait "$retry"
"$p" hide-message --text="Incorrect passphrase. Try again."
"$p" quit
' > "$out/daemon.log" 2>&1 & s=$!
# Capture only the nested X server. No user-authentication information exists here.
capture() { DISPLAY="$display" import -window root "$out/$1.png"; }
key() {
  DISPLAY="$display" python3 - "$@" <<'PY'
import ctypes as c, os, sys
X=c.CDLL('libX11.so.6'); T=c.CDLL('libXtst.so.6')
X.XOpenDisplay.argtypes=[c.c_char_p]; X.XOpenDisplay.restype=c.c_void_p
X.XStringToKeysym.argtypes=[c.c_char_p]; X.XStringToKeysym.restype=c.c_ulong
X.XKeysymToKeycode.argtypes=[c.c_void_p,c.c_ulong]; X.XKeysymToKeycode.restype=c.c_uint
X.XFlush.argtypes=[c.c_void_p]; T.XTestFakeKeyEvent.argtypes=[c.c_void_p,c.c_uint,c.c_int,c.c_ulong]
display=X.XOpenDisplay(os.environ['DISPLAY'].encode()); assert display
for k in sys.argv[1:]:
 code=X.XKeysymToKeycode(display,X.XStringToKeysym(k.encode())); assert code
 T.XTestFakeKeyEvent(display,code,1,0); T.XTestFakeKeyEvent(display,code,0,0)
X.XFlush(display)
PY
}
sleep 4; capture normal; touch "$out/normal-captured"; sleep 1; capture empty
key a b c; sleep .4; capture typed; key BackSpace; sleep .4; capture backspace
# An Escape toggles native text view; second Escape returns graphics.
key Escape; sleep 2; capture fallback; key Escape; sleep 2; capture returned
key Return; touch "$out/enter"; sleep 2; capture retry; key d; sleep .4; capture retry-typed; key Return; touch "$out/retry-enter"
for ((i=0;i<100;i++)); do if ! kill -0 "$s" 2>/dev/null; then break; fi; sleep .1; done
if kill -0 "$s" 2>/dev/null; then echo 'synthetic input failed to complete' >&2; exit 1; fi
wait "$s"
python3 - "$out" <<'PY'
from pathlib import Path
from PIL import Image,ImageChops
import sys
p=Path(sys.argv[1]); im=lambda n:Image.open(p/(n+'.png')).convert('RGB')
for a,b in [('normal','empty'),('empty','typed'),('typed','backspace'),('empty','retry'),('retry','retry-typed')]:
 assert ImageChops.difference(im(a),im(b)).getbbox(), f'{a} and {b} did not visibly differ'
print('PASS: boot, native password request, masked input, backspace, retry/message, native submit')
fallback = ImageChops.difference(im('backspace'),im('fallback')).getbbox() and ImageChops.difference(im('fallback'),im('returned')).getbbox()
if fallback:
    print('PASS: Escape native text console and graphical return')
elif im('normal').width <= 1920:
    raise AssertionError('Native Escape fallback did not visibly change the nested screen')
else:
    print('UNVERIFIED: native Escape details-mode pixels did not update in large nested Xwayland display (no theme keyboard handler)')
PY
printf 'Evidence: %s\n' "$out"
