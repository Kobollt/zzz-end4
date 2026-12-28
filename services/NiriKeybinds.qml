pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

Singleton {
    id: root

    property var rows: []
    property string error: ""
    property bool loaded: false
    readonly property bool loading: reader.running
    property bool refreshPending: false
    property string rowsSignature: "[]"
    readonly property string configPath: FileUtils.trimFileProtocol(`${Directories.config}/niri/config.kdl`)

    function refresh() {
        if (reader.running) {
            root.refreshPending = true
            return
        }
        root.refreshPending = false
        reader.running = true
    }

    Process {
        id: reader
        command: ["python3", "-B", Quickshell.shellPath("scripts/niri/get_keybinds.py"), "--path", root.configPath]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    const rows = data.rows ?? []
                    const signature = JSON.stringify(rows)
                    // A fresh read of unchanged shortcuts must not rebuild
                    // all category tabs and visible GridView delegates.
                    if (signature !== root.rowsSignature) {
                        root.rowsSignature = signature
                        root.rows = rows
                    }
                    root.error = data.error ?? ""
                } catch (e) {
                    if (root.rowsSignature !== "[]") {
                        root.rowsSignature = "[]"
                        root.rows = []
                    }
                    root.error = "Could not read the Niri shortcut configuration"
                }
                root.loaded = true
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (!root.loaded && exitCode !== 0) {
                root.loaded = true
                root.error = "Could not read the Niri shortcut configuration"
            }
            if (root.refreshPending) Qt.callLater(root.refresh)
        }
    }
}
