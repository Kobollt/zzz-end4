import QtQuick

MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.NoButton
    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
}