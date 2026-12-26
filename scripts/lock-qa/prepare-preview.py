"""Generate the actual preview helper QML with synthetic local assets and mock SDDM."""
import sys
import importlib.util
import shutil
from pathlib import Path
from unittest.mock import patch
from PIL import Image, ImageDraw

root=Path(__file__).resolve().parents[2]
out=Path(sys.argv[1])
theme=out/"synthetic-theme"
(theme/"Backgrounds").mkdir(parents=True,exist_ok=True)
(theme/"Assets"/"icons").mkdir(parents=True,exist_ok=True)
image=Image.new("RGB",(1280,720),(22,18,28))
draw=ImageDraw.Draw(image)
for y in range(720):
    draw.line((0,y,1280,y),fill=(34+int(y*.07),24+int(y*.02),31+int(y*.05)))
# Sharp, synthetic edges on the right let pixel tests distinguish real blur
# from a setting that changes only zoom or layer state.
for x in range(960, 1220, 20):
    draw.rectangle((x,240,x+9,600), fill=(240,240,240))
image.save(theme/"Backgrounds"/"laying.png")
shutil.copyfile(root/"assets/icons/equipment.png",theme/"Assets"/"icons"/"equipment.png")
Image.new("RGB",(64,64),(35,38,44)).save(theme/"Assets"/"icons"/"avatar.png")
(theme/"Components").symlink_to("/usr/share/sddm/themes/zzz-sddm-theme/Components")
spec=importlib.util.spec_from_file_location("opts",root/"scripts/sddm-options.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m);m.THEME=theme
for name, video, blur, samples in (("preview", 0, 0, 30), ("intro-preview", 1, 1, 30), ("blur-preview", 0, 1, 30), ("low-preview", 0, 1, 5), ("single-preview", 0, 1, 1)):
    draft=out/name;draft.mkdir(exist_ok=True)
    m.prepare(draft,{"clockPlate":1,"language":"ru_RU","video":video,"blurEnabled":blur,"blurSamples":samples,"blurZoom":100,"blurRadius":100,"photo":0,"background":0,"follow":0,"autoAccent":0},True)
    with patch.object(m.subprocess,"call",return_value=0):m.preview(draft)
    main=draft/"Main.qml"
    s=main.read_text()
    # The synthetic fixture must not access the real session cache or video.
    s=s.replace('"file:///var/lib/zzz-end4/1001/session.ini"','Qt.resolvedUrl("FakeSession.ini")')
    s=s.replace('source: Qt.resolvedUrl(root.introVideoPath)','source: ""')
    (draft/"FakeSession.ini").write_text("[General]\naccent=#ff8457\n")
    main.write_text(s)
