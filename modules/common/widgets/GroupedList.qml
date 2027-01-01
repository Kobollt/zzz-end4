import qs.modules.common
import QtQuick
import QtQuick.Layouts
import qs.services
import "../functions/OptionsViewport.js" as Viewport

Rectangle {
    id: root
    color: optionsStyle ? ZzzStyle.options.menuCard : "transparent"
    radius: optionsStyle ? ZzzStyle.options.menuRadius : 0
    property bool optionsStyle: false
    default property list<Item> items
    property real bigRadius: optionsStyle ? ZzzStyle.options.menuRadius : Appearance.rounding.normal
    property real smallRadius: optionsStyle ? ZzzStyle.options.menuRadius : Appearance.rounding.unsharpenmore
    property color bgcolor: Appearance.colors.colLayer1
    property real itemVerticalPadding: optionsStyle ? 16 : 24
    readonly property Item scrollViewport: root.optionsStyle ? Viewport.find(root) : null
    opacity: Viewport.near(root, scrollViewport) ? 1 : 0
    Layout.fillWidth: true
    implicitHeight: col.implicitHeight
    // Search hides a whole decorated row, not just its child control.
    function searchRows() {
        const rows = []
        for (let i = 0; i < rowRepeater.count; ++i) {
            const item = rowRepeater.itemAt(i)
            if (item) rows.push(item)
        }
        return rows
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        spacing: root.optionsStyle ? 0 : 2

        Repeater {
            id: rowRepeater
            model: root.items.length
            delegate: Rectangle {
                required property int index
                readonly property bool isFirst: index === 0
                readonly property bool isLast: index === root.items.length - 1
                id: row
                opacity: !root.scrollViewport || root.opacity === 0 || root.height <= root.scrollViewport.height
                    || Viewport.near(row, root.scrollViewport) ? 1 : 0
                Layout.fillWidth: true
                implicitHeight: (root.items[index]?.implicitHeight ?? 0) + root.itemVerticalPadding
                color: root.optionsStyle ? hover.hovered ? (ZzzStyle.legacy ? "#0affffff" : ZzzStyle.options.menuHover) : "transparent" : root.bgcolor
                HoverHandler { id: hover; enabled: root.optionsStyle }
                border.width: 0
                border.color: ZzzStyle.legacy ? "#13ffffff" : ZzzStyle.options.menuEdge
                Behavior on color {
                    enabled: !root.optionsStyle || (WM.compositor === "niri" ? NiriConfig.options.animations.enable : Config.options.hyprland.animations.enable)
                    ColorAnimation { duration: 125; easing.type: Easing.OutCubic }
                }
                topLeftRadius:     isFirst ? root.bigRadius : root.smallRadius
                topRightRadius:    isFirst ? root.bigRadius : root.smallRadius
                bottomLeftRadius:  isLast  ? root.bigRadius : root.smallRadius
                bottomRightRadius: isLast  ? root.bigRadius : root.smallRadius

                Component.onCompleted: {
                    const child = root.items[index]
                    if (child) {
                        child.parent = contentArea
                        child.Layout.fillWidth = true
                    }
                }

                ColumnLayout {
                    id: contentArea
                    anchors { fill: parent; margins: root.optionsStyle ? 4 : 8; leftMargin: root.optionsStyle ? 16 : 8; rightMargin: root.optionsStyle ? 16 : 8 }
                    spacing: 0
                }
            }
        }
    }
}