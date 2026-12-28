pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Scope {
    id: root
    readonly property bool busy: copyProc.running
    property string pendingText: ""
    signal finished(bool copied)

    function copy(text) {
        if (root.busy) return
        const payload = String(text ?? "")
        if (!payload.length) {
            root.finished(false)
            return
        }
        root.pendingText = payload
        copyProc.stdinEnabled = true
        copyProc.running = true
    }

    Process {
        id: copyProc
        command: ["bash", Quickshell.shellPath("scripts/clipboard/copy-text.sh"), Cliphist.cliphistBinary]
        onStarted: {
            // Avoid putting notification contents into process arguments/logs.
            copyProc.write(root.pendingText)
            root.pendingText = ""
            copyProc.stdinEnabled = false
        }
        onExited: (exitCode, exitStatus) => {
            root.pendingText = ""
            const success = exitCode === 0 && exitStatus === 0
            if (success) Cliphist.refresh()
            root.finished(success)
        }
    }
}
