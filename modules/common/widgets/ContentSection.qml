import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

ColumnLayout {
    id: root
    property var shape: MaterialShape.Shape.Clover4Leaf
    property string title
    readonly property bool searchSection: true
    readonly property alias searchContent: sectionContent
    property string icon: ""
    property var bgColor: Appearance.colors.colSecondaryContainer
    default property alias data: sectionContent.data

    Layout.fillWidth: true
    spacing: 10

    RowLayout {
        spacing: 10
        MaterialSymbol {
            fill: 1
            text: root.icon
            iconSize: Appearance.font.pixelSize.large + 1

            color: ZzzStyle.accent
        }
        StyledText {
            text: root.title
            font.pixelSize: 21
            font.family: ZzzStyle.body; font.italic: true; font.weight: Font.Black
            color: ZzzStyle.paper
        }
    }
    ColumnLayout {
        id: sectionContent
        Layout.fillWidth: true
        spacing: 8
    }
}