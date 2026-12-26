"""Extract and exercise the exact live SddmConfig preview with synthetic assets."""
from pathlib import Path
import sys
import shutil
from PIL import Image,ImageDraw
root=Path(__file__).resolve().parents[2]
d=Path(sys.argv[1])
d.mkdir(exist_ok=True,parents=True)
for name in ("AccessFace.qml","AccessStrings.js","MediaSelection.js","GearMask.js","ClockPlate.qml","SessionBar.qml","LockMediaCard.qml"):
    shutil.copyfile(root/"modules/ii/lock"/name,d/name)
from prepare_player_fixture import prepare_player
prepare_player(root,d)
widgets=d/"imports/qs/modules/common/widgets"
widgets.mkdir(parents=True,exist_ok=True)
shapes=widgets/"shapes"
shapes.mkdir(exist_ok=True)
(widgets/"qmldir").write_text("module qs.modules.common.widgets\nMaterialShape 1.0 MaterialShape.qml\n")
(shapes/"qmldir").write_text("module qs.modules.common.widgets.shapes\nShapeCanvas 1.0 ShapeCanvas.qml\n")
shutil.copyfile(root/"modules/common/widgets/MaterialShape.qml",widgets/"MaterialShape.qml")
shutil.copyfile(root/"modules/common/widgets/shapes/ShapeCanvas.qml",shapes/"ShapeCanvas.qml")
for name in ("material-shapes.js","geometry","graphics","shapes"):
    (shapes/name).symlink_to(root/"modules/common/widgets/shapes"/name)
theme=d/"theme";(theme/"Assets/icons").mkdir(parents=True)
shutil.copyfile(root/"assets/icons/equipment.png",theme/"Assets/icons/equipment.png")
im=Image.new("RGB",(1920,1080));draw=ImageDraw.Draw(im)
for y in range(1080):
    draw.line((0,y,1920,y),fill=(int(15+y*.09),int(70+y*.07),int(85+y*.11)))
draw.ellipse((1110,220,1700,810),fill=(142,63,29))
draw.rectangle((1600,0,1919,1079),fill=(60,132,88))
im.save(d/"wall.png")
s=(root/"modules/ii/settings/pages/SddmConfig.qml").read_text()
a=s.index("        Rectangle {\n            id: frame")
b=s.index("\n    ColumnLayout {\n        visible: !page.lockTab",a)
stage=s[a:b]
assert stage.rstrip().endswith("}")
# Remove only the frame's Layout context, use the test host width instead.
stage=stage.replace("Layout.fillWidth: true","width: page.width - 48\n            height: implicitHeight\n            x: 24; y: 24",1)
for old,new in (("MprisController.players","page.players"),("Config.","config."),("Translation.","translation."),
    ("SystemInfo.username",'"Demo"'),
    ('((WM.compositor === "niri" ? NiriXkb.currentLayoutCode : HyprlandXkb.currentLayoutCode) || "US").toUpperCase()', '"US"')):
    stage=stage.replace(old,new)
