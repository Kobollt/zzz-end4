import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.overview as Overview

ShellRoot {
    Overview.Cheatsheet { id: sheet }
    Overview.Overview { id: overview }
    Process { id: ipc }
    Timer {
        id: qa
        interval: 16; repeat: true; running: true
        property int stage: 0
        property int ticks: 0
        property double started: 0
        property double last: 0
        property real maxGap: 0
        property real motionGap: 0
        property var historyRows: []
        property int cycle: 0
        function next(){stage++;started=Date.now();last=started;maxGap=0;motionGap=0}
        function check(value,message){if(!value)throw new Error(message)}
        function checkWarm(panel, name){
            check(panel.visible && panel.width <= 2 && panel.height <= 2, name+" not tiny "+panel.width+"x"+panel.height)
            check(panel.exclusiveZone===0 && panel.WlrLayershell.keyboardFocus===WlrKeyboardFocus.None && panel.mask.item===null, name+" claims input")
        }
        function invoke(target,method){
            ipc.command=["qs","--no-color","-p","/tmp/qa/fixture/shell.qml","ipc","call",target,method]
            ipc.running=true
        }
        onTriggered: {
            if(++ticks>850){console.log("QA_FAIL_OVERVIEW_GPU timeout",stage);Qt.quit();return}
            if(!Config.ready || !WM.activeWorkspace?.output || !NiriKeybinds.loaded)return
            const now=Date.now();const elapsed=now-started
            maxGap=Math.max(maxGap,now-last)
            if ((stage===1 && sheet.progress>.001 && sheet.progress<.999) || (stage===3 && overview.clipboardProgress>.001 && overview.clipboardProgress<.999))
                motionGap=Math.max(motionGap,now-last)
            last=now
            try{
                if(stage===0){
                    historyRows=Array.from({length:1200},(_,i)=>(i+1)+"\tSynthetic clipboard entry "+i+" alpha")
                    Cliphist.entries=historyRows
                    Cliphist.favorites=Array.from({length:30},(_,i)=>({id:"qa"+i,type:"text",preview:"Fixture favorite "+i,text:"Fixture favorite "+i}))
                    Config.options.overview.enable=true
                    console.log("QA_PHASE shortcuts",cycle)
                    invoke("cheatsheet","toggle");next()
                }else if(stage===1 && elapsed>=700){
                    check(sheet.opened && sheet.rows.length===117 && sheet.progress>=.999,"shortcuts missing")
                    console.log("QA_GPU_RESULT shortcuts",cycle,"max_tick_gap_ms",maxGap,"motion_gap_ms",motionGap)
                    if(cycle===0) {
                        ipc.command=["grim","-o","HEADLESS-1","/tmp/qa/shot.png"];ipc.running=true;next();stage=10
                    } else {invoke("cheatsheet","close");next()}
                }else if(stage===10 && !ipc.running){
                    invoke("cheatsheet","close");next();stage=2
                }else if(stage===2 && elapsed>=400){
                    check(!sheet.opened && !sheet.mounted,"shortcuts retained")
                    console.log("QA_PHASE clipboard",cycle)
                    invoke("search","clipboardToggle");next()
                }else if(stage===3 && elapsed>=700){
                    check(GlobalStates.overviewOpen && LauncherSearch.results.length===1200 && overview.resultCount===1200,"clipboard rows missing")
                    check(overview.favoritesLoaded && overview.hasClipboardFavorites,"favorites missing")
                    console.log("QA_GPU_RESULT clipboard",cycle,"max_tick_gap_ms",maxGap,"motion_gap_ms",motionGap)
                    invoke("search","close");next()
                }else if(stage===4 && elapsed>=350){
                    check(!GlobalStates.overviewOpen && overview.resultCount===0 && !overview.favoritesLoaded,"clipboard retained")
                    if(++cycle===2){
                        checkWarm(sheet.warmSurface,"shortcuts");checkWarm(overview.warmSurface,"clipboard")
                        next();stage=11;return
                    }
                    stage=0
                }else if(stage===11 && elapsed>=1200){
                    console.log("QA_IDLE_BEGIN");next();stage=5
                }else if(stage===5 && elapsed>=1200){
                    console.log("QA_IDLE_END")
                    GlobalStates.screenLocked=true;next()
                }else if(stage===6 && elapsed>=150){
                    check(!sheet.warmSurface.visible && !overview.warmSurface.visible,"locked surfaces visible")
                    invoke("cheatsheet","toggle");next()
                }else if(stage===7 && elapsed>=150){
                    check(!sheet.opened && !sheet.mounted,"locked shortcuts opened")
                    invoke("search","clipboardToggle");next()
                }else if(stage===8 && elapsed>=150){
                    check(!GlobalStates.overviewOpen && !overview.favoritesLoaded,"locked clipboard opened")
                    GlobalStates.screenLocked=false;next()
                }else if(stage===9 && elapsed>=250){
                    checkWarm(sheet.warmSurface,"unlocked shortcuts");checkWarm(overview.warmSurface,"unlocked clipboard")
                    console.log("QA_PASS_OVERVIEW_GPU",cycle);Qt.quit()
                }
            }catch(e){console.log("QA_FAIL_OVERVIEW_GPU",stage,e.message);Qt.quit()}
        }
    }
}
