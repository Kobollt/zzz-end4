pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Match the CLI to the running compositor. A fork may have additional
// event variants which the system niri CLI cannot deserialize.
Singleton {
    id: root
    readonly property string socketPath: Quickshell.env("NIRI_SOCKET") ?? ""
    property string executable: "niri"
    property bool ready: false
    property bool started: false
    property bool connected: false
    signal snapshotInvalidated(bool windows, bool workspaces, bool outputs)
    signal keyboardInvalidated()

    function candidateForSocket(socket) {
        const match = String(socket ?? "").match(/(?:^|\/)niri\.[^/]+\.([1-9][0-9]*)\.sock$/)
        return match ? "/proc/" + match[1] + "/exe" : ""
    }
    function validExecutable(target) {
        const name = String(target ?? "").trim().replace(/ \(deleted\)$/, "").split("/").pop()
        return /^niri(?:[-_.][a-zA-Z0-9._-]+)?$/.test(name)
    }
    function command(args) { return [root.executable, "msg", ...args] }
    function start() {
        if (started) return
        started = true
        const candidate = candidateForSocket(socketPath)
        if (!candidate) { finishProbe(""); return }
        exeProbe.command = ["readlink", "--", candidate]
        exeProbe.running = true
    }
    function finishProbe(candidate) {
        if (candidate) executable = candidate
        ready = true
        eventStream.running = true
    }
    function dispatchLine(line) {
        let event
        try { event = JSON.parse(line) } catch (_) { return }
        const keys = Object.keys(event ?? {})
        if (!keys.length) return
        if (!connected) {
            connected = true
            snapshotInvalidated(true, true, true)
            keyboardInvalidated()
        }
        // Magnification, screencast/overview state and similar events do not
        // change the window map. Never restart model queries for zoom frames.
        for (const kind of keys) {
            if (kind === "ConfigLoaded" || kind.startsWith("Output")) {
                snapshotInvalidated(true, true, true)
                if (kind === "ConfigLoaded") keyboardInvalidated()
            } else if (kind.startsWith("Window") || kind.startsWith("Workspace")) {
                snapshotInvalidated(true, true, false)
            } else if (kind.startsWith("KeyboardLayout")) {
                keyboardInvalidated()
            }
        }
    }

    Process {
        id: exeProbe
        stdout: StdioCollector { id: exeTarget }
        onExited: (code, status) => {
            const candidate = root.candidateForSocket(root.socketPath)
            root.finishProbe(code === 0 && root.validExecutable(exeTarget.text) ? candidate : "")
        }
    }
    Process {
        id: eventStream
        command: root.command(["-j", "event-stream"])
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: line => root.dispatchLine(line)
        }
        onExited: {
            root.connected = false
            reconnect.restart()
        }
    }
    Timer {
        id: reconnect
        interval: 1000
        onTriggered: if (root.started) eventStream.running = true
    }
}
