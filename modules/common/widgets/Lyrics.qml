pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

Item {
    id: root

    property color textColor: "white"
    property color activeColor: "white"
    property color dimColor: Qt.rgba(1, 1, 1, 0.35)
    property color indicatorColor: Appearance.colors.colPrimaryContainer
    property color indicatorShapeColor: Appearance.colors.colOnPrimaryContainer
    property int textAlignment: Text.AlignLeft

    property var lyricPlayer: LyricsService.activePlayer
    readonly property bool shared: lyricPlayer === LyricsService.activePlayer
    readonly property var sourceSession: shared ? LyricsService : local
    LyricsSession {
        id: local
        player: root.lyricPlayer
        requested: root.visible && !root.shared
    }
    readonly property bool watchShared: shared && visible
    property bool registered: false
    function updateViewer(on) {
        if (registered === on) return
        registered = on
        LyricsService.viewers += on ? 1 : -1
    }
    onWatchSharedChanged: updateViewer(watchShared)
    Component.onCompleted: updateViewer(watchShared)
    Component.onDestruction: updateViewer(false)
    function restartLyrics() {
        if (shared) LyricsService.restartLyrics()
        else if (local.status === "ok") local.sync()
        else if (local.status === "error") local.restart()
    }
    implicitWidth: 200
    implicitHeight: 200

    ColumnLayout {
        anchors.fill: parent
        spacing: 4

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: sourceSession.status === "loading"
            MaterialLoadingIndicator {
                anchors.centerIn: parent
                loading: visible
                colBg: root.indicatorColor
                colShape: root.indicatorShapeColor
                implicitSize: 48
            }
        }
        Text {
            Layout.fillWidth: true
            visible: !["ok","plain","loading"].includes(sourceSession.status)
            text: sourceSession.status === "error" ? Translation.tr("Could not load lyrics") : Translation.tr("Lyrics unavailable")
            color: root.textColor; horizontalAlignment: root.textAlignment; wrapMode: Text.Wrap
        }
        Flickable {
            id: plainView
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: sourceSession.status === "plain"
            clip: true; contentHeight: plain.implicitHeight
            onVisibleChanged: if (visible) contentY=0
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            StyledText {
                id: plain
                width: plainView.width-12
                text: sourceSession.plainText; textFormat: Text.PlainText
                color: root.textColor; horizontalAlignment: root.textAlignment; wrapMode: Text.Wrap
            }
        }
        SyncedLyricsView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.sourceSession.status === "ok"
            lines: root.sourceSession.lines
            activeLine: root.sourceSession.index
            alignment: root.textAlignment
            highlight: root.activeColor
            foreground: root.textColor
            pixelSize: Appearance.font.pixelSize.normal
            seekable: !!root.lyricPlayer?.canControl && !!root.lyricPlayer?.canSeek
            onSeek: seconds => {
                const player = root.lyricPlayer
                if (seekable && player && player.canControl && player.canSeek)
                    player.position = player.length > 0 ? Math.min(player.length, seconds) : seconds
            }
        }
    }
}
