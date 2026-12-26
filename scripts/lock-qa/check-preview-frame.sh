#!/bin/sh
set -eu
here=$(dirname -- "$(readlink -f -- "$0")")
d=$(mktemp -d /tmp/zzz-preview-round.XXXXXX)
mkdir -m 700 "$d/runtime" "$d/home" "$d/config"
PYTHONDONTWRITEBYTECODE=1 python3 "$here/preview-frame-qa.py" "$d"
env HOME="$d/home" XDG_CONFIG_HOME="$d/config" XDG_RUNTIME_DIR="$d/runtime" DBUS_SESSION_BUS_ADDRESS="unix:path=$d/no-session" QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QUICK_CONTROLS_STYLE=Basic /usr/lib/qt6/bin/qmltestrunner -import "$d/imports" -input "$d/tst_frame.qml" >"$d/test.log" 2>&1 || { cat "$d/test.log"; printf '%s\n' "$d"; exit 1; }
python3 - "$d" <<'PY'
from PIL import Image
from pathlib import Path
import sys
d=Path(sys.argv[1])
for p in sorted(d.glob("*.png")):
    if p.name=="wall.png": continue
    im=Image.open(p).convert("RGB")
    w=780 if p.stem.endswith("wide") else 480
    h=round((w-10)*9/16)+10
    # Page background is deliberately contrasting; all four actual rounded
    # corners must have the outer page pixel, while straight edges are dark.
    bg=im.getpixel((0,0)); corners=[(24,24),(24+w-1,24),(24,24+h-1),(24+w-1,24+h-1)]
    for x,y in corners: assert max(abs(a-b) for a,b in zip(im.getpixel((x,y)),bg))<5,(p,x,y,im.getpixel((x,y)),bg)
    for x,y in [(24+w//2,24),(24,24+h//2),(24+w-1,24+h//2)]:
        assert max(abs(a-b) for a,b in zip(im.getpixel((x,y)),bg))>20,(p,x,y)
    print(p.name,w,h,"four corners reveal page; straight border intact")
PY
cat "$d/test.log"; printf 'Synthetic screenshots/logs: %s\n' "$d"
