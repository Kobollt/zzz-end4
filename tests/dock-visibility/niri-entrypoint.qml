import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.services
import qs.modules.ii.dock as Dock

ShellRoot {
    LazyLoader {
        active: Config.ready
        component: Dock.Dock {}
    }
    Process { id: stateWriter }
    Timer {
        id: qa
        interval: 650
        repeat: true; running: true
        property int stage: -1
        property int ticks: 0
        function check(value, msg) { if (!value) throw new Error(msg) }
        function change(state) {
            stateWriter.command = ["/bin/sh", "-c", "printf %s \"$1\" > /tmp/qa/state/ipc-state", "sh", state]
            stateWriter.running = true
        }
        onTriggered: {
            if (++ticks > 45) { console.log("QA_FAIL_NIRI_DOCK timeout", stage, GlobalStates.frameDocks.length, WM.compositor); Qt.quit();return }
            if (!Config.ready) return
            try {
                if (stage === -1) {
                    check(WM.compositor === "niri", "wrong compositor "+WM.compositor)
                    Config.options.dock.enable = true
                    Config.options.dock.hoverToReveal = false
                    Config.options.bar.cornerStyle = 4
                } else {
                    if (GlobalStates.frameDocks.length !== 1 || !WM.backend?.windowsReady) return
                    const dock = GlobalStates.frameDocks[0]
                    const active = WM.activeWorkspaceForMonitor(dock.screen?.name)
                    if (!active) {console.log("QA_WAIT_NIRI_DOCK",dock.screen?.name,JSON.stringify(WM.workspaces));return}
                    const expected = [false,true,true,true,false,false,true,false,true,false,true][stage]
                    check(dock.visible === expected, "actual Dock.visible "+dock.visible+" expected "+expected+" active "+active.id+" windows "+JSON.stringify(WM.windowList))
                    check(dock.exclusiveZone === 0, "dock unexpectedly reserves space")
                    console.log("QA_NIRI_DOCK",stage,dock.screen?.name,active.id,dock.visible,WM.windowList.length)
                    switch(stage) {
                    case 0: change("empty"); break
                    case 1: change("floating"); break
                    case 2: change("other-workspace"); break
                    case 3: change("tiled"); break
                    case 4: change("fullscreen-float"); break
                    case 5: change("switch-workspace"); break
                    case 6: GlobalStates.screenLocked = true; break
                    case 7: GlobalStates.screenLocked = false; break
                    case 8: Config.options.dock.enable = false; break
                    case 9: Config.options.dock.enable = true; break
                    case 10: console.log("QA_PASS_NIRI_DOCK",11); Qt.quit(); return
                    }
                }
                stage++
            } catch (e) { console.log("QA_FAIL_NIRI_DOCK",stage,e.message); Qt.quit() }
        }
    }
}
