import QtQuick
import "WallpaperTileGeometry.js" as Geometry

// A single bounded CPU raster per visible tile. This paints the actual crop
// through the same slanted rounded path as the selection outline; no texture
// capture, OpacityMask, ShaderEffectSource, or nested scene graph layers.
Canvas {
    id: tile
    property Item sourceItem: null
    property real cornerRadius: 0
    property real slant: 0
    property real contentInset: 0
    property color backgroundColor: "#151515"
    property color labelColor: "#101012"
    property bool showLabel: true
    property real dimOpacity: .3
    property real dpr: Screen.devicePixelRatio
    readonly property real aspect: sourceItem && sourceItem.implicitHeight > 0
        ? sourceItem.implicitWidth / sourceItem.implicitHeight : 0
    property url rasterUrl
    property size rasterSize: Qt.size(0,0)
    antialiasing: true

    function reload() {
        if (!available) return
        const url = sourceItem && sourceItem.status === Image.Ready && aspect > 0
            ? sourceItem.source.toString() : ""
        // The decoded image is larger than the visible rectangle when
        // PreserveAspectCrop removes either axis. Budget the *uncropped*
        // physical extent, otherwise narrow portraits and ultrawide images
        // are upscaled after cropping even at DPR 1.
        const ratio = aspect > 0 ? aspect : 1
        const cropW = Math.max(width, height * ratio)
        const cropH = cropW / ratio
        const requestedW = Math.max(1, cropW * dpr * 1.15)
        const requestedH = Math.max(1, cropH * dpr * 1.15)
        const bound = Math.min(1, 2048 / Math.max(requestedW, requestedH),
                               Math.sqrt(1500000 / (requestedW * requestedH)))
        const desired = Qt.size(Math.max(1, Math.floor(requestedW * bound)),
                                Math.max(1, Math.floor(requestedH * bound)))
        if (url !== rasterUrl.toString() || desired.width !== rasterSize.width || desired.height !== rasterSize.height) {
            if (rasterUrl.toString() !== "") unloadImage(rasterUrl)
            rasterUrl = url
            rasterSize = desired
        }
        if (url && !isImageLoaded(rasterUrl) && !isImageLoading(rasterUrl) && !isImageError(rasterUrl))
            loadImage(rasterUrl, rasterSize)
        requestPaint()
    }
    function queueReload() { Qt.callLater(reload) }
    onAvailableChanged: if (available) queueReload()
    onSourceItemChanged: queueReload()
    onAspectChanged: queueReload()
    onWidthChanged: queueReload()
    onHeightChanged: queueReload()
    onDprChanged: queueReload()
    onCornerRadiusChanged: requestPaint()
    onSlantChanged: requestPaint()
    onContentInsetChanged: requestPaint()
    onBackgroundColorChanged: requestPaint()
    onLabelColorChanged: requestPaint()
    onShowLabelChanged: requestPaint()
    onDimOpacityChanged: requestPaint()
    onImageLoaded: requestPaint()
    Connections {
        target: tile.sourceItem
        function onSourceChanged() { tile.queueReload() }
        function onStatusChanged() { tile.queueReload() }
    }

    onPaint: {
        const c = getContext("2d")
        const w = width, h = height
        c.clearRect(0,0,w,h)
        if (w <= 0 || h <= 0) return
        c.save()
        Geometry.trace(c,w,h,slant,cornerRadius,contentInset)
        c.clip()
        c.fillStyle = backgroundColor
        c.fillRect(0,0,w,h)
        // Center-crop without stretching portrait or landscape thumbnails.
        if (rasterUrl.toString() && sourceItem && sourceItem.status === Image.Ready
                && rasterUrl.toString() === sourceItem.source.toString()
                && isImageLoaded(rasterUrl) && aspect > 0) {
            const dw = Math.max(w,h*aspect), dh = dw/aspect
            c.drawImage(rasterUrl.toString(),(w-dw)/2,(h-dh)/2,dw,dh)
        }
        c.fillStyle = Qt.rgba(0,0,0,dimOpacity)
        c.fillRect(0,0,w,h)
        const shade=c.createLinearGradient(0,h*.58,0,h)
        shade.addColorStop(0,"#00000000")
        shade.addColorStop(1,"#cc000000")
        c.fillStyle=shade
        c.fillRect(0,h*.58,w,h*.42)
        if (showLabel) {
            c.globalAlpha=.9
            c.fillStyle=labelColor
            c.fillRect(0,Math.max(0,h-30),w,30)
        }
        c.restore()
    }
}
