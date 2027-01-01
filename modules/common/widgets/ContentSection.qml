import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import "../functions/OptionsViewport.js" as Viewport

ColumnLayout {
    id: root
    property var shape: MaterialShape.Shape.Clover4Leaf
    property string title
    readonly property bool searchSection: true
    readonly property alias searchContent: sectionContent
    property string icon: ""
    property var bgColor: Appearance.colors.colSecondaryContainer
    default property alias data: sectionContent.data

    readonly property Item scrollViewport: Viewport.find(root)
    opacity: Viewport.near(root, scrollViewport) ? 1 : 0

    Layout.fillWidth: true
    spacing: 10

    RowLayout {
        spacing: 10
        MaterialSymbol {
            fill: 1
            text: root.icon
            iconSize: Appearance.font.pixelSize.large + 1

            color: ZzzStyle.options.accent
        }
        StyledText {
            text: root.title
            font.pixelSize: 23
            font.family: ZzzStyle.options.body; font.italic: ZzzStyle.legacy || ZzzStyle.arcade; font.weight: Font.Black
            color: ZzzStyle.options.paper
        }
    }
    ColumnLayout {
        id: sectionContent
        Layout.fillWidth: true
        spacing: 8
    }
}