stage=stage.replace("../../lock/media-preview-cover.svg", "media-preview-cover.svg")
header="""import "MediaSelection.js" as MediaSelection
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import QtTest
Rectangle {
    id: page
    width: 828; height: 565
    color: "#b1a390"
    property var players: [({identity:"mpv"})]
    property bool lockTab: false
    property int loginClockPlate: 1
    property bool loginBlurEnabled: false
    property int loginBlurSamples: 20
    property int loginBlurZoom: 110
    property int loginBlurRadius: 100
    property bool usePhoto: false
    readonly property bool previewRetained: visible
    property bool autoAccent: false
    property string accent: "#ff8457"
    property url still: Qt.resolvedUrl("wall.png")
    property string theme: Qt.resolvedUrl("theme/").toString()
    property string photo: ""
    property bool useWall: true
    onLockTabChanged: entrance.restart()
    QtObject { id: palette; property color accent: "#ff8457" }
    QtObject { id: rotationTime; property int value: 285 }
    QtObject { id: translation; property string languageCode: "en_US"; function tr(v) { return languageCode==="ru_RU" && v==="Preview" ? "Предпросмотр" : v } }
    QtObject { id: config
        property QtObject options: QtObject {
            property QtObject lock: QtObject {
                property bool showPhoto: false
                property int clockPlate: 0
                property int gearTime: 285
                property bool materialShapeChars: true
                property bool showMpv: true
                property QtObject blur: QtObject {
                    property bool enable: false
                    property real extraZoom: 1.15
                    property int radius: 32
                    property int size: 12
                }
            }
        }
    }
"""
# Leave original stage and real media geometry; only host config is synthetic.
footer="""
    TestCase {
        name: "RoundingPreview"; when: windowShown
        function capture(tab,w,tag) {
            page.width=w+48;page.lockTab=tab
            translation.languageCode=tab?"ru_RU":"en_US"
            wait(350)
            compare(frame.width,w); compare(frame.radius,12);
            verify(frame.inset>=Math.ceil(frame.radius*(1-Math.SQRT1_2)));
            fuzzyCompare(previewStage.x,frame.inset,.1);fuzzyCompare(previewStage.y,frame.inset,.1)
            fuzzyCompare(previewStage.width*previewStage.scale,frame.previewWidth,.1)
            fuzzyCompare(previewStage.height*previewStage.scale,frame.height-2*frame.inset,1)
            verify(!frame.layer.enabled);verify(!previewStage.layer.enabled)
            compare(sample.clockPlate,tab?0:1)
            const c=grabImage(page);c.save(Qt.resolvedUrl(tag+".png").toString().slice(7))
            mouseClick(previewStage,previewStage.width*.25,previewStage.height*.3)
            tryCompare(sample,"count",1,500)
            sample.count=0
        }
        function test_login_blur_matches_settings() {
            const wall=findChild(previewStage,"accessPreviewWallpaper")
            verify(wall)
            page.lockTab=false
            page.loginBlurEnabled=true;page.loginBlurZoom=125;page.loginBlurSamples=40
            compare(wall.blurEnabled,true)
            compare(wall.scale,1.25)
            compare(wall.blurSamples,40)
            fuzzyCompare(wall.blurRadius,18,.01)
            compare(wall.layer.enabled,page.GraphicsInfo.api!==GraphicsInfo.Software)
            page.loginBlurSamples=5
            compare(wall.blurSamples,5)
            compare(wall.layer.enabled,page.GraphicsInfo.api!==GraphicsInfo.Software)
            page.loginBlurSamples=1
            compare(wall.blurSamples,1)
            compare(wall.layer.enabled,false)
            page.loginBlurSamples=5
            page.lockTab=true
            compare(wall.blurEnabled,false)
            compare(wall.scale,1)
            page.lockTab=false
            compare(wall.blurEnabled,true)
            compare(wall.scale,1.25)
            page.loginBlurEnabled=false
            compare(wall.scale,1)
        }
        function test_player_switch() {
            const clock=findChild(sample,"accessClock")
            const card=findChild(page,"lockMediaCard")
            for(const tab of [true,false]){
                page.lockTab=tab
                for(const enabled of [false,true]){
                    config.options.lock.showMpv=enabled
                    compare(card.visible,tab && enabled)
                    fuzzyCompare(clock.x+clock.width/2,960,.51)
                    tryCompare(sample,"splitProgress",tab && enabled ? 1 : 0,900)
                    fuzzyCompare(sample.centerX,(tab && enabled) ? 528 : 960,.1)
                    fuzzyCompare(card.width,528,.1)
                }
            }
        }
        function test_missing_player() {
            page.lockTab=true
            config.options.lock.showMpv=true
            page.players=[]
            tryCompare(sample,"splitProgress",0,900)
            compare(sample.centerX,960)
            page.players=[({identity:"mpv"})]
            tryCompare(sample,"splitProgress",1,900)
        }
        function test_style_switch() {
            for(let style=0;style<3;style++){
                page.lockTab=false
                page.loginClockPlate=style
                compare(findChild(sample,"accessClock").mode,style)
                page.lockTab=true
                config.options.lock.clockPlate=(style+1)%3
                compare(findChild(sample,"accessClock").mode,(style+1)%3)
            }
            page.loginClockPlate=1
            config.options.lock.clockPlate=0
        }
        function test_tabs_and_widths(){
            capture(false,780,"login-wide");capture(true,780,"lock-wide")
            capture(false,480,"login-narrow");capture(true,480,"lock-narrow")
        }
    }
}
"""
(d/"tst_frame.qml").write_text(header+stage+footer)
