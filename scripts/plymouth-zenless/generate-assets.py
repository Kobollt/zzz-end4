#!/usr/bin/env python3
"""Original editorial dark boot assets; no runtime fonts except Plymouth's native label backend."""
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFont
import argparse, os, shutil, subprocess, tempfile

P = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--output", type=Path, default=P / "theme", help="development output only")
args = parser.parse_args()
DEST = args.output.resolve()
DEST.mkdir(parents=True, exist_ok=True)
S=2

# Render the real dock wordmark, not a second approximation of its letter
# paths. This is a development-only Qt command; initramfs needs only its PNG.
with tempfile.TemporaryDirectory(prefix="zenless-wordmark-") as temp:
    work = Path(temp)
    source = P.parents[1] / "modules/ii/dock/DockEditorialWordmark.qml"
    shutil.copyfile(source, work / "DockEditorialWordmark.qml")
    (work / "wordmark.qml").write_text('''import QtQuick
import QtQuick.Window
Window {
  width: 760; height: 284; visible: true; color: "transparent"
  DockEditorialWordmark { id: brand; anchors.fill: parent; accent: "#b9e7ae"; pale: "#f2ebd9"; ink: "#121214"; calendarSurface: "#161618" }
  Timer { interval: 400; running: true; onTriggered: brand.grabToImage(result=>{ if (!result.saveToFile(Qt.resolvedUrl("exact-brand.png"))) console.log("SAVE FAILED"); Qt.quit() }) }
}
''', encoding="utf-8")
    qml = shutil.which("qml") or "/usr/lib/qt6/bin/qml"
    env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software")
    env.pop("QT_SCALE_FACTOR", None)
    subprocess.run([qml, str(work / "wordmark.qml")], env=env, check=True, timeout=10)
    shutil.copyfile(work / "exact-brand.png", DEST / "brand.png")
INK='#171819'; BLACK='#101111'; PAPER='#f2ebd9'; MINT='#b9e7ae'; GRAPHITE='#222322'; CARD='#292b28'; MUTED='#b4b8ac'
def font(face,px):
 p,i=subprocess.check_output(['fc-match','-f','%{file}\n%{index}',face],text=True).splitlines();return ImageFont.truetype(p,round(px*S),index=int(i))
F=lambda n:font('Inter Display:style=Black Italic',n)
B=lambda n:font('Inter:style=Bold',n)
R=lambda n:font('Inter:style=Medium',n)
def sc(a):return tuple(round(x*S) for x in a)
def new(w,h,c=(0,0,0,0)):return Image.new('RGBA',(w*S,h*S),c)
def rect(d,a,c):d.rectangle(sc(a),fill=c)
def rr(d,a,r,c,o=None,w=1):d.rounded_rectangle(sc(a),round(r*S),fill=c,outline=o,width=round(w*S))
def line(d,a,c,w=1):d.line(sc(a),fill=c,width=round(w*S))
def poly(d,pts,c):d.polygon([sc(p) for p in pts],fill=c)
def txt(d,p,s,f,c,anchor='lm'):d.text(sc(p),s,font=f,fill=c,anchor=anchor)
def dots(d,x,y,cols,rows,spacing,col,r=.75):
 for i in range(cols):
  for j in range(rows):
   X,Y=x+i*spacing,y+j*spacing;d.ellipse(sc((X-r,Y-r,X+r,Y+r)),fill=col)

# Background: the paper editorial arrangement, re-inked graphite. The
# header/footer and registration geometry are independent from prompt state.
im=new(1280,832,GRAPHITE);d=ImageDraw.Draw(im)
rect(d,(0,0,1280,94),INK);rect(d,(0,768,1280,832),INK)
poly(d,[(0,94),(349,94),(289,160),(0,160)],'#282a28')
dots(d,29,183,25,66,8,'#2c2e2a',.9);dots(d,1065,128,24,71,8,'#2c2e2a',1)
line(d,(0,94,1280,94),'#353833');line(d,(0,768,1280,768),'#353833')
im.convert('RGB').save(DEST/'setup.png',optimize=True)

# Stage 01 tile: matches the chosen B layout exactly. Clip the pastel
# angular header to the rounded silhouette, so no sharp corner protrudes.
im=new(337,403);d=ImageDraw.Draw(im);rr(d,(1,1,335,401),14,INK,'#42463f',1.25)
header=new(337,403);hd=ImageDraw.Draw(header);poly(hd,[(1,1),(336,1),(336,107),(1,159)],MINT)
mask=Image.new('L',im.size);ImageDraw.Draw(mask).rounded_rectangle(sc((1,1,335,401)),radius=28,fill=255)
header.putalpha(ImageChops.multiply(header.getchannel('A'),mask));im.alpha_composite(header)
d=ImageDraw.Draw(im);txt(d,(22,59),'01',F(76),BLACK);txt(d,(28,217),'DISK',F(66),PAPER);txt(d,(28,285),'UNLOCK',F(65),MINT)
line(d,(28,329,309,329),'#51534c');txt(d,(28,350),'STEP 01 / 02',B(14),PAPER);txt(d,(28,374),'BEFORE SYSTEM LOGIN',B(11),'#a1a39a')
im.save(DEST/'caption.png',optimize=True)

# Main card static lettering rendered with actual Inter, not backend font
# approximations. The prompt, password bullets, free text and backend errors
# are deliberately absent here and supplied only by Plymouth callbacks.
im=new(577,403);d=ImageDraw.Draw(im);rr(d,(1,1,575,401),14,CARD,'#555a51',1.7)
poly(d,[(26,25),(179,25),(165,54),(12,54)],MINT);txt(d,(95,40),'DISK ACCESS',B(12),BLACK,'mm')
txt(d,(30,107),'Unlock your disk',F(40),PAPER);txt(d,(32,153),'The system disk is encrypted.',R(19),MUTED)
rr(d,(30,220,547,290),12,BLACK,'#596255',1.4)
rr(d,(500,232,535,278),7,MINT)
ax,ay=517.5,255;line(d,(ax+6,ay-7,ax+6,ay+2,ax-8,ay+2),BLACK,1.7);line(d,(ax-3,ay-3,ax-8,ay+2,ax-3,ay+7),BLACK,1.7)
line(d,(31,321,546,321),'#42463f')
im.save(DEST/'panel.png',optimize=True)

im=new(16,16);d=ImageDraw.Draw(im);d.ellipse(sc((3,3,13,13)),fill=PAPER);im.save(DEST/'bullet.png',optimize=True)
