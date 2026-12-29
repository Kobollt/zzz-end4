import QtQuick
import Quickshell
import qs.modules.ii.dock as Dock

// Compare exact old layer composition against the optimized opaque image
// with the production SVG and the same aspect-crop/decoder/physical scale.
ShellRoot {
    FloatingWindow {
        id: window
        visible: true; width: 1100; height: 750
        Dock.DockOverlayMotion { id: motion; reducedMotion: true; requested: true }
        Dock.DockOverlayBackdrop {
            id: art
            anchors.fill: parent
            motion: motion
            decodeWidth: 1920
            artworkSource: "file:///tmp/qa/legacy.svg"
            darken: "#45080a0c"
        }
        Timer {
            interval: 200; repeat: true; running: true
            property int stage: 0
            property int ticks: 0
            onTriggered: {
                if (++ticks > 45) {console.log("QA_FAIL_ARTWORK timeout"); Qt.quit();return}
                if (!art.artReady) return
                if(stage===0){
                    stage=1
                    art.grabToImage(result=>{
                        if(!result.saveToFile("/tmp/qa/legacy.png")){console.log("QA_FAIL_ARTWORK legacy capture");Qt.quit();return}
                        art.artworkSource="file:///tmp/qa/project/modules/ii/settings/OptionsBackdrop.svg"
                        art.precompositedArtwork=true
                        stage=2
                    })
                }else if(stage===2 && art.opaqueArtReady){
                    stage=3
                    art.grabToImage(result=>{
                        if(!result.saveToFile("/tmp/qa/baked.png")){console.log("QA_FAIL_ARTWORK baked capture");Qt.quit();return}
                        console.log("QA_PASS_ARTWORK",art.width,art.height);Qt.quit()
                    })
                }
            }
        }
    }
}
