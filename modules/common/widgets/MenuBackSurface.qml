import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property bool hot: false
    property bool keyboardFocus: false
    property real hoverProgress: hot ? 1 : 0
    Behavior on hoverProgress { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    Shape {
        id: shape
        anchors.fill: parent
        ShapePath {
            strokeColor: "#ba2b18"
            strokeWidth: root.keyboardFocus ? 4 : 2 + root.hoverProgress
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            fillColor: Qt.rgba(0,0,0,.35+.15*root.hoverProgress)
            startX: 0; startY: 1
            PathLine { x: shape.width-shape.height/2; y: 1 }
            PathCubic { x: shape.width-shape.height/2; y: shape.height-1; control1X: shape.width+2; control1Y: 1; control2X: shape.width+2; control2Y: shape.height-1 }
            PathLine { x: 18; y: shape.height-1 }
            PathLine { x: 0; y: 1 }
        }
    }
    Item {
        anchors.fill: parent
        Shape {
            anchors.centerIn: parent
            width: 512; height: 512
            scale: 32/512
            transformOrigin: Item.Center
            ShapePath {
                strokeWidth: -1
                fillColor: root.keyboardFocus ? "#ff3b22" : root.hot ? "#e9341e" : "#ba2b18"
                PathSvg { path: "M 10 194 C 10 187 12 181 17 176 L 113 78 C 130 61 153 71 154 94 L 154 151 L 352 151 C 435 151 493 218 480 298 C 469 365 413 412 346 412 L 265 412 C 240 412 221 393 221 369 C 221 345 240 326 265 326 L 348 326 C 378 326 399 305 399 276 C 399 247 378 230 348 230 L 154 230 L 154 276 C 153 299 130 309 113 292 L 17 197 C 12 192 10 188 10 194 Z" }
            }
        }
    }
}
