import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

Button {
    id: control
    property color foreground: ZzzStyle.paper
    Layout.preferredHeight: 42
    Layout.minimumWidth: 80
    horizontalPadding: 16
    verticalPadding: 0
    PointingHandInteraction {}
    contentItem: Text {
        text: control.text
        color: control.foreground
        font.bold: true
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    background: Rectangle { radius: 12; color: control.hovered ? ZzzStyle.controlHover : ZzzStyle.tile }
}
