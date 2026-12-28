#!/usr/bin/env bash
set -eu
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
env -i HOME="$HOME" PATH="$PATH" TMPDIR="$work" QT_QUICK_BACKEND=software QT_QPA_PLATFORM=offscreen \
    /usr/lib/qt6/bin/qmltestrunner -input "$(dirname "$0")/tst_Frame.qml" -o -,txt
python3 - "$work" <<'PYQA'
from pathlib import Path
from PIL import Image
import sys
files=sorted(Path(sys.argv[1]).glob("frame-strip-*.png"))
assert len(files)==16, len(files)
for p in files:
    v,b,scale=p.stem.removeprefix("frame-strip-").split("-")
    v,b,scale=bool(int(v)),bool(int(b)),float(scale)
    img=Image.open(p).convert("RGBA")
    w,h=img.size
    assert (w,h)==(round(400*scale),round(300*scale)),(p,img.size)
    cross=round(20*scale)
    pixels=([img.getpixel((w-cross-1 if b else cross,y)) for y in range(h)]
           if v else [img.getpixel((x,h-cross-1 if b else cross)) for x in range(w)])
    assert len(set(pixels))==1,(p,set(pixels))
    assert pixels[0][0]<160,(p,pixels[0])
print("16 physical-resolution uniform strips passed (1, 1.25, 1.5, 2×; all orientations)")
PYQA
