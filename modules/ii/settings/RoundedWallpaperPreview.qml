import QtQuick

// Quick/Desktop use a full physical-resolution cover crop, not a fixed-width
// thumbnail that is enlarged after cropping. Other menu art, avatars and the
// Bar preview use their existing pipeline. This stays a static CPU Canvas,
// with a bounded small aspect probe and a bounded decoded cover raster.
Item {
    id: root
    property url artworkSource
    property real cornerRadius: 16
    property real borderInset: 0
    property real dpr: Screen.devicePixelRatio
    property bool imageLoaded: false
    readonly property size rasterSize: paint.loadedSize
    readonly property real sourceAspect: probe.implicitHeight > 0 ? probe.implicitWidth / probe.implicitHeight : 0
    readonly property int maxRasterEdge: 2560
    readonly property int maxRasterPixels: 2500000

    onArtworkSourceChanged: {
        imageLoaded = false
        paint.requestPaint()
        paint.queueReload()
    }
    onSourceAspectChanged: paint.queueReload()
    onCornerRadiusChanged: paint.requestPaint()
    onBorderInsetChanged: paint.queueReload()
    onDprChanged: resizeQuiet.restart()
    onWidthChanged: { paint.requestPaint(); resizeQuiet.restart() }
    onHeightChanged: { paint.requestPaint(); resizeQuiet.restart() }
    onVisibleChanged: if (visible) paint.queueReload()
    Timer { id: resizeQuiet; interval: 100; repeat: false; onTriggered: paint.queueReload() }

    Image {
        id: probe
        source: root.artworkSource
        visible: false
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectFit
        sourceSize: Qt.size(96,96)
        onStatusChanged: paint.queueReload()
    }
    Canvas {
        id: paint
        anchors.fill: parent
        antialiasing: true
        property url loadedUrl
        property size loadedSize: Qt.size(0,0)
        function queueReload() { Qt.callLater(reloadArtwork) }
        function reloadArtwork() {
            if (!available) return
            const url = probe.status === Image.Ready && root.sourceAspect > 0 ? root.artworkSource.toString() : ""
            const ratio = root.sourceAspect > 0 ? root.sourceAspect : 1
            const w = Math.max(1,width - 2*root.borderInset)
            const h = Math.max(1,height - 2*root.borderInset)
            const cropW = Math.max(w,h*ratio)
            const cropH = cropW/ratio
            const physicalW = cropW*Math.max(1,root.dpr)*1.15
            const physicalH = cropH*Math.max(1,root.dpr)*1.15
            const bound = Math.min(1,root.maxRasterEdge/Math.max(physicalW,physicalH),Math.sqrt(root.maxRasterPixels/(physicalW*physicalH)))
            const desired = Qt.size(Math.max(1,Math.floor(physicalW*bound)),Math.max(1,Math.floor(physicalH*bound)))
            if (loadedUrl.toString() !== url || loadedSize.width !== desired.width || loadedSize.height !== desired.height) {
                if (loadedUrl.toString() !== "") unloadImage(loadedUrl)
                loadedUrl = url
                loadedSize = desired
                root.imageLoaded = false
            }
            if (url && !isImageLoaded(loadedUrl) && !isImageLoading(loadedUrl) && !isImageError(loadedUrl))
                loadImage(loadedUrl,loadedSize)
            requestPaint()
        }
        onAvailableChanged: if (available) queueReload()
        onImageLoaded: requestPaint()
        onPaint: {
            const c = getContext("2d")
            c.clearRect(0,0,width,height)
            const url = loadedUrl.toString()
            const ready = url !== "" && url === root.artworkSource.toString() && probe.status === Image.Ready && isImageLoaded(loadedUrl)
            if (root.imageLoaded !== ready) root.imageLoaded = ready
            const ratio = root.sourceAspect
            if (!ready || ratio <= 0) return
            const x = root.borderInset, y = x
            const w = width-2*x, h = height-2*y
            if (w <= 0 || h <= 0) return
            const r = Math.max(0,Math.min(root.cornerRadius-x,w/2,h/2))
            c.save(); c.beginPath()
            c.moveTo(x+r,y);c.arcTo(x+w,y,x+w,y+h,r);c.arcTo(x+w,y+h,x,y+h,r)
            c.arcTo(x,y+h,x,y,r);c.arcTo(x,y,x+w,y,r);c.closePath();c.clip()
            const dw = Math.max(w,h*ratio), dh=dw/ratio
            c.drawImage(url,x+(w-dw)/2,y+(h-dh)/2,dw,dh)
            c.restore()
        }
    }
}
