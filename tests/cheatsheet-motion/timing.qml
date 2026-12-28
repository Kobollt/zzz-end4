import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.ii.overview as Overview

ShellRoot {
    Overview.Cheatsheet { id: sheet }
    Timer {
        id: qa
        interval: 16; repeat: true; running: true
        property int cycle: 0
        property int stage: 0
        property double began: 0
        property double last: 0
        property real maxGap: 0
        property real callCost: 0
        property real presentationMs: -1
        property real settleMs: -1
        property int ticks: 0
        readonly property bool optimized: sheet.progress !== undefined
        onTriggered: {
            if (++ticks > 1200) { console.log("QA_FAIL_CHEATSHEET_TIMING timeout",cycle,stage);Qt.quit();return }
            const now=Date.now()
            if (!Config.ready || !WM.activeWorkspace?.output) return
            if(stage===0){
                began=Date.now(); last=began; maxGap=0; presentationMs=-1; settleMs=-1
                // Same toggle entry point used by the compositor's IPC/global shortcut.
                sheet.togglePanel(); callCost=Date.now()-began; stage=1
            } else if(stage===1){
                maxGap=Math.max(maxGap,now-last);last=now
                if(optimized && presentationMs<0 && sheet.presented) presentationMs=now-began
                if(optimized && settleMs<0 && sheet.progress>=.999 && !sheet.transitionRunning) settleMs=now-began
                if(now-began>=750){
                    if(!sheet.opened || sheet.rows.length!==117){console.log("QA_FAIL_CHEATSHEET_TIMING rows",sheet.rows.length);Qt.quit();return}
                    if(optimized && (presentationMs<0 || settleMs<0)){console.log("QA_FAIL_CHEATSHEET_TIMING never settled");Qt.quit();return}
                    console.log("QA_CHEATSHEET_TIMING",cycle,"call_ms",callCost,"max_tick_gap_ms",maxGap,"present_ms",presentationMs,"settle_ms",settleMs)
                    sheet.togglePanel();began=Date.now();stage=2
                }
            }else if(stage===2 && now-began>=450){
                if(sheet.opened || (optimized && sheet.mounted)){console.log("QA_FAIL_CHEATSHEET_TIMING close retained");Qt.quit();return}
                if(++cycle===5){console.log("QA_PASS_CHEATSHEET_TIMING",cycle);Qt.quit();return}
                stage=0
            }
        }
    }
}
