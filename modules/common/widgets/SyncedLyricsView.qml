pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

Flickable {
    id: view
    property var lines: []
    property int activeLine: -1
    property bool seekable: false
    property color highlight: "white"
    property color foreground: "#cccccf"
    property int alignment: Text.AlignLeft
    property int pixelSize: 16
    property string typeface: "Inter Display"
    property bool browsing: false
    property int revision: 0
    property bool initialized: false
    signal seek(real seconds)

    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick
    contentHeight: stack.implicitHeight + height
    contentWidth: width
    ScrollBar.vertical: ScrollBar {
        id: bar
        focusPolicy: Qt.NoFocus
        policy: ScrollBar.AsNeeded
        onPressedChanged: if (pressed) view.browse(); else resume.restart()
    }
    function browse() {
        glide.stop()
        browsing = true
        resume.restart()
    }
    function centerLine() {
        if (!visible || browsing || !rows.count || height <= 0) return
        stack.forceLayout()
        const row = rows.itemAt(Math.max(0, activeLine))
        if (!row) return
        const destination = row.y + row.height/2
        glide.stop()
        if (!initialized) {
            contentY = destination
            initialized = true
        } else {
            glide.from = contentY
            glide.to = destination
            glide.restart()
        }
    }
    function resetView() {
        glide.stop()
        resume.stop()
        cancelFlick()
        browsing = false
        initialized = false
        Qt.callLater(centerLine)
    }
    onMovementStarted: browse()
    onMovementEnded: if (browsing) resume.restart()
    onActiveLineChanged: Qt.callLater(centerLine)
    onHeightChanged: Qt.callLater(centerLine)
    onVisibleChanged: resetView()
    onLinesChanged: { revision++; resetView() }
    Component.onCompleted: Qt.callLater(centerLine)
    Timer {
        id: resume
        interval: 4000
        onTriggered: {
            if (view.moving || bar.pressed) { restart(); return }
            view.browsing = false
            view.centerLine()
        }
    }
    NumberAnimation {
        id: glide
        target: view; property: "contentY"
        duration: 340; easing.type: Easing.InOutCubic
    }
    Column {
        id: stack
        width: view.width - 12
        y: view.height / 2
        onImplicitHeightChanged: Qt.callLater(view.centerLine)
        Repeater {
            id: rows
            model: view.visible ? view.lines : []
            delegate: Item {
                id: row
                required property int index
                required property var modelData
                objectName: "lyricRow-" + index
                width: stack.width
                height: Math.max(view.pixelSize * 1.85, words.implicitHeight + 10)
                readonly property bool current: index === view.activeLine
                readonly property bool actionable: view.seekable && Number.isFinite(modelData.time) && modelData.time >= 0
                Rectangle {
                    anchors.fill: parent; radius: 7
                    color: view.highlight
                    opacity: pointer.pressed ? .2 : pointer.containsMouse ? .10 : 0
                    Behavior on opacity { NumberAnimation { duration: 110 } }
                }
                Text {
                    id: words
                    anchors.verticalCenter: parent.verticalCenter
                    x: 4; width: parent.width-8
                    horizontalAlignment: view.alignment
                    text: row.modelData.text || "♪"
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    font { family: view.typeface; pixelSize: view.pixelSize; weight: Font.DemiBold }
                    transformOrigin: view.alignment === Text.AlignHCenter ? Item.Center : Item.Left
                    scale: row.current ? 1 : .94
                    color: row.current ? view.highlight : view.foreground
                    opacity: row.current || pointer.containsMouse ? 1 : view.browsing ? .88 : .56
                    Behavior on color { ColorAnimation { duration: 260 } }
                    Behavior on scale { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                }
                MouseArea {
                    id: pointer
                    anchors.fill: parent
                    enabled: row.actionable
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    property int pressedRevision: -1
                    onPressed: { pressedRevision = view.revision; view.browse() }
                    onClicked: {
                        if (!row.actionable || pressedRevision !== view.revision) return
                        resume.stop()
                        view.browsing = false
                        view.seek(row.modelData.time)
                    }
                }
            }
        }
    }
}
