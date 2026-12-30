import QtQuick
import QtQuick.Controls
import qs.modules.common.widgets

Button {
    id: root
    implicitWidth: 80
    implicitHeight: 44
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: text
    property bool motionEnabled: true
    property real hoverProgress: hovered ? 1 : 0
    Behavior on hoverProgress {
        enabled: root.motionEnabled
        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
    }
    HoverHandler { enabled: root.enabled; cursorShape: Qt.PointingHandCursor }
    background: MenuBackSurface {
        hot: root.hovered || root.down
        hoverProgress: root.hoverProgress
        keyboardFocus: root.activeFocus
    }
    contentItem: Item {}
}
