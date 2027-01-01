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
    property bool stickyDetail: false
    property real zoomPart: .5
    readonly property var barOptions: Config.options.bar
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
            font { family: ZzzStyle.options.body; pixelSize: 20; italic: true; weight: Font.Black }
            color: ZzzStyle.options.paper
            elide: Text.ElideRight
        }
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            Layout.fillHeight: !root.stickyDetail || root.vertical
            Layout.preferredHeight: root.stickyDetail && !root.vertical ? 28 : -1
            radius: 12
            color: ZzzStyle.options.menuCard
            Item {
                id: desktop
                anchors.fill: parent
                anchors.margins: 4
                readonly property real ratio: Math.min(1, width / Math.max(1, root.bar?.width ?? 1), height / Math.max(1, root.bar?.height ?? 1))
                clip: true
                Image {
                    id: strip
                    source: root.snapshot?.url ?? ""
                    cache: false
                    mipmap: true
                    width: Math.round((root.bar?.width ?? 0) * desktop.ratio)
                    height: Math.round((root.bar?.height ?? 0) * desktop.ratio)
                    anchors.centerIn: parent
                    HoverHandler { id: hover }
                }
                // Inspect small tray icons at native size without forwarding clicks.
                Rectangle {
                    visible: hover.hovered && !!root.snapshot && (!root.stickyDetail || root.vertical)
                    color: Appearance.colors.colLayer0
                    clip: true
                    width: root.vertical ? magnified.width : desktop.width
                    height: root.vertical ? desktop.height : magnified.height
                    anchors.centerIn: parent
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
        // A right-side full-width strip alone would make a 2560px bar
        // unreadably small. Show a true native-size clipped segment as well,
        // using the same actual panel capture rather than a synthetic render.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 50
            visible: root.stickyDetail && !root.vertical && !!root.snapshot
            radius: 10; color: Appearance.colors.colLayer0; clip: true
            Image {
                source: parent.visible ? root.snapshot?.url ?? "" : ""
                cache: false
                width: root.bar?.width ?? 0; height: root.bar?.height ?? 0
                anchors.verticalCenter: parent.verticalCenter
                x: -Math.max(0,width-parent.width)*root.zoomPart
            }
        }
        ConfigSelectionArray {
            visible: root.stickyDetail && !root.vertical && !!root.snapshot
            Layout.fillWidth: true; Layout.leftMargin: 0; Layout.rightMargin: 0
            optionsStyle: true; compactLabels: true
            currentValue: root.zoomPart
            options: [{displayName: Translation.tr("Left"),value: 0},{displayName: Translation.tr("Center"),value: .5},{displayName: Translation.tr("Right"),value: 1}]
            onSelected: value => root.zoomPart=value
        }
        Text {
            Layout.fillWidth: true
            text: [root.vertical ? (root.opposite ? Translation.tr("Right") : Translation.tr("Left")) : (root.opposite ? Translation.tr("Bottom") : Translation.tr("Top")),
                ["Hug","Float","Islands","M3",Translation.tr("Frame")][root.style] ?? "",
                root.framed ? root.barOptions.frameThickness + " px · R " + root.barOptions.frameRadius + " px" : Translation.tr("Preview only")].join(" · ")
            color: ZzzStyle.options.muted
            font { family: ZzzStyle.options.body; pixelSize: 12 }
            elide: Text.ElideRight
        }
    }
}
