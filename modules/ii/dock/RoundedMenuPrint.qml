import QtQuick

// Static rounded image paint: real art reaches the panel's border on both GPU
// and software scene graphs. Use a single canvas invalidation only when the
// source or geometry changes, rather than a live mask or continuous repaint.
Item {
    id: root
    property url artworkSource
    // Source-native aspect; explicit because Image.sourceSize.height may
    // be -1 when only width is set, even after decoding succeeds.
    property real artworkAspect: 1100 / 750
    property int rasterWidth: 1500
    property bool autoArtworkAspect: false
    property real cornerRadius: 24
    property real borderInset: 1
    property bool scrimEnabled: false
    readonly property bool artReady: artworkSource.toString() === "" || (imageLoaded && art.status === Image.Ready) || art.status === Image.Error
    property bool imageLoaded: false

    onArtworkSourceChanged: {
        imageLoaded = false
        printCanvas.queueReload()
    }

    onCornerRadiusChanged: printCanvas.requestPaint()
    onArtworkAspectChanged: printCanvas.requestPaint()
    onBorderInsetChanged: printCanvas.requestPaint()
    onScrimEnabledChanged: printCanvas.requestPaint()
    Image {
        id: art
        source: root.artworkSource
        visible: false
        asynchronous: true
        sourceSize.width: Math.max(1, root.rasterWidth)
        sourceSize.height: root.autoArtworkAspect ? -1 : Math.max(1, Math.round(root.rasterWidth / root.artworkAspect))
        // Ready and native image dimensions may be signalled in different
        // order during asynchronous incubation, particularly at high DPR.
        onStatusChanged: printCanvas.queueReload()
        onImplicitWidthChanged: printCanvas.queueReload()
        onImplicitHeightChanged: printCanvas.queueReload()
    }
    Canvas {
        id: printCanvas
        anchors.fill: parent
        antialiasing: true
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        property url loadedUrl
        function queueReload() { Qt.callLater(reloadArtwork) }
        function reloadArtwork() {
            if (!available)
                return
            if (loadedUrl.toString() !== root.artworkSource.toString()) {
                if (loadedUrl.toString() !== "")
                    unloadImage(loadedUrl)
                loadedUrl = root.artworkSource
                root.imageLoaded = false
            }
            if (loadedUrl.toString() !== "") {
                if (isImageLoaded(loadedUrl))
                    root.imageLoaded = true
                else if (!isImageLoading(loadedUrl) && !isImageError(loadedUrl)) {
                    if (root.autoArtworkAspect) {
                        if (art.status === Image.Ready && art.implicitWidth > 0 && art.implicitHeight > 0)
                            loadImage(loadedUrl, Qt.size(art.implicitWidth, art.implicitHeight))
                    } else if (root.rasterWidth < 1500)
                        loadImage(loadedUrl, Qt.size(root.rasterWidth, Math.max(1, Math.round(root.rasterWidth / root.artworkAspect))))
                    else
                        loadImage(loadedUrl)
                }
            }
            requestPaint()
        }
        onAvailableChanged: if (available) queueReload()
        onVisibleChanged: if (visible && !root.imageLoaded) queueReload()
        onImageLoaded: {
            root.imageLoaded = isImageLoaded(loadedUrl)
            requestPaint()
        }
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            const sourceWidth = root.autoArtworkAspect ? art.implicitWidth : art.sourceSize.width
            const sourceHeight = root.autoArtworkAspect ? art.implicitHeight : art.sourceSize.height
            const loaded = loadedUrl.toString() !== "" && loadedUrl.toString() === root.artworkSource.toString() && isImageLoaded(loadedUrl)
            if (root.imageLoaded !== loaded) root.imageLoaded = loaded
            if (!loaded || art.status !== Image.Ready || sourceWidth <= 0 || sourceHeight <= 0)
                return
            const x = root.borderInset
            const y = root.borderInset
            const w = width - 2 * x
            const h = height - 2 * y
            if (w <= 0 || h <= 0)
                return
            const r = Math.max(0, Math.min(root.cornerRadius - x, w / 2, h / 2))
            ctx.save()
            ctx.beginPath()
            ctx.moveTo(x + r, y)
            ctx.arcTo(x + w, y, x + w, y + h, r)
            ctx.arcTo(x + w, y + h, x, y + h, r)
            ctx.arcTo(x, y + h, x, y, r)
            ctx.arcTo(x, y, x + w, y, r)
            ctx.closePath()
            ctx.clip()
            const s = Math.max(w / sourceWidth, h / sourceHeight)
            const iw = sourceWidth * s
            const ih = sourceHeight * s
            ctx.drawImage(loadedUrl.toString(), x + (w - iw) / 2, y + (h - ih) / 2, iw, ih)
            if (root.scrimEnabled) {
                const gradient = ctx.createLinearGradient(x, y, x + w, y)
                gradient.addColorStop(0, "#550d0d10")
                gradient.addColorStop(0.27, "#220d0d10")
                gradient.addColorStop(0.65, "#0d0d0d10")
                gradient.addColorStop(1, "transparent")
                ctx.fillStyle = gradient
                ctx.fillRect(x, y, w, h)
            }
            ctx.restore()
        }
    }
}
