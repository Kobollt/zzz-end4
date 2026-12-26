"""Copy the actual shared player presentation with synthetic palette-only singletons.

No live Config, Directories, MPRIS, account, artwork cache, session or auth.
Only existing widget source and harmless mock palette/animation values.
"""
from pathlib import Path
import re
import sys

def prepare_player(root:Path,out:Path):
    out.mkdir(parents=True,exist_ok=True)
    pattern=r'^import (?:qs(?:\.[\w.]+)?|Quickshell(?:\.[\w.]+)?)\s*$'
    names="SyncedLyricsView PlayerControls RippleButton StyledText MaterialSymbol StyledImage StyledSlider StyledProgressBar WavyLine StyledToolTip StyledToolTipContent".split()
    files=[root/"modules/common/widgets"/(name+".qml") for name in names]
    files += [root/"modules/ii/lock/LockMediaCard.qml",root/"modules/common/models/AdaptedMaterialScheme.qml"]
    for path in files:
        text=re.sub(pattern,'import "."',path.read_text(),flags=re.M)
        (out/path.name).write_text(text)
    for name in ('ColorUtils','StringUtils'):
        text=(root/"modules/common/functions"/(name+".qml")).read_text().replace('import Quickshell','import QtQuick').replace('Singleton {','QtObject {',1)
        (out/(name+".qml")).write_text(text)
    (out/"media-preview-cover.svg").write_bytes((root/"modules/ii/lock/media-preview-cover.svg").read_bytes())
    (out/'qmldir').write_text('singleton Appearance 1.0 Appearance.qml\nsingleton GlobalStates 1.0 GlobalStates.qml\nsingleton ZzzStyle 1.0 ZzzStyle.qml\nsingleton ColorUtils 1.0 ColorUtils.qml\nsingleton StringUtils 1.0 StringUtils.qml\n')
    (out/'Appearance.qml').write_text('pragma Singleton\nimport QtQuick\nQtObject {\n id: app\n property Component numberAnim: Component { NumberAnimation { duration: 100 } }\n property Component colorAnim: Component { ColorAnimation { duration: 100 } }\n property var animation: ({elementMoveFast:{numberAnimation:numberAnim,colorAnimation:colorAnim,velocity:8,bezierCurve:[0.2,0,0,1,1,1]},elementMoveEnter:{numberAnimation:numberAnim,type:Easing.OutCubic}})\n property var animationCurves: ({standardDecel:[0,0,0,1,1,1]})\n property var rounding: ({verysmall:7,small:9,normal:13,full:999,unsharpen:2})\n property var font: ({family:{main:"Inter Display",numbers:"Inter Display",iconMaterial:"Material Symbols Rounded"},variableAxes:{main:{},numbers:{}},pixelSize:{large:17,small:15,smaller:12,huge:22}})\n property var colors: ({colLayer0:"#24242a",colLayer1:"#383840",colLayer1Hover:"#494952",colLayer1Active:"#55555e",colPrimary:"#ff8457",colPrimaryHover:"#ffa78b",colPrimaryActive:"#f49068",colPrimaryContainer:"#603d36",colOnLayer0:"#f6f5ee",colOnLayer1:"#dedad7",colSecondary:"#c7a6a0",colSecondaryContainer:"#77554e",colSecondaryContainerHover:"#93746d",colSecondaryContainerActive:"#a6867f",colOutlineVariant:"#555",colTooltip:"#333",colOnTooltip:"#fff"})\n property var m3colors: ({darkmode:true,m3onBackground:"#eee",m3primary:"#ff8457",m3secondaryContainer:"#77554e",m3onSecondaryContainer:"#fff4ed",m3onPrimary:"#171318"})\n}\n')
    (out/'GlobalStates.qml').write_text('pragma Singleton\nimport QtQuick\nQtObject { property bool sidebarRightOpen: false }\n')
    (out/'ZzzStyle.qml').write_text('pragma Singleton\nimport QtQuick\nQtObject { readonly property string body: "Inter Display" }\n')

if __name__=="__main__":
    prepare_player(Path(__file__).resolve().parents[2],Path(sys.argv[1]))
