import QtQuick
import QtQuick.Shapes

// Track and fill use one continuous capsule geometry. No independently rounded
// clipped rectangles, integer-pixel snapping or offscreen texture capture.
Shape {
    id: root
    objectName: "stickerMeter"
    required property real fraction
    required property color ink
    readonly property real targetFraction: Number.isFinite(fraction) ? Math.max(0, Math.min(1, fraction)) : 0
    property real paintedFraction: targetFraction
    readonly property real fillExtent: width * Math.max(0, Math.min(1, paintedFraction))
    property bool completed: false
    Component.onCompleted: completed = true
    antialiasing: true
    preferredRendererType: Shape.CurveRenderer

    // Animate the level, never the physical width: a new OSD opens at its real
    // value, resizing doesn't restart the motion, and repeated keys retarget it.
    Behavior on paintedFraction {
        enabled: root.completed && root.visible
        // A short monotone curve retargets from the current displayed value.
        // Unlike velocity-following animation it cannot overshoot a close target
        // when a stream of key presses suddenly reverses direction.
        NumberAnimation { duration: 105; easing.type: Easing.OutCubic }
    }

    function capsule(extent: real, thickness: real): string {
        if (extent <= 0 || thickness <= 0) return "";
        const r = Math.min(extent, thickness) / 2;
        const arc = `A ${r} ${r} 0 0 1`;
        return `M ${r} 0 H ${extent-r} ${arc} ${extent} ${r} V ${thickness-r} ${arc} ${extent-r} ${thickness} H ${r} ${arc} 0 ${thickness-r} V ${r} ${arc} ${r} 0 Z`;
    }

    ShapePath {
        strokeWidth: -1
        fillColor: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.19)
        PathSvg { path: root.capsule(root.width, root.height) }
    }
    ShapePath {
        strokeWidth: -1
        fillColor: root.fillExtent > 0 ? root.ink : "transparent"
        PathSvg { path: root.capsule(root.fillExtent, root.height) }
    }
}
