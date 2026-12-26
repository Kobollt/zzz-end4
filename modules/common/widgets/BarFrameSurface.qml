import QtQuick
import QtQuick.Shapes

// The live panel paints its own strip. The preview can paint the whole frame.
Shape {
    id: root
    required property color tint
    required property bool vertical
    required property bool opposite
    required property real thickness
    required property real rounding
    required property real barExtent
    property real paintedExtent: 0
    property bool overDock: false
    readonly property real radius: Math.max(0, Math.min(rounding,
        (width - leftInset - rightInset) / 2, (height - topInset - bottomInset) / 2))

    readonly property real edge: Math.max(thickness, barExtent)
    readonly property real leftInset: vertical && !opposite ? edge : thickness
    readonly property real rightInset: vertical && opposite ? edge : thickness
    readonly property real topInset: !vertical && !opposite ? edge : thickness
    readonly property real bottomInset: !vertical && opposite ? edge : thickness

    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        strokeWidth: -1
        fillColor: root.tint
        fillRule: ShapePath.OddEvenFill
        PathSvg {
            path: {
                const x = root.leftInset, y = root.topInset
                const w = root.width - root.rightInset, h = root.height - root.bottomInset
                if (w <= x || h <= y) return ""
                const r = root.radius
                const dx = root.vertical ? root.paintedExtent : 0
                const dy = root.vertical ? 0 : root.paintedExtent
                const outer = `M ${root.opposite ? 0 : dx} ${root.opposite ? 0 : dy} H ${root.width - (root.opposite ? dx : 0)} V ${root.height - (root.opposite ? dy : 0)} H ${root.opposite ? 0 : dx} Z `
                if (!r) return outer + `M ${x} ${y} H ${w} V ${h} H ${x} Z`
                const arc = `A ${r} ${r} 0 0 1`
                const top = `M ${x+r} ${y} H ${w-r} ${arc} ${w} ${y+r} `
                const bottom = root.overDock ? `V ${h} H ${x} `
                    : `V ${h-r} ${arc} ${w-r} ${h} H ${x+r} ${arc} ${x} ${h-r} `
                return outer + top + bottom + `V ${y+r} ${arc} ${x+r} ${y} Z`
            }
        }
    }

    // Only the two corner tiles need multisampling. Four samples keep partial
    // coverage below Hyprland's 0.79 blur threshold on the dock edge.
    Repeater {
        model: root.overDock && root.radius > 0 ? 2 : 0
        Shape {
            id: parentShape
            required property int index
            width: root.radius
            height: width
            x: index === 0 ? root.leftInset : root.width - root.rightInset - width
            y: root.height - root.bottomInset - height
            preferredRendererType: Shape.GeometryRenderer
            antialiasing: false
            layer.enabled: true
            layer.samples: 4
            ShapePath {
                strokeWidth: -1
                fillColor: root.tint
                PathSvg {
                    path: {
                        const r = root.radius
                        return parentShape.index === 0
                            ? `M 0 0 V ${r} H ${r} A ${r} ${r} 0 0 1 0 0 Z`
                            : `M ${r} 0 V ${r} H 0 A ${r} ${r} 0 0 0 ${r} 0 Z`
                    }
                }
            }
        }
    }
}
