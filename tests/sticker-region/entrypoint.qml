import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.regionSelector as Region
ShellRoot {
    Region.RegionSelector { id: selector }
    Timer {
        interval: 200;repeat:true;running:true
        onTriggered: {
            if(!Config.ready||!Quickshell.screens.length)return
            Config.options.screenSnip.savePath="/tmp/qa/saved"
            Config.options.regionSelector.targetRegions.content=false
            console.log("QA_STICKER_READY",Quickshell.screens[0].name,JSON.stringify(WM.monitorGeometry(Quickshell.screens[0])))
            stop()
        }
    }
}
