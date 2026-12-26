pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import qs.services

Singleton {
    id: root
    readonly property MprisPlayer activePlayer: MprisController.activePlayer
    readonly property int before: 3
    readonly property alias lines: session.lines
    readonly property alias index: session.index
    readonly property alias slots: session.slots
    readonly property alias status: session.status
    readonly property alias plainText: session.plainText
    readonly property alias source: session.source
    property int viewers: 0
    LyricsSession { id: session; player: root.activePlayer; requested: root.viewers > 0 }
    function restartLyrics() {
        if (viewers === 0) return
        if (!["ok","plain","loading"].includes(status)) session.restart()
        else if (status==="ok") session.sync()
    }
}
