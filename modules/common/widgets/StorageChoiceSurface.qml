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
    property bool optionsStyle: false
    readonly property var tokens: optionsStyle ? ZzzStyle.options : ZzzStyle
    property color restingColor: root.tokens.menuCard
    readonly property bool highlighted: selected || (hovered && hoverSelect)
    readonly property color foreground: highlighted ? root.tokens.accent : root.tokens.paper
    readonly property color secondaryForeground: highlighted ? root.tokens.paper : root.tokens.muted
    radius: root.tokens.menuRadius
    color: highlighted ? (hovered || pressed ? root.tokens.menuHighlight : root.tokens.menuSelection) : hovered ? root.tokens.menuHover : restingColor
    border.width: focusOutline ? 2 : 0
    border.color: focusOutline ? root.tokens.paper : "transparent"
    Behavior on color {
        enabled: root.motionEnabled
        ColorAnimation { duration: root.animationDuration }
    }
}
