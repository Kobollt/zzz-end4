import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.regionSelector as Region
ShellRoot {
    Region.RegionSelector { id: selector }
    LazyLoader {
        id: copyFixture
        active: false
        component: Region.RegionSelection {
            screen: Quickshell.screens[0]
            onDismiss: console.log("QA_COPY_DISMISS")
        }
    }
    Timer {
        interval: 200
        repeat: true
        running: true
        property int ticks: 0
        property int stage: 0
        onTriggered: {
            if (++ticks > 80) { console.log("QA_REGION_FAIL timeout",stage); Qt.quit();return }
            if (!Config.ready || !WM.activeWorkspace?.output || !Quickshell.screens.length) return
            if(stage===0) {
                Config.options.screenSnip.savePath=""
                console.log("QA_REGION_READY",Quickshell.screens[0].name,JSON.stringify(WM.monitorGeometry(Quickshell.screens[0])))
                stage=1
            } else if(stage===1 && GlobalStates.regionSelectorOpen) {
                console.log("QA_REGION_IPC_OPEN")
                stage=2; ticks=0
            } else if(stage===2 && ticks>6) {
                GlobalStates.regionSelectorOpen=false
                copyFixture.active=true
                stage=3; ticks=0
            } else if(stage===3 && copyFixture.item?.preparationDone) {
                const s=copyFixture.item
                console.log("QA_REGION_PREPARED",s.monitorScale,s.screenshotPath)
                s.dragStartX=10; s.dragStartY=10; s.draggingX=110; s.draggingY=90
                s.mouseButton=Qt.LeftButton
                s.snip(); stage=4; ticks=0
            } else if(stage===4 && copyFixture.item?.stickerEditor) {
                // The selection itself must no longer change the clipboard.
                copyFixture.item.stickerEditor.exportAction("copy")
                stage=5; ticks=0
            } else if(stage===5 && copyFixture.item?.stickerEditor?.status.length>0 && ticks>3) {
                copyFixture.active=false
                console.log("QA_REGION_PASS")
                Qt.quit()
            }
        }
    }
}
