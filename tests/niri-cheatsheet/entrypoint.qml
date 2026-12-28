import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.overview as Overview

ShellRoot {
    Overview.Cheatsheet { id: sheet }
    Process { id: command }
    Timer {
        id: qa
        interval: 180
        repeat: true; running: true
        property int stage: -1
        property int ticks: 0
        property double started: 0
        function next() { stage++; started=Date.now() }
        function check(condition, message) { if (!condition) throw new Error(message) }
        function invoke(method) {
            command.command = ["qs", "--no-color", "-p", "/tmp/qa/fixture/shell.qml", "ipc", "call", "cheatsheet", method]
            command.running = true
        }
        onTriggered: {
            if (++ticks > 80) { console.log("QA_FAIL_NIRI_CHEATSHEET timeout", stage); Qt.quit(); return }
            if (!Config.ready || !WM.activeWorkspace?.output) return
            const elapsed=Date.now()-started
            try {
                if (stage === -1) {
                    check(WM.compositor === "niri", "wrong compositor")
                    check(sheet.isNiri && !sheet.supportsEditing, "wrong service/editor")
                    invoke("toggle"); next()
                } else if (stage === 0 && elapsed >= 800) {
                    check(sheet.opened, "IPC toggle did not open sheet")
                    check(sheet.invokedOn === "headless", "wrong monitor: " + sheet.invokedOn)
                    check(sheet.rows.length === 4, "wrong rows: " + JSON.stringify(sheet.rows))
                    check(sheet.rows.some(b => b.chord === "SUPER + A" && b.comment === "Toggle terminal scratchpad"), "scratchpad not loaded")
                    check(sheet.rows.some(b => b.chord === "SUPER + Slash" && b.comment === "Toggle shortcuts"), "cheatsheet bind missing")
                    check(NiriKeybinds.error === "", NiriKeybinds.error)
                    invoke("toggle"); next()
                } else if (stage === 1 && elapsed >= 450) {
                    check(!sheet.opened, "IPC toggle did not close")
                    command.command = ["sh", "-c", "printf 'binds { Mod+A { close-window; }; }\\n' > /tmp/qa/config/niri/binds.kdl"]
                    command.running = true; next()
                } else if (stage === 2 && elapsed >= 400) {
                    invoke("toggle"); next()
                } else if (stage === 3 && elapsed >= 800) {
                    check(sheet.opened && sheet.rows.length === 2, "reopen did not refresh rows")
                    check(sheet.rows.some(b => b.chord === "SUPER + A" && b.comment === "Close window"), "changed binding not refreshed")
                    GlobalStates.screenLocked = true; next()
                } else if (stage === 4 && elapsed >= 400) {
                    check(!sheet.opened, "lock did not close sheet")
                    invoke("toggle"); next()
                } else if (stage === 5 && elapsed >= 400) {
                    check(!sheet.opened, "sheet opened on locked screen")
                    console.log("QA_PASS_NIRI_CHEATSHEET", 6); Qt.quit()
                }
            } catch (e) { console.log("QA_FAIL_NIRI_CHEATSHEET", stage, e.message); Qt.quit() }
        }
    }
}
