import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// ClockPlate's sticker construction: opaque pastel plate, thick ink outline,
// -3° slant and a counter-rotated dark label strip. Fixed Matugen roles keep
// its paper/ink contrast consistent in both light and dark themes.
Item {
    id: root
    required property real value
    required property real fraction
    required property string icon
    required property string name
    readonly property color ink: Appearance.m3colors.m3onPrimaryFixed
    readonly property color paper: Appearance.m3colors.m3primaryFixed
    readonly property color sticker: Appearance.m3colors.m3primaryFixedDim
    implicitWidth: 306
    implicitHeight: 82

    component StickerLabel: Text {
        font { family: "Inter Display"; weight: Font.Black }
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 8
        maximumLineCount: 1
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
    }

    Rectangle {
        id: plate
        x: 7; y: 9
        width: root.width - 18; height: 52
        radius: 13
        rotation: -3
        color: root.sticker
        border.width: 4; border.color: root.ink

        MaterialSymbol {
            x: 12; y: 7
            width: 35; height: 35
            text: root.icon
            iconSize: 27
            color: root.ink
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        Rectangle {
            id: meter
            x: 55; y: 20
            width: parent.width - 137; height: 11
            radius: height / 2
            color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.19)
            clip: true
            Rectangle {
                width: meter.width * root.fraction
                height: meter.height
                radius: meter.radius
                color: root.ink
                Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
            }
        }

        StickerLabel {
            x: parent.width - 77; y: 4
            width: 70; height: 42
            text: Math.round(root.value * 100) + "%"
            color: root.ink
            font.pixelSize: 27
            font.italic: true
            font.letterSpacing: -0.5
        }

        Rectangle {
            x: 40; y: 43
            width: parent.width - 36; height: 26
            radius: 8
            rotation: 3
            color: root.ink
            StickerLabel {
                anchors.fill: parent
                anchors.margins: 3
                text: root.name
                color: root.paper
                font.capitalization: Font.AllUppercase
                font.pixelSize: 13
            }
        }
    }
}
