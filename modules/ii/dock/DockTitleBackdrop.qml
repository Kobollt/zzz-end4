import QtQuick
import QtQuick.Shapes

// Native static geometry: retain the ordinary dark dock strip but leave a
// hole in its exact emblem polygon. No full-size offscreen texture/mask and
// no wallpaper decoding. The small plate owns its opaque black inset backing.
Item {
    id: root
    required property Item emblem
    property color backdropColor: "#E0000000"
    clip: true
    Shape {
        anchors.fill: parent
        ShapePath {
            strokeWidth: -1
            fillRule: ShapePath.OddEvenFill
            fillColor: root.backdropColor
            startX: 0; startY: 0
            PathLine { x: root.width; y: 0 }
            PathLine { x: root.width; y: root.height }
            PathLine { x: 0; y: root.height }
            PathLine { x: 0; y: 0 }
            PathMove { x: root.emblem.x + root.emblem.leftSlant; y: root.emblem.y }
            PathLine { x: root.emblem.x + root.emblem.width; y: root.emblem.y }
            PathLine { x: root.emblem.x + root.emblem.width - root.emblem.rightSlant; y: root.emblem.y + root.emblem.height }
            PathLine { x: root.emblem.x; y: root.emblem.y + root.emblem.height }
            PathLine { x: root.emblem.x + root.emblem.leftSlant; y: root.emblem.y }
        }
    }
}
