import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.services

ShellRoot {
    id: root
    readonly property string payload: "Synthetic notification · Копирование\nquotes: ' \" $() \\ ; &\n"
    property int completions: 0
    property bool copied: false
    property int stage: 0

    ClipboardTextCopy {
        id: copyJob
        onFinished: value => {
            root.copied = value
            root.completions++
        }
    }

    Timer {
        interval: 100
        repeat: true
        running: true
        property int ticks: 0
        function check(value, message) { if (!value) throw new Error(message) }
        onTriggered: {
            if (++ticks > 120) { console.log("QA_FAIL_NOTIFICATION_CLIPBOARD timeout", root.stage); Qt.quit(); return }
            if (!Config.ready) return
            try {
                if (root.stage === 0) {
                    root.stage = 1
                    copyJob.copy(root.payload)
                } else if (root.stage === 1 && root.completions === 1 && !Cliphist.refreshInFlight) {
                    check(root.copied, "actual Wayland clipboard copy failed")
                    check(Cliphist.entries.length === 1 && Cliphist.entries[0].includes("Synthetic notification"), "fresh history missing")
                    root.stage = 2
                    Cliphist.refresh()
                    Cliphist.refresh()
                    copyJob.copy(root.payload)
                } else if (root.stage === 2 && root.completions === 2 && !Cliphist.refreshInFlight) {
                    check(root.copied, "repeat copy failed")
                    check(Cliphist.entries.length === 1, "history duplicate or refresh race")
                    root.stage = 3
                    copyJob.copy("")
                } else if (root.stage === 3 && root.completions === 3) {
                    check(!root.copied, "empty notification claimed success")
                    check(Cliphist.entries.length === 1, "empty copy changed history")
                    root.stage = 4
                    Cliphist.cliphistBinary = "false"
                    copyJob.copy(root.payload)
                } else if (root.stage === 4 && root.completions === 4) {
                    check(!root.copied, "history write failure reported success")
                    check(Cliphist.entries.length === 1, "failed copy erased last good view")
                    console.log("QA_PASS_NOTIFICATION_CLIPBOARD")
                    Qt.quit()
                }
            } catch (e) {
                console.log("QA_FAIL_NOTIFICATION_CLIPBOARD", root.stage, e.message)
                Qt.quit()
            }
        }
    }
}
