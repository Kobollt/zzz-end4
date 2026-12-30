import QtQuick
import qs.modules.common
import qs.modules.common.widgets

Rectangle {
    id: face
    property bool hot: false
    property bool keyboardFocus: false
    radius: height / 2
    color: hot ? ZzzStyle.menuHover : ZzzStyle.menuCard
    border.width: keyboardFocus ? 2 : 1
    border.color: keyboardFocus ? ZzzStyle.accent : ZzzStyle.menuEdge
    MaterialSymbol {
        anchors.centerIn: parent
        iconSize: 26
        text: "undo"
        color: face.hot || face.keyboardFocus ? ZzzStyle.accent : ZzzStyle.paper
    }
}
