#!/usr/bin/env bash
# Actual QML region selector under a disposable Niri with private clipboard.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
: "${NIRI_CROSS_ROOT:?Set private test sysroot bundle containing qemu/ and sysroot/}"
: "${NIRI_ARM_BIN:?Set verified nested Niri test executable}"
: "${QA_POINTER:?Set isolated native qa-pointer test executable}"
: "${QA_OUTPUT:=$repo/qa/sticker-region-niri}"
mkdir -p "$QA_OUTPUT";QA_OUTPUT=$(realpath "$QA_OUTPUT")
work=$(mktemp -d /tmp/zzz-sticker-qml-qa.XXXXXX);trap 'cp -a "$work"/*.log "$work"/*.png "$work"/*.json "$QA_OUTPUT" 2>/dev/null||true;rm -rf -- "$work"' EXIT
mkdir -p "$work"/{config/illogical-impulse,state,cache,data,home,run,fixture,bin,saved};chmod 700 "$work/run";printf '{}\n' > "$work/config/illogical-impulse/config.json"
for entry in modules services assets defaults scripts translations panelFamilies Wallpapers;do ln -s "/tmp/qa/project/$entry" "$work/fixture/$entry";done
for file in "$repo"/*.qml;do [[ ${file##*/} == shell.qml ]]||ln -s "/tmp/qa/project/${file##*/}" "$work/fixture/${file##*/}";done
cp "$repo/tests/sticker-region/entrypoint.qml" "$work/fixture/shell.qml";cp "$QA_POINTER" "$work/bin/qa-pointer"
cat > "$work/bin/niri" <<'NIRI'
#!/bin/bash
set -e
root=/tmp/qa/cross
exec "$root/qemu/usr/bin/qemu-aarch64-static" -L "$root/sysroot" -E "LD_LIBRARY_PATH=$root/sysroot/usr/lib" -E "__EGL_VENDOR_LIBRARY_DIRS=$root/sysroot/usr/share/glvnd/egl_vendor.d" -E "LIBGL_DRIVERS_PATH=$root/sysroot/usr/lib/dri" -E "FONTCONFIG_PATH=$root/sysroot/etc/fonts" /tmp/qa/bin/niri-arm "$@"
NIRI
chmod 700 "$work/bin/niri"
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$HOME" \
 --ro-bind "$NIRI_CROSS_ROOT" /tmp/qa/cross --ro-bind "$NIRI_ARM_BIN" /tmp/qa/bin/niri-arm \
 --setenv HOME /tmp/qa/home --setenv USER qa --setenv LANG en_US.UTF-8 --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_DATA_HOME /tmp/qa/data --setenv XDG_RUNTIME_DIR /tmp/znqa.sticker/run --setenv QT_QPA_PLATFORM wayland --setenv QT_QUICK_BACKEND software --unsetenv WAYLAND_DISPLAY --unsetenv DISPLAY --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv HYPRLAND_INSTANCE_SIGNATURE --unsetenv NIRI_SOCKET --unsetenv XDG_SESSION_DESKTOP --setenv XDG_CURRENT_DESKTOP niri --setenv ZENLESS_NESTED_INTERNAL 1 --setenv PATH "/tmp/qa/bin:/usr/bin:/bin" -- /bin/bash -c '
 set -euo pipefail;ln -s /tmp/qa /tmp/znqa.sticker;export LIBGL_ALWAYS_SOFTWARE=1
 weston --backend=headless --renderer=gl --socket=qa-parent --width=1280 --height=960 --shell=kiosk-shell.so --fake-seat --idle-time=0 --no-config --log=/tmp/qa/weston.log & wp=$!
 trap "kill ${np:-99999999} ${qp:-99999999} ${fp:-99999999} $wp 2>/dev/null||true" EXIT
 for i in $(seq 1 80);do [[ -S "$XDG_RUNTIME_DIR/qa-parent" ]]&&break;kill -0 "$wp";sleep .1;done
 cat > /tmp/qa/niri.kdl <<"KDL"
