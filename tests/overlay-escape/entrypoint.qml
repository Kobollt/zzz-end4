import QtQuick
import QtQuick.Controls
import QtQuick.Window
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.overview as O
import qs.modules.ii.settings as S
import qs.modules.ii.wallpaperSelector as W
import qs.modules.ii.sidebarRight as R
import qs.modules.ii.sidebarLeft as L

ShellRoot {
    FloatingWindow {
        id: app
        visible: true; width: 300; height: 200
        TextField { anchors.centerIn: parent; focus: true; text: "Synthetic foreground" }
    }
    O.Cheatsheet { id: sheet }
    O.Overview { id: overview }
    S.Settings { id: settings }
    W.WallpaperSelector { id: walls }
    R.SidebarRight { id: right }
    L.SidebarLeft { id: left }
    Process {
        id: commands
        stderr: SplitParser { onRead: data => console.log("QA_CMD_ERR",data) }
        onExited: (exitCode, exitStatus) => console.log("QA_CMD_EXIT",exitCode,exitStatus)
    }
    Timer {
        id: qa
        interval: 60; repeat: true; running: true
        property int stage: 0
        property int ticks: 0
        property double started: 0
        property bool failed: false
        property int clipboardCycle: 0
        function next(){stage++;started=Date.now()}
        function run(args){commands.command=args;commands.running=true}
        function ipc(target,method){run(["qs","--no-color","-p","/tmp/qa/fixture/shell.qml","ipc","call",target,method])}
        function key(name){run(["wtype","-s","150","-k",name,"-s","150"])}
        function combo(keyName){run(["wtype","-s","150","-M","ctrl","-k",keyName,"-m","ctrl","-s","150"])}
        function type(text){run(["wtype","-s","150",text,"-s","150"])}
        function result(name,ok){console.log("QA_ESCAPE",name,ok?"PASS":"FAIL");failed=failed||!ok}
        onTriggered: {
            if(++ticks>450){console.log("QA_FAIL_ESCAPE timeout",stage);Qt.quit();return}
            if(!Config.ready || !WM.activeWorkspace?.output || !NiriKeybinds.loaded)return
            const elapsed=Date.now()-started
            if(stage===0){
                Cliphist.entries=["1\tSynthetic clipboard","2\tSynthetic second"]
                Cliphist.favorites=[{id:"fixture",type:"text",preview:"Synthetic favorite",text:"Synthetic favorite"}]
                ipc("search","clipboardToggle");next()
            }else if(stage===1 && elapsed>700){
                console.log("QA_FOCUS clipboard",overview.warmSurface.WlrLayershell.keyboardFocus,overview.warmSurface.contentItem.Window.active,overview.warmSurface.contentItem.Window.activeFocusItem,app.contentItem.Window.active)
                if(clipboardCycle===1) {key("Down");next();stage=20}
                else if(clipboardCycle===2) {key("Right");next();stage=20}
                else {key("Escape");next()}
            }else if(stage===20 && elapsed>400){
                const item=overview.warmSurface.contentItem.Window.activeFocusItem
                result(clipboardCycle===1?"history-focus":"favorite-focus", clipboardCycle===1?!!item?.entry:!!item?.modelData && item.modelData.id==="fixture")
                key("Escape");next();stage=2
            }else if(stage===2 && elapsed>350){
                result("clipboard-"+clipboardCycle,!GlobalStates.overviewOpen)
                if(GlobalStates.overviewOpen)ipc("search","close")
                result("clipboard-focus-release-"+clipboardCycle,overview.warmSurface.WlrLayershell.keyboardFocus===WlrKeyboardFocus.None && app.contentItem.Window.active)
                next()
            }else if(stage===3 && elapsed>300){
                if(++clipboardCycle<3) {ipc("search","clipboardToggle");next();stage=1}
                else {ipc("cheatsheet","toggle");next()}
            }else if(stage===4 && elapsed>700){
                console.log("QA_FOCUS shortcuts",sheet.warmSurface.contentItem.Window.active,sheet.warmSurface.contentItem.Window.activeFocusItem,app.contentItem.Window.active);key("Escape");next()
            }else if(stage===5 && elapsed>350){
                result("shortcuts",!sheet.opened)
                if(sheet.opened)ipc("cheatsheet","close");next()
            }else if(stage===6 && elapsed>350){
                ipc("settings","open");next()
            }else if(stage===7 && elapsed>750){
                combo("f");next();stage=21
            }else if(stage===21 && elapsed>400){
                type("Frame");next();stage=22
            }else if(stage===22 && elapsed>400){
                key("Escape");next();stage=23
            }else if(stage===23 && elapsed>400){
                result("options-search-first-escape",GlobalStates.settingsOpen)
                key("Escape");next();stage=8
            }else if(stage===8 && elapsed>350){
                result("options",!GlobalStates.settingsOpen)
                if(GlobalStates.settingsOpen)ipc("settings","close");next()
            }else if(stage===9 && elapsed>500){
                GlobalStates.wallpaperSelectorOpen=true;next()
            }else if(stage===10 && elapsed>1600){
                key("Escape");next()
            }else if(stage===11 && elapsed>350){
                result("wallpapers",!GlobalStates.wallpaperSelectorOpen)
                GlobalStates.wallpaperSelectorOpen=false
                next()
            }else if(stage===12 && elapsed>500){
                ipc("sidebarRight","open");next();stage=30
            }else if(stage===30 && elapsed>700){
                key("Escape");next();stage=31
            }else if(stage===31 && elapsed>400){
                result("sidebar-right",!GlobalStates.sidebarRightOpen)
                GlobalStates.sidebarRightOpen=false
                ipc("sidebarLeft","open");next();stage=32
            }else if(stage===32 && elapsed>700){
                key("Escape");next();stage=33
            }else if(stage===33 && elapsed>400){
                result("sidebar-left",!GlobalStates.sidebarLeftOpen)
                GlobalStates.sidebarLeftOpen=false
                next();stage=34
            }else if(stage===34 && elapsed>500){
                left.pin=true
                ipc("sidebarLeft","open");next();stage=35
            }else if(stage===35 && elapsed>500){
                result("pinned-sidebar-does-not-steal-focus",app.contentItem.Window.active)
                GlobalStates.sidebarLeftOpen=false
                left.pin=false
                next();stage=36
            }else if(stage===36 && elapsed>400){
                ipc("search","clipboardToggle");next();stage=13
            }else if(stage===13 && elapsed>500){
                GlobalStates.screenLocked=true;next()
            }else if(stage===14 && elapsed>300){
                result("locked-overlay-no-input",!GlobalStates.overviewOpen && !overview.warmSurface.visible && overview.warmSurface.WlrLayershell.keyboardFocus===WlrKeyboardFocus.None)
                ipc("search","clipboardToggle");next()
            }else if(stage===15 && elapsed>300){
                result("locked-ipc-rejected",!GlobalStates.overviewOpen)
                GlobalStates.screenLocked=false
                console.log(failed?"QA_FAIL_ESCAPE":"QA_PASS_ESCAPE");Qt.quit()
            }
        }
    }
}
