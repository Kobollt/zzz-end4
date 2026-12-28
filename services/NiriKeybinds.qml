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
    readonly property string configPath: FileUtils.trimFileProtocol(`${Directories.config}/niri/config.kdl`)

    function refresh() {
        if (reader.running) return
        reader.running = true
    }

    Process {
        id: reader
        command: ["python3", "-B", Quickshell.shellPath("scripts/niri/get_keybinds.py"), "--path", root.configPath]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    root.rows = data.rows ?? []
                    root.error = data.error ?? ""
                } catch (e) {
                    root.rows = []
                    root.error = "Could not read the Niri shortcut configuration"
                }
            }
        }
    }
}
