import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import "../../common/functions/OptionsViewport.js" as Viewport

Item {
    id: root
    required property Item viewport
    readonly property var barOptions: Config.options.bar
    // The same current desktop reference as Background.qml, never a live
    // background process or video decoder. Video uses its configured thumbnail.
    readonly property string effectiveWallpaperPath: Wallpapers.previewPath || Wallpapers.confirmedPath || Config.options.background.wallpaperPath || ""
    readonly property string wallpaperImagePath: /\.(mp4|webm|mkv|avi|mov)$/i.test(effectiveWallpaperPath) ? (Config.options.background.thumbnailPath ?? "") : effectiveWallpaperPath
    readonly property bool wallpaperSafetyBlocked: {
        const safety = Config.options.workSafety
        if (!safety?.enable?.wallpaper) return false
        const triggers = safety.triggerCondition
        const file = wallpaperImagePath.toLowerCase()
        const network = (Network.networkName ?? "").toLowerCase()
        return containsKeyword(file,triggers?.fileKeywords ?? []) && containsKeyword(network,triggers?.networkNameKeywords ?? [])
    }
    function containsKeyword(value, keywords) {
        for (let i=0;i<keywords.length;++i) if(value.includes(keywords[i])) return true
        return false
    }
    readonly property url wallpaperSource: {
        if (wallpaperSafetyBlocked) return ""
        const path = wallpaperImagePath
        if (path.startsWith("file:///")) return path
        if (path.startsWith("/")) return "file://" + encodeURI(path).replace(/#/g,"%23").replace(/\?/g,"%3F")
        if (path.startsWith("qrc:/")) return path
        return ""
    }
    readonly property bool vertical: barOptions.vertical ?? false
    readonly property bool opposite: barOptions.bottom ?? false
    readonly property int style: barOptions.cornerStyle ?? 0
    readonly property bool framed: style === 4
    readonly property var entry: {
        const bars = GlobalStates.previewBars.filter(b => b.item && b.monitor && b.vertical === vertical)
        return bars.find(b => b.monitor.name === GlobalStates.settingsOverlayScreen?.name) ?? bars[0] ?? null
    }
    readonly property Item bar: entry?.item ?? null
    readonly property bool active: visible && GlobalStates.settingsOpen && GlobalStates.effectiveBarOpen && !!bar
    readonly property Item scrollViewport: Viewport.find(root)
    readonly property bool inViewport: Viewport.intersects(desktop, scrollViewport)
    property var snapshot: null
    property int generation: 0
    property bool pending: false

    // Item grabs are local to the original panel window. Keep the result alive
    // while Image uses its in-memory URL and discard callbacks after a switch.
    function resetGrab() {
        ++generation
        pending = false
        snapshot = null
        if (active) Qt.callLater(refresh)
    }
    onActiveChanged: resetGrab()
    onBarChanged: resetGrab()
    onInViewportChanged: if (inViewport && active) Qt.callLater(refresh)
    function refresh() {
        if (!active || !inViewport || pending || !viewport || bar.width < 1 || bar.height < 1) return
        const rect = desktop.mapToItem(viewport, 0, 0, desktop.width, desktop.height)
        if (rect.y >= viewport.height || rect.y + rect.height <= 0) return
        const token = generation
        pending = bar.grabToImage(result => {
            if (token !== generation) return
            pending = false
            if (active && inViewport) snapshot = result
        })
    }
    Timer {
        id: refreshTimer
        interval: 500
        running: root.active && root.inViewport
        repeat: true
        onTriggered: root.refresh()
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10
        Text {
            Layout.fillWidth: true
            text: Translation.tr("Bar preview")
            font { family: ZzzStyle.body; pixelSize: 20; italic: true; weight: Font.Black }
            color: ZzzStyle.paper
            elide: Text.ElideRight
        }
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Math.min(644, root.width - 24)
            Layout.preferredHeight: Math.min(640, root.width - 28) * 9 / 16 + 4
            color: ZzzStyle.line
            Item {
                id: desktop
                anchors.centerIn: parent
                readonly property real screenWidth: root.entry?.monitor?.width || 1920
                readonly property real screenHeight: root.entry?.monitor?.height || 1080
                readonly property real ratio: Math.min((parent.width - 4) / screenWidth, (parent.height - 4) / screenHeight)
                width: Math.round(screenWidth * ratio)
                height: Math.round(screenHeight * ratio)
                clip: true
                Image {
                    anchors.fill: parent
                    source: root.wallpaperSource
                    sourceSize: Qt.size(1280,720)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    mipmap: true
                    autoTransform: true
                }
                BarFrameSurface {
                    anchors.fill: parent
                    visible: root.framed && !!root.snapshot
                    tint: Appearance.colors.colLayer0
                    vertical: root.vertical
                    opposite: root.opposite
                    thickness: Math.max(1, root.barOptions.frameThickness * desktop.ratio)
                    rounding: root.barOptions.frameRadius * desktop.ratio
                    barExtent: root.vertical ? strip.width : strip.height
                    paintedExtent: barExtent
                }
                Image {
                    id: strip
                    source: root.snapshot?.url ?? ""
                    cache: false
                    mipmap: true
                    width: Math.round((root.bar?.width ?? 0) * desktop.ratio)
                    height: Math.round((root.bar?.height ?? 0) * desktop.ratio)
                    x: root.vertical ? (root.opposite ? parent.width - width : 0) : Math.round((parent.width - width) / 2)
                    y: root.vertical ? Math.round((parent.height - height) / 2) : (root.opposite ? parent.height - height : 0)
                    HoverHandler { id: hover }
                }
                // Complete the ends when the compositor already inset the panel.
                Repeater {
                    model: root.framed && root.snapshot ? 2 : 0
                    Rectangle {
                        required property int index
                        color: Appearance.colors.colLayer0
                        width: root.vertical ? strip.width : Math.max(0, index ? desktop.width - strip.x - strip.width : strip.x)
                        height: root.vertical ? Math.max(0, index ? desktop.height - strip.y - strip.height : strip.y) : strip.height
                        x: root.vertical ? strip.x : index ? desktop.width - width : 0
                        y: root.vertical ? index ? desktop.height - height : 0 : strip.y
                    }
                }
                // Inspect small tray icons at native size without forwarding clicks.
                Rectangle {
                    visible: hover.hovered && !!root.snapshot
                    color: Appearance.colors.colLayer0
                    clip: true
                    width: root.vertical ? magnified.width : desktop.width
                    height: root.vertical ? desktop.height : magnified.height
                    x: root.vertical ? (root.opposite ? strip.x - width : strip.width) : 0
                    y: root.vertical ? 0 : (root.opposite ? strip.y - height : strip.height)
                    Image {
                        id: magnified
                        source: parent.visible ? strip.source : ""
                        cache: false
                        width: root.bar?.width ?? 0
                        height: root.bar?.height ?? 0
                        x: root.vertical ? 0 : -Math.max(0, width - parent.width) * hover.point.position.x / Math.max(1,strip.width)
                        y: root.vertical ? -Math.max(0, height - parent.height) * hover.point.position.y / Math.max(1,strip.height) : 0
                    }
                }
            }
        }
        Text {
            Layout.fillWidth: true
            text: [root.vertical ? (root.opposite ? Translation.tr("Right") : Translation.tr("Left")) : (root.opposite ? Translation.tr("Bottom") : Translation.tr("Top")),
                ["Hug","Float","Islands","M3",Translation.tr("Frame")][root.style] ?? "",
                root.framed ? root.barOptions.frameThickness + " px · R " + root.barOptions.frameRadius + " px" : Translation.tr("Preview only")].join(" · ")
            color: ZzzStyle.muted
            font { family: ZzzStyle.body; pixelSize: 12 }
            elide: Text.ElideRight
        }
    }
}
