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
    // Keep the genuine verification indicator inside an already active Polkit
    // dialog, without ever carrying that request into a passive overlay.
    readonly property bool waiting: polkitState.waiting
    FingerprintNoticeState {
        id: polkitState
        suppressed: GlobalStates.screenLocked || !PolkitService.active
    }
    FingerprintNoticeState {
        id: state
        suppressed: GlobalStates.screenLocked || PolkitService.active
    }
    Process {
        running: true
        command: ["sh", "-c", "command -v fprintd-list >/dev/null && exec gdbus monitor --system --dest net.reactivated.Fprint"]
        stdout: SplitParser { onRead: line => {
            state.update(line)
            polkitState.update(line)
        } }
        onExited: {
            state.clear()
            polkitState.clear()
        }
    }
    Loader {
        active: state.showing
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
                showing: state.waiting
            }
        }
    }
}
