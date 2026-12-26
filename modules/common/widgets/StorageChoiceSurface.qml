import QtQuick
import qs.modules.common

// The actual Storage tile treatment, shared with Options. No animated
// geometry/ripple; the 105 ms tint transition is the original Storage cue.
Rectangle {
    id: root
    property bool selected: false
    property bool hovered: false
    property bool pressed: false
    property bool hoverSelect: true
    property bool focusOutline: false
    property bool motionEnabled: true
    property int animationDuration: 105
    property color restingColor: ZzzStyle.tile
    readonly property bool highlighted: selected || (hovered && hoverSelect)
    readonly property color foreground: highlighted ? ZzzStyle.ink : ZzzStyle.paper
    readonly property color secondaryForeground: highlighted ? ZzzStyle.ink : ZzzStyle.muted
    radius: 14
    color: highlighted ? (pressed ? Qt.darker(ZzzStyle.accent, 1.10) : ZzzStyle.accent) : hovered ? Qt.lighter(restingColor, 1.12) : restingColor
    border.width: focusOutline ? 2 : 0
    border.color: focusOutline ? ZzzStyle.paper : "transparent"
    Behavior on color {
        enabled: root.motionEnabled
        ColorAnimation { duration: root.animationDuration }
    }
}
