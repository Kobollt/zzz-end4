import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Passive fprintd status only. The requesting program keeps its own PAM
// conversation, keyboard focus and authentication result.
Scope {
    id: notice
    property bool waiting: false
    function update(line) {
        if (line.includes("VerifyStatus") || line.includes("no owner")
                || /'finger-needed': <false>/.test(line)) {
            expiry.stop()
            waiting = false
        } else if (line.includes("Device.VerifyFingerSelected") || /'finger-needed': <true>/.test(line)) {
            waiting = true
            expiry.restart()
        }
    }
    Timer { id: expiry; interval: 30000; onTriggered: notice.waiting = false }
    Process {
        running: true
        command: ["sh", "-c", "command -v fprintd-list >/dev/null && exec gdbus monitor --system --dest net.reactivated.Fprint"]
        stdout: SplitParser { onRead: line => notice.update(line) }
        onExited: notice.waiting = false
    }
    Timer { id: linger; interval: 150 }
    onWaitingChanged: {
        if (waiting) linger.stop()
        else if (!GlobalStates.screenLocked && !PolkitService.active) linger.restart()
    }
    Loader {
        active: (notice.waiting || linger.running) && !GlobalStates.screenLocked && !PolkitService.active
        sourceComponent: PanelWindow {
            implicitWidth: 416
            implicitHeight: 128
            color: "transparent"
            mask: Region {}
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:fingerprint"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            FingerprintCard {
                anchors.centerIn: parent
                showing: notice.waiting
            }
        }
    }
}