layout { background-color "#123456"; }
hotkey-overlay { skip-at-startup; }
gestures { hot-corners { off; }; }
screenshot-path null
KDL
 WAYLAND_DISPLAY=qa-parent niri --config /tmp/qa/niri.kdl >/tmp/qa/niri.log 2>&1 & np=$!
 for i in $(seq 1 200);do sock=$(find "$XDG_RUNTIME_DIR/" -maxdepth 1 -type s -name "niri.*.sock" -print -quit);[[ -n "$sock" ]]&&break;kill -0 "$np";sleep .1;done
 export NIRI_SOCKET="$sock";export WAYLAND_DISPLAY=$(find "$XDG_RUNTIME_DIR/" -maxdepth 1 -type s -name "wayland-*" -printf "%f\n"|head -1);test -S "$NIRI_SOCKET";test -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY"
 niri msg -j outputs > /tmp/qa/outputs.json;read -r W H < <(jq -r ".winit.logical | \"\(.width) \(.height)\"" /tmp/qa/outputs.json)
 printf "[main]\nfont=monospace:size=12\n[colors-dark]\nbackground=ff00ff\nforeground=000000\n" > /tmp/qa/foot.conf
 foot --config /tmp/qa/foot.conf --app-id region-synthetic sh -c "printf synthetic; sleep 140" >/tmp/qa/foot.log 2>&1 & fp=$!
 qs -p /tmp/qa/fixture/shell.qml >/tmp/qa/qs.log 2>&1 & qp=$!
 for i in $(seq 1 100);do grep -q QA_STICKER_READY /tmp/qa/qs.log&&break;kill -0 "$qp";sleep .2;done
 grep QA_STICKER_READY /tmp/qa/qs.log
 printf sticker-clipboard-sentinel|wl-copy --type text/plain
 qs -p /tmp/qa/fixture/shell.qml ipc call region screenshot
 for i in $(seq 1 100);do source=$(find /tmp/quickshell/media/screenshot -name "image-*.png" -print -quit 2>/dev/null||true);[[ -n "$source" ]]&&[[ -s "$source" ]]&&break;sleep .1;done
 test -s "$source";echo "QA_SOURCE $source";cp "$source" /tmp/qa/synthetic-full.png
 for i in $(seq 1 100);do niri msg -j layers|jq -e "any(.[]; .namespace==\"quickshell:regionSelector\")" >/dev/null&&break;sleep .1;done
 sleep 1
 qa-pointer 120 100 "$W" "$H" drag 520 360 & select_pid=$!
 for n in $(seq 1 50);do kill -0 "$select_pid" 2>/dev/null||break;grim "/tmp/qa/selecting-$n.png";sleep .025;done;wait "$select_pid"
 # A real active initial selection must display a dimension badge without
 # annotation controls. Badge surface is dark against the synthetic magenta.
 python3 -c "from PIL import Image;import glob,shutil,re,subprocess; sizes=set()
