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
    Process { id: ipc }
    Timer {
        id: qa
        interval: 16; repeat: true; running: true
        property int stage: 0
        property int ticks: 0
        property double started: 0
        property var rowsBefore: null
        property var surfaceBefore: null
        property var search: null
        function next() { stage++; started=Date.now() }
        function check(condition, message) { if(!condition) throw new Error(message) }
        function invoke(method) {
            ipc.command=["qs","--no-color","-p","/tmp/qa/fixture/shell.qml","ipc","call","cheatsheet",method]
            ipc.running=true
        }
        function find(item, name) {
            if(!item) return null
            if(item.objectName===name) return item
            for(const child of item.children ?? []) { const match=find(child,name); if(match) return match }
            return null
        }
        function noInput() {
            check(!sheet.interactive,"sheet retains logical input")
            if(sheet.surface) {
                check(sheet.surface.WlrLayershell.keyboardFocus===WlrKeyboardFocus.None,"closing layer retains exclusive keyboard")
                check(!sheet.surface.mask.item,"closing layer retains pointer input mask")
            }
        }
        function unmounted() {
            noInput(); check(!sheet.presented && !sheet.mounted && !sheet.surface,"sheet retained hidden surface")
        }
        onTriggered: {
            if(++ticks>1000){console.log("QA_FAIL_CHEATSHEET_LIFECYCLE timeout",stage);Qt.quit();return}
            if(!Config.ready || !WM.activeWorkspace?.output || !NiriKeybinds.loaded) return
            const elapsed=Date.now()-started
            try {
                if(stage===0){
                    check(sheet.rows.length===117,"startup cache not ready")
                    rowsBefore=sheet.rows
                    invoke("toggle"); next()
                }else if(stage===1 && sheet.progress>=.999 && !sheet.transitionRunning){
                    check(sheet.opened && sheet.presented && sheet.mounted && sheet.interactive,"opening did not settle")
                    check(sheet.surface.WlrLayershell.keyboardFocus===WlrKeyboardFocus.Exclusive && !!sheet.surface.mask.item,"open input not enabled")
                    surfaceBefore=sheet.surface
                    search=find(sheet.surface.contentItem,"shortcuts-search")
                    check(!!search,"search missing")
                    search.text="Synthetic shortcut 117"
                    const editor=find(sheet.surface.contentItem,"shortcuts-editor")
                    check(!editor.active && !editor.item,"Niri created unused hidden editor")
                    NiriKeybinds.refresh();next()
                }else if(stage===2 && elapsed>=220 && !NiriKeybinds.loading){
                    check(sheet.rows===rowsBefore && NiriKeybinds.rows===rowsBefore,"unchanged refresh replaced row array")
                    check(find(sheet.surface.contentItem,"shortcuts-list").count===1,"last filtered shortcut missing")
                    invoke("toggle");next()
                }else if(stage===3 && !sheet.opened && sheet.progress<.9 && sheet.progress>.04){
                    check(sheet.mounted && sheet.presented && sheet.transitionRunning,"exit unloaded before animation")
                    noInput()
                    const progress=sheet.progress
                    sheet.togglePanel()
                    check(sheet.opened && sheet.surface===surfaceBefore && Math.abs(sheet.progress-progress)<.05,"reversal reset progress or recreated window")
                    next()
                }else if(stage===4 && elapsed>=400 && !sheet.transitionRunning){
                    check(sheet.opened && sheet.progress>=.999 && sheet.surface===surfaceBefore,"reverse did not settle")
                    check(search.text==="Synthetic shortcut 117","reversal lost current filter")
                    invoke("close");next()
                }else if(stage===5 && elapsed>=400){
                    check(!sheet.opened,"IPC close did not finish");unmounted()
                    // Cancel before asynchronous content even has a chance to map.
                    sheet.togglePanel();check(sheet.opened && sheet.mounted,"cold request not mounted")
                    sheet.togglePanel();check(!sheet.opened,"cold cancellation failed");unmounted();next()
                }else if(stage===6 && elapsed>=200){
                    unmounted();sheet.togglePanel();GlobalStates.screenLocked=true
                    check(!sheet.opened,"lock during loading retained open request");unmounted();next()
                }else if(stage===7 && elapsed>=150){
                    invoke("toggle");next()
                }else if(stage===8 && elapsed>=200){
                    check(!sheet.opened,"locked IPC reopened sheet");unmounted()
                    GlobalStates.screenLocked=false;sheet.togglePanel();next()
                }else if(stage===9 && sheet.progress>.1 && sheet.progress<.95){
                    check(sheet.presented,"missing entrance")
                    GlobalStates.screenLocked=true
                    check(!sheet.opened,"lock during entrance retained request");unmounted();next()
                }else if(stage===10 && elapsed>=200){
                    GlobalStates.screenLocked=false
                    NiriConfig.options.animations.enable=false
                    sheet.togglePanel();next()
                }else if(stage===11 && sheet.contentReady){
                    check(sheet.reducedMotion && sheet.progress===1 && !sheet.transitionRunning,"Niri disabled animation setting ignored")
                    sheet.togglePanel();unmounted()
                    NiriConfig.options.animations.enable=true
                    console.log("QA_PASS_CHEATSHEET_LIFECYCLE",12);Qt.quit()
                }
            }catch(e){console.log("QA_FAIL_CHEATSHEET_LIFECYCLE",stage,e.message);Qt.quit()}
        }
    }
}
