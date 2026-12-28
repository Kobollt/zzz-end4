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
    Loader {
        active: notice.waiting && !GlobalStates.screenLocked && !PolkitService.active
        sourceComponent: PanelWindow {
            implicitWidth: 384
            implicitHeight: 116
            color: "transparent"
            mask: Region {}
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:fingerprint"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            Rectangle {
                anchors.fill: parent
                anchors.margins: 6
                radius: 26
                color: "#f5111114"
                border.color: "#505054"
                border.width: 2
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 16
                    MaterialSymbol { text: "fingerprint"; iconSize: 50; color: ZzzStyle.accent }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            color: ZzzStyle.paper
                            text: Translation.tr("Fingerprint requested")
                            font { family: ZzzStyle.body; pixelSize: 19; weight: Font.Black; italic: true }
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            color: "#c5c5c8"
                            text: Translation.tr("Check the request before touching the sensor.")
                            font { family: ZzzStyle.body; pixelSize: 14 }
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }
        }
    }
}
