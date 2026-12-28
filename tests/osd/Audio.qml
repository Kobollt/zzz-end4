pragma Singleton
import QtQuick
import Quickshell
Singleton {
    id: root
    property bool ready: true
    property QtObject sink: QtObject {
        property QtObject audio: QtObject {
            property real volume: 0.18
            property bool muted: false
        }
    }
    signal sinkProtectionTriggered(string reason)
}
