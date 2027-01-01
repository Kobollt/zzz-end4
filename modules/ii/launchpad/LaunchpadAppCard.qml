import QtQuick

// One rounded geometry, with the outline above all inner artwork. A plain
// Rectangle.clip clips to a square bounding box, not Rectangle.radius.
Item {
    id: root
    property bool selected: false
    property bool hovered: false
    property bool roundIcon: false
    property bool selectedLabelSolid: false
    property color selectedLabelInk: "#0b0b0c"
    property bool italicLabels: true
    property real cornerRadius: 19
    property color normalColor: "#24262b"
    property color hoverColor: "#3a3c42"
    property color selectedColor: "#39302d"
    property color labelColor: "#111317"
    property color edgeColor: "#35ffffff"
    property color accent: "#ff8457"
    property color paper: "#f4f1e9"
    property string appName: ""
    property url iconSource: ""
    property string bodyFont: "Sans"
    property string displayFont: "Sans"
    readonly property real radius: Math.min(cornerRadius,width/2,height/2)
    readonly property real labelInset: 3
    readonly property color ink: selected ? selectedColor : hovered ? hoverColor : normalColor
    Rectangle {
        id: face
        anchors.fill: parent
        radius: root.radius
        color: root.ink
        Behavior on color { ColorAnimation { duration: 130 } }
        Image {
            id: appIcon
            objectName: "appCardIcon"
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -11
            width: Math.max(1, Math.min(56, parent.height - 38))
            height: width
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
            mipmap: true
            source: root.iconSource
            visible: !roundedIcon.supported
        }
        // A stale opaque SyncSound PNG is clipped to a true alpha mask.
        // Unlike painting corners over it, this preserves the frosted face's
        // existing transparency. One small CPU raster, no shader/FBO per tile.
        Canvas {
            id: roundedIcon
            anchors.fill: appIcon
            readonly property bool supported: root.roundIcon && root.iconSource.toString().startsWith("file:")
            property url rasterUrl: ""
            property real dpr: Math.max(1,Screen.devicePixelRatio)
            visible: supported
            antialiasing: true
            function reload() {
                if (!available) return
                const next=supported ? root.iconSource.toString() : ""
                if (rasterUrl.toString()!==next) {
                    if (rasterUrl.toString()) unloadImage(rasterUrl)
                    rasterUrl=next
                }
                if (next && !isImageLoaded(rasterUrl) && !isImageLoading(rasterUrl) && !isImageError(rasterUrl))
                    loadImage(rasterUrl,Qt.size(Math.ceil(width*dpr),Math.ceil(height*dpr)))
                requestPaint()
            }
            onAvailableChanged: if (available) reload()
            onSupportedChanged: Qt.callLater(reload)
            onWidthChanged: Qt.callLater(reload)
            onHeightChanged: Qt.callLater(reload)
            onDprChanged: Qt.callLater(reload)
            onImageLoaded: requestPaint()
            Connections { target: root; function onIconSourceChanged() { Qt.callLater(roundedIcon.reload) } }
            Connections { target: appIcon; function onStatusChanged() { roundedIcon.requestPaint() } }
            onPaint: {
                const c=getContext("2d"),w=width,h=height,r=Math.min(w,h)*.225
                c.clearRect(0,0,w,h)
                if (!supported || !rasterUrl.toString() || !isImageLoaded(rasterUrl)) return
                c.save();c.beginPath();c.moveTo(r,0);c.lineTo(w-r,0);c.quadraticCurveTo(w,0,w,r)
                c.lineTo(w,h-r);c.quadraticCurveTo(w,h,w-r,h);c.lineTo(r,h);c.quadraticCurveTo(0,h,0,h-r)
                c.lineTo(0,r);c.quadraticCurveTo(0,0,r,0);c.closePath();c.clip()
                const aspect=appIcon.implicitHeight>0 ? appIcon.implicitWidth/appIcon.implicitHeight : 1
                const dw=Math.min(w,h*aspect),dh=dw/Math.max(.001,aspect)
                c.drawImage(rasterUrl.toString(),(w-dw)/2,(h-dh)/2,dw,dh);c.restore()
            }
        }
        Text {
            anchors.centerIn: appIcon
            visible: appIcon.status === Image.Error || appIcon.status === Image.Null
            text: (root.appName || "?").slice(0, 2).toUpperCase()
            color: root.paper
            font { family: root.displayFont; pixelSize: 28; italic: true }
        }
        Rectangle {
            id: labelBacking
            objectName: "appCardLabel"
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: root.labelInset }
            height: Math.min(24, Math.max(1,parent.height-root.labelInset*2))
            radius: Math.max(0,Math.min(root.radius-root.labelInset,height/2))
            color: root.selected ? (root.selectedLabelSolid ? root.accent : Qt.tint(root.labelColor, Qt.rgba(root.accent.r,root.accent.g,root.accent.b,.14))) : root.labelColor
            Behavior on color { ColorAnimation { duration: 130 } }
            Text {
                anchors { fill: parent; leftMargin: 5; rightMargin: 5 }
                text: root.appName
                color: root.selected ? (root.selectedLabelSolid ? root.selectedLabelInk : root.accent) : root.paper
                font.family: root.bodyFont
                font.pixelSize: 13
                minimumPixelSize: 11
                fontSizeMode: Text.HorizontalFit
                font.bold: true
                font.italic: root.italicLabels
                elide: Text.ElideRight
                maximumLineCount: 1
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
    Rectangle {
        id: outline
        objectName: "appCardOutline"
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        border.width: root.selected ? 2 : 1
        border.color: root.selected ? root.accent : root.hovered ? Qt.lighter(root.edgeColor,1.3) : root.edgeColor
        Behavior on border.color { ColorAnimation { duration: 80 } }
    }
}
