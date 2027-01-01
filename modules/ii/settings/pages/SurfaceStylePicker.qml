import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.services

ColumnLayout {
    id: root
    objectName: "surfaceStylePicker"
    Layout.fillWidth: true
    spacing: 6
    property string title: Translation.tr("Surface style")
    readonly property var choices: [
        { key: "frosted", name: "Frosted", caption: Translation.tr("Soft frost") },
        { key: "zzz-native", name: "ZZZ Native", caption: Translation.tr("Crisp arcade") },
        { key: "liquid", name: "Liquid", caption: Translation.tr("Translucent glass") }
    ]
    function choose(key) {
        if (!["legacy", "frosted", "zzz-native", "liquid"].includes(key)) return
        if (Config.options.appearance.surfaceStyle !== key)
            Config.options.appearance.surfaceStyle = key
    }
    StyledText {
        Layout.fillWidth: true
        text: root.title
        font.pixelSize: 15
        font.weight: Font.Bold
        color: ZzzStyle.options.paper
    }
    GridLayout {
        Layout.fillWidth: true
        columns: root.width >= 225 ? 3 : root.width >= 148 ? 2 : 1
        rowSpacing: 6
        columnSpacing: 6
        Repeater {
            model: root.choices
            delegate: Button {
                id: card
                required property var modelData
                readonly property bool chosen: Appearance.surfaceStyle === modelData.key
                readonly property var scheme: Appearance.materialFor(modelData.key)
                objectName: "surfaceStyle-" + modelData.key
                Layout.fillWidth: true
                Layout.preferredHeight: 88
                Layout.minimumWidth: 0
                Layout.preferredWidth: 1
                padding: 5
                hoverEnabled: true
                focusPolicy: Qt.StrongFocus
                Accessible.name: modelData.name
                Accessible.description: modelData.caption
                onClicked: root.choose(modelData.key)
                background: Rectangle {
                    radius: ZzzStyle.options.menuRadius
                    color: card.chosen ? ZzzStyle.options.menuSelection : card.hovered ? ZzzStyle.options.menuHover : ZzzStyle.options.menuCard
                    border.width: card.chosen || card.activeFocus ? 1.5 : 1
                    border.color: card.chosen || card.activeFocus ? ZzzStyle.options.accent : ZzzStyle.options.menuEdge
                }
                contentItem: ColumnLayout {
                    spacing: 3
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        radius: 8
                        color: Appearance.effectiveDark ? "#263e42" : "#91afb1"
                        clip: true
                        Rectangle {
                            anchors.right: parent.right
                            width: parent.width * .55; height: parent.height
                            color: Appearance.effectiveDark ? "#685049" : "#d0a995"
                        }
                        Rectangle {
                            id: mini
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 4; width: parent.width * .8; height: parent.height - 8
                            radius: Math.max(3, card.scheme.windowRadius * .19)
                            color: Qt.rgba(card.scheme.background.r, card.scheme.background.g, card.scheme.background.b, card.scheme.windowAlpha)
                            border.width: card.modelData.key === "liquid" ? 1 : 0
                            border.color: card.scheme.accent
                            Rectangle { x: 5; y: 5; width: parent.width * .36; height: 3; radius: 1.5; color: card.scheme.paper }
                            Rectangle { x: 5; y: 13; width: parent.width * .32; height: 17; radius: card.scheme.cardRadius * .22; color: card.scheme.panel }
                            Rectangle { x: parent.width * .44; y: 13; width: parent.width * .49; height: 9; radius: card.scheme.cardRadius * .21; color: card.scheme.tile }
                            Rectangle { x: parent.width * .49; y: 23; width: parent.width * .39; height: 5; radius: card.scheme.cardRadius * .18; color: card.scheme.accent }
                        }
                    }
                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 10
                        elide: Text.ElideRight
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        text: card.modelData.name
                        color: card.chosen ? ZzzStyle.options.accent : ZzzStyle.options.paper
                    }
                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 9
                        font.pixelSize: 11
                        text: card.modelData.caption
                        color: ZzzStyle.options.muted
                    }
                }
            }
        }
    }
    StyledText {
        Layout.fillWidth: true
        font.pixelSize: 11
        wrapMode: Text.Wrap
        text: ZzzStyle.legacy ? Translation.tr("Current appearance is unchanged until you choose a style.")
            : ZzzStyle.liquid ? Translation.tr("Real transparency; blur requires a compatible compositor layer rule.")
            : Translation.tr("Independent of wallpaper colors and light/dark mode.")
        color: ZzzStyle.options.muted
    }
    Button {
        visible: !ZzzStyle.legacy
        Layout.alignment: Qt.AlignRight
        flat: true
        padding: 2
        text: Translation.tr("Restore previous appearance")
        onClicked: root.choose("legacy")
        contentItem: StyledText {
            text: parent.text
            color: ZzzStyle.options.muted
            font.pixelSize: 11
        }
        background: Rectangle {
            radius: 6
            color: parent.hovered ? ZzzStyle.options.menuHover : "transparent"
        }
    }
}