for f in sorted(glob.glob(\"/tmp/qa/selecting-*.png\")):
 im=Image.open(f).convert(\"RGB\");dark=[x for x in range(72,390) if 15<max(im.getpixel((x,76)))<50];rail=sum(1 for y in range(108,210) for x in range(530,569) if 15<max(im.getpixel((x,y)))<50)
 if len(dark)<95 or rail>=100:continue
 # Real crop geometry and the actual rendered badge are captured in the same frame.
 bright=im.crop((100,95,540,370)).convert(\"RGB\"); mask=Image.new(\"L\",bright.size);mask.putdata([255 if r>240 and b>240 and g<20 else 0 for r,g,b in bright.getdata()]);bb=mask.getbbox()
 if not bb:continue
 size=(bb[2]-bb[0],bb[3]-bb[1]);cx=(min(dark)+max(dark))//2
 if shutil.which(\"tesseract\"):
  crop=im.crop((cx-60,73,cx+60,93)).resize((480,80));crop.save(\"/tmp/qa/badge-ocr.png\");label=subprocess.run([\"tesseract\",\"/tmp/qa/badge-ocr.png\",\"stdout\",\"--psm\",\"7\"],capture_output=True,text=True).stdout;m=re.search(r\"(\\d+)\\s*[x×]\\s*(\\d+)\\s*px\",label)
  if not m or abs(int(m[1])-size[0])>1 or abs(int(m[2])-size[1])>1:continue
 if size not in sizes:shutil.copyfile(f,\"/tmp/qa/selecting-badge-\"+str(len(sizes)+1)+\".png\");sizes.add(size)
assert len(sizes)>=2,sizes;print(\"QA_STICKER_SELECT_BADGE_PASS distinct active sizes\",sorted(sizes))"
 for i in $(seq 1 100);do preview=$(find "$XDG_RUNTIME_DIR/" -path "*/zzz-sticker-*/preview-0.png" -print -quit);[[ -n "$preview" ]]&&break;sleep .15;done
 test -s "$preview" || { cat /tmp/qa/qs.log;exit 1; };test "$(wl-paste --type text/plain)" = sticker-clipboard-sentinel
 sleep .5;grim /tmp/qa/editor.png;cp "$preview" /tmp/qa/selection.png
 # Draw a real pen mark, no implicit clipboard write; then click explicit Copy.
 qa-pointer 180 160 "$W" "$H" drag 280 250 & draw_pid=$!
 for n in $(seq 1 30);do kill -0 "$draw_pid" 2>/dev/null||break;grim "/tmp/qa/drawing-$n.png";sleep .06;done;wait "$draw_pid"
 for i in $(seq 1 100);do marked=$(find "$XDG_RUNTIME_DIR/" -path "*/zzz-sticker-*/preview-1.png" -print -quit);[[ -n "$marked" ]]&&break;sleep .1;done
 test -s "$marked";test "$(wl-paste --type text/plain)" = sticker-clipboard-sentinel
 cp "$marked" /tmp/qa/marked.png;sleep .3;grim /tmp/qa/editor-marked.png
 # During the actual press, pixel badge + actions are absent, while the
 # original rail stays present. After release both UI groups return.
 python3 -c "from PIL import Image,ImageChops; import glob,shutil; a,c=[Image.open(\"/tmp/qa/\"+n+\".png\").convert(\"RGB\") for n in [\"editor\",\"editor-marked\"]]; boxes=[(260,73,380,93),(210,370,430,405)]; rail=(528,105,570,265); assert all(ImageChops.difference(a.crop(r),c.crop(r)).getbbox() is None for r in boxes); found=False
for f in glob.glob(\"/tmp/qa/drawing-*.png\"):
 b=Image.open(f).convert(\"RGB\");
 if all(ImageChops.difference(a.crop(r),b.crop(r)).getbbox() and ImageChops.difference(b.crop(r),Image.new(\"RGB\", (r[2]-r[0],r[3]-r[1]),a.getpixel((r[0]-15,r[1]+4)))).getbbox() is None for r in boxes) and ImageChops.difference(a.crop(rail),b.crop(rail)).getbbox() is None:
  shutil.copyfile(f,\"/tmp/qa/editor-during.png\");found=True;break
assert found;print(\"QA_STICKER_DRAW_FADE_PASS\")"
 # Actual keyboard Undo and Redo must operate on the document, not on
 # clipboard or screen crop; keep the same selected physical pixels.
 waitPreview(){ local rev=$1;for i in $(seq 1 100);do file=$(find "$XDG_RUNTIME_DIR/" -path "*/zzz-sticker-*/preview-$rev.png" -print -quit);[[ -n "$file" ]]&&break;sleep .1;done;test -s "$file";cp "$file" "/tmp/qa/revision-$rev.png"; }
 wtype -M ctrl -k z -m ctrl;waitPreview 2
 wtype -M ctrl -M shift -k z -m shift -m ctrl;waitPreview 3
 python3 -c "from PIL import Image,ImageChops; a,b,c,d=[Image.open(\"/tmp/qa/\"+n+\".png\").convert(\"RGB\") for n in [\"selection\",\"revision-2\",\"marked\",\"revision-3\"]]; assert ImageChops.difference(a,b).getbbox() is None and ImageChops.difference(c,d).getbbox() is None;print(\"QA_STICKER_UNDO_REDO_PASS\")"
 # Real text entry and confirmation, then return to prior mark set.
 qa-pointer 551 230 "$W" "$H" left;qa-pointer 220 300 "$W" "$H" left;wtype "QA Text";wtype -k Return;waitPreview 4
 wtype -M ctrl -k z -m ctrl;waitPreview 5
 python3 -c "from PIL import Image,ImageChops; a,b,c=[Image.open(\"/tmp/qa/\"+n+\".png\").convert(\"RGB\") for n in [\"marked\",\"revision-4\",\"revision-5\"]];assert ImageChops.difference(a,b).getbbox() and ImageChops.difference(a,c).getbbox() is None;print(\"QA_STICKER_TEXT_PASS\")"
 # Real Ctrl+C copies the current document; no preview or UI overlay pixels.
 wtype -M ctrl -k c -m ctrl
 for i in $(seq 1 100);do wl-paste --type image/png > /tmp/qa/copied.png 2>/dev/null&&[[ -s /tmp/qa/copied.png ]]&&break;sleep .1;done
 test -s /tmp/qa/copied.png;sleep .5
 qa-pointer 354 391 "$W" "$H" left
 for i in $(seq 1 100);do saved=$(find /tmp/qa/saved -name "screenshot-*.png" -print -quit);[[ -n "$saved" ]]&&break;sleep .1;done
 test -s "$saved";cp "$saved" /tmp/qa/saved.png
 python3 -c "from PIL import Image,ImageChops; a,b,c,d=[Image.open(\"/tmp/qa/\"+n+\".png\").convert(\"RGB\") for n in [\"selection\",\"marked\",\"copied\",\"saved\"]]; assert a.size==b.size==c.size==d.size==(400,260); original=Image.open(\"/tmp/qa/synthetic-full.png\").convert(\"RGB\").crop((120,100,520,360));assert ImageChops.difference(a,original).getbbox() is None; assert ImageChops.difference(a,b).getbbox(); assert ImageChops.difference(b,c).getbbox() is None and ImageChops.difference(b,d).getbbox() is None; print(\"QA_STICKER_PIXELS_PASS\", a.size)"
 # After actual annotation, a non-handle top border moves the crop and
 # NW corner restores the clipped mark while resizing. No mark is translated.
 qa-pointer 210 100 "$W" "$H" drag 310 150;waitPreview 6
 python3 -c "from PIL import Image,ImageChops; base=Image.open(\"/tmp/qa/synthetic-full.png\").convert(\"RGB\");base.paste(Image.open(\"/tmp/qa/marked.png\"),(120,100));out=Image.open(\"/tmp/qa/revision-6.png\").convert(\"RGB\");expected=base.crop((220,150,620,410));assert out.size==expected.size and ImageChops.difference(out,expected).getbbox() is None,(out.size,expected.size);print(\"QA_STICKER_MOVE_ANCHORED_PASS\")"
 qa-pointer 220 150 "$W" "$H" drag 120 100 & reshape_pid=$!
 for n in $(seq 1 50);do kill -0 "$reshape_pid" 2>/dev/null||break;grim "/tmp/qa/reshaping-$n.png";sleep .025;done;wait "$reshape_pid";waitPreview 7
 python3 -c "from PIL import Image;import glob,subprocess,re,shutil;found=False
for f in sorted(glob.glob(\"/tmp/qa/reshaping-*.png\")):
 im=Image.open(f).convert(\"RGB\");area=im.crop((100,95,625,415));mask=Image.new(\"L\",area.size);mask.putdata([255 if r>240 and b>240 and g<20 else 0 for r,g,b in area.getdata()]);bb=mask.getbbox()
 if not bb:continue
 cx=100+(bb[0]+bb[2])//2;top=95+bb[1];crop=im.crop((cx-60,top-27,cx+60,top-7)).resize((480,80));crop.save(\"/tmp/qa/reshape-badge-ocr.png\")
 if not shutil.which(\"tesseract\"):break
 label=subprocess.run([\"tesseract\",\"/tmp/qa/reshape-badge-ocr.png\",\"stdout\",\"--psm\",\"7\"],capture_output=True,text=True).stdout;m=re.search(r\"(\\d+)\\s*[x×]\\s*(\\d+)\\s*px\",label)
 if m and 400<int(m[1])<500 and 260<int(m[2])<310 and abs(int(m[1])-(bb[2]-bb[0]))<=2 and abs(int(m[2])-(bb[3]-bb[1]))<=2:shutil.copyfile(f,\"/tmp/qa/editor-reshaping.png\");found=True;print(\"QA_STICKER_RESHAPE_LIVE_SIZE_PASS\",m[0]);break
assert found or not shutil.which(\"tesseract\")"

 python3 -c "from PIL import Image,ImageChops; base=Image.open(\"/tmp/qa/synthetic-full.png\").convert(\"RGB\");base.paste(Image.open(\"/tmp/qa/marked.png\"),(120,100));out=Image.open(\"/tmp/qa/revision-7.png\").convert(\"RGB\");expected=base.crop((120,100,620,410));assert out.size==expected.size and ImageChops.difference(out,expected).getbbox() is None,(out.size,expected.size);print(\"QA_STICKER_RESIZE_ANCHORED_PASS\")"
 wtype -M ctrl -k z -m ctrl;waitPreview 8
 wtype -M ctrl -M shift -k z -m shift -m ctrl;waitPreview 9
 python3 -c "from PIL import Image,ImageChops; base=Image.open(\"/tmp/qa/synthetic-full.png\").convert(\"RGB\");undo=Image.open(\"/tmp/qa/revision-8.png\").convert(\"RGB\");redo=Image.open(\"/tmp/qa/revision-9.png\").convert(\"RGB\");resized=Image.open(\"/tmp/qa/revision-7.png\").convert(\"RGB\");assert ImageChops.difference(undo,base.crop((120,100,620,410))).getbbox() is None and ImageChops.difference(redo,resized).getbbox() is None;print(\"QA_STICKER_RESHAPE_UNDO_REDO_PASS\")"
 sleep .3;grim /tmp/qa/editor-reshaped.png
 # Close explicitly, reopen screenshot and drag near-full-output. Controls
 # remain inside centered bottom; no separate fullscreen action button.
 qa-pointer 469 438 "$W" "$H" left;sleep .8
 niri msg -j layers|jq -e "all(.[]; .namespace!=\"quickshell:regionSelector\")" >/dev/null
 qs -p /tmp/qa/fixture/shell.qml ipc call region screenshot
 for i in $(seq 1 100);do niri msg -j layers|jq -e "any(.[]; .namespace==\"quickshell:regionSelector\")" >/dev/null&&break;sleep .1;done
 sleep .8
 qa-pointer 1 1 "$W" "$H" drag "$((W-1))" "$((H-1))"
 for i in $(seq 1 100);do full=$(find "$XDG_RUNTIME_DIR/" -path "*/zzz-sticker-*/preview-0.png" -print -quit);[[ -n "$full" ]]&&[[ "$full" != "$preview" ]]&&break;sleep .1;done
 test -s "$full";sleep .5;grim /tmp/qa/editor-full.png;cp "$full" /tmp/qa/full-selection.png
 test "$(identify -format "%wx%h" /tmp/qa/full-selection.png)" = "$((W-2))x$((H-2))"
 # Close by the actual bottom-right action chip; Clipboard is retained.
 qa-pointer "$((W/2+104))" "$((H-31))" "$W" "$H" left;sleep .8
 niri msg -j layers|jq -e "all(.[]; .namespace!=\"quickshell:regionSelector\")" >/dev/null
 test -z "$(find "$XDG_RUNTIME_DIR/" -maxdepth 1 -type d -name "zzz-sticker-*" -print -quit)"
 grep -E "TypeError|ReferenceError|ERROR|QA_STICKER" /tmp/qa/qs.log|tail -30||true
 echo QML_STICKER_NIRI_PASS actual mouse selection, no implicit copy, pen mark, exact clipboard and save, full-output layout, close cleanup
 '
