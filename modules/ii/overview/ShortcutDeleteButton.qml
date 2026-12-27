import QtQuick
import QtQuick.Controls
import qs.modules.common
import qs.modules.common.widgets

RoundButton {
    id: control
    implicitWidth: 32; implicitHeight: 32
    padding: 0
    Accessible.name: "Delete shortcut"
    ToolTip.visible: hovered
    ToolTip.text: "Delete shortcut"
    PointingHandInteraction {}
    background: Rectangle { radius: 10; color: control.hovered ? "#ff9990" : "#402629" }
    contentItem: MaterialSymbol {
        text: "delete"
        iconSize: 19
        color: control.hovered ? ZzzStyle.ink : "#ff9990"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
}
