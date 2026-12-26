import QtQuick
import QtQuick.Shapes

// A small static knockout plate. It has real alpha holes for the lettering,
// not a flat dark Text item or an expensive image/shader capture. A second
// static black silhouette sits directly under the actual alpha-cut letters.
// The two planes imitate a recessed, printed game-menu plaque.
Item {
    id: root
    property string fontFamily: "Inter Display Black"
    property string fontStyle: "italic"
    property color insetColor: "#000000"
    property color accent: "#c6ee77"
    readonly property real leftSlant: 29
    readonly property real rightSlant: 32
    readonly property real scaleDesign: Math.min(width / 190, height / 82)
    Accessible.role: Accessible.StaticText
    Accessible.name: "Shell Zenless"
    implicitWidth: 190
    implicitHeight: 82

    onAccentChanged: face.requestPaint()
    onFontFamilyChanged: face.requestPaint()
    onFontStyleChanged: face.requestPaint()
    // Opaque inset exists only within the slanted title silhouette.
    Shape {
        id: insetBacking
        anchors.fill: parent
        ShapePath {
            fillColor: root.insetColor
            strokeWidth: -1
            startX: root.leftSlant; startY: 0
            PathLine { x: root.width; y: 0 }
            PathLine { x: root.width-root.rightSlant; y: root.height }
            PathLine { x: 0; y: root.height }
            PathLine { x: root.leftSlant; y: 0 }
        }
    }
    Canvas {
        id: face
        anchors.fill: parent
        antialiasing: true
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onAvailableChanged: if (available) requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)
            if (width <= 0 || height <= 0) return
            ctx.fillStyle = root.accent
            ctx.beginPath()
            ctx.moveTo(root.leftSlant, 0)
            ctx.lineTo(width, 0)
            ctx.lineTo(width - root.rightSlant, height)
            ctx.lineTo(0, height)
            ctx.closePath()
            ctx.fill()
            ctx.save()
            ctx.clip()
            const s = root.scaleDesign
            const cx = width / 2
            ctx.textAlign = "center"
            ctx.textBaseline = "middle"
            ctx.lineJoin = "round"
            function carve(text, px, cy, span) {
                // Heavy italic, then optically condense the two lines to a
                // shared bold title width. Font is a legitimate installed OFL
                // Inter Display family, not a purported copy of the game font.
                ctx.font = root.fontStyle + " 900 " + Math.max(1,Math.round(px*s)) + "px '" + root.fontFamily + "'"
                const measured = Math.max(1,ctx.measureText(text).width)
                const sx = Math.min(1.05,span*s/measured)
                ctx.save()
                ctx.translate(cx,cy)
                ctx.scale(sx,1)
                ctx.textAlign = "center"
                ctx.textBaseline = "middle"
                ctx.globalCompositeOperation = "source-over"
                ctx.lineWidth = Math.max(.9,1.5*s)
                ctx.strokeStyle = Qt.darker(root.accent,2.4)
                ctx.strokeText(text,0,-.40*s)
                ctx.lineWidth = Math.max(.7,1.2*s)
                ctx.strokeStyle = Qt.lighter(root.accent,1.29)
                ctx.strokeText(text,0,.60*s)
                ctx.globalCompositeOperation = "destination-out"
                ctx.fillStyle = "#ffffffff"
                ctx.fillText(text,0,0)
                ctx.restore()
            }
            carve("SHELL", 40, height/2-17.5*s, 126)
            carve("ZENLESS", 35, height/2+22*s, 130)
            ctx.globalCompositeOperation = "source-over"
            ctx.fillStyle = Qt.darker(root.accent,2.15)
            ctx.fillRect(cx-40*s,height/2-1.6*s,80*s,2.8*s)
            ctx.fillStyle = Qt.lighter(root.accent,1.3)
            ctx.fillRect(cx-40*s,height/2+1.2*s,80*s,.8*s)
            ctx.globalCompositeOperation = "destination-out"
            ctx.fillStyle = "#ffffffff"
            ctx.fillRect(cx-40*s,height/2-.8*s,80*s,1.7*s)
            ctx.restore()
        }
    }
}
