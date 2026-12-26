import QtQuick

// A broad ink shutter, adapted from the SDDM video-to-gear swap.
// The accent registrations belong to the moving opaque plate, not free
// travelling stripes. The plate covers the entire bounded stage at phase .5,
// then exposes the incoming surface. Reverse uses the same geometry.
Item {
    id: root
    required property var motion
    property color accent: "#e4ad55"
    readonly property string variant: motion.variant
    readonly property real phase: motion.stage(0, 1)
    readonly property bool vertical: variant === "wallpapers"
    readonly property bool backwards: variant === "storage" || variant === "wallpapers"
    readonly property real skew: variant === "storage" ? 12 : variant === "more" ? 15 : -15
    readonly property real coverage: shutter.width
    readonly property real travel: shutterAxis.width / 2
        + (Math.abs(Math.cos(skew * Math.PI / 180)) * shutter.width
        + Math.abs(Math.sin(skew * Math.PI / 180)) * shutter.height) / 2 + 2
    visible: motion.edgeOpacity > 0.001 && !motion.reducedMotion
    enabled: false
    clip: true

    Item {
        id: shutterAxis
        anchors.centerIn: parent
        width: root.vertical ? root.height : root.width
        height: root.vertical ? root.width : root.height
        rotation: root.vertical ? 90 : 0

        Rectangle {
            id: shutter
            width: parent.width + parent.height * 0.55
            height: Math.max(parent.height * 2, parent.height + parent.width * 0.55)
            y: (parent.height - height) / 2
            x: (parent.width - width) / 2 + (root.phase - .5) * 2 * root.travel * (root.backwards ? -1 : 1)
            rotation: root.skew
            color: "#101012"

            // Keep the relative SDDM 24/5/12 registration hierarchy, with
            // bounded physical widths for small menus.
            readonly property real unit: Math.max(.45, Math.min(1, Math.min(shutterAxis.width / 940, shutterAxis.height / 620)))
            Rectangle { width: 24 * shutter.unit; height: parent.height; color: root.accent }
            Rectangle { x: 35 * shutter.unit; width: 5 * shutter.unit; height: parent.height; color: root.accent }
            Rectangle { anchors.right: parent.right; width: 12 * shutter.unit; height: parent.height; color: root.accent }
        }
    }
}
