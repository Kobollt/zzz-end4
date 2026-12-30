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
    property color restingColor: ZzzStyle.menuCard
    readonly property bool highlighted: selected || (hovered && hoverSelect)
    readonly property color foreground: highlighted ? ZzzStyle.accent : ZzzStyle.paper
    readonly property color secondaryForeground: highlighted ? ZzzStyle.paper : ZzzStyle.muted
    radius: ZzzStyle.menuRadius
    color: highlighted ? (hovered || pressed ? ZzzStyle.menuHighlight : ZzzStyle.menuSelection) : hovered ? ZzzStyle.menuHover : restingColor
    border.width: focusOutline ? 2 : 0
    border.color: focusOutline ? ZzzStyle.paper : "transparent"
    Behavior on color {
        enabled: root.motionEnabled
        ColorAnimation { duration: root.animationDuration }
    }
}
