import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

// A compact die-cut vinyl label in the shell's own paper/ink/accent palette.
// Localized text uses the regular UI font; the big number reuses bundled Bangers.
Item {
    id: root
    required property real value
    required property real fraction
    required property string icon
    required property string name
    implicitWidth: 306
    implicitHeight: 76

    FontLoader { id: displayFont; source: Quickshell.shellPath("assets/fonts/Bangers-Regular.ttf") }

    Rectangle {
        anchors.fill: card
        anchors.topMargin: 3
        anchors.leftMargin: 3
        anchors.rightMargin: -3
        anchors.bottomMargin: -3
        color: ZzzStyle.ink
        radius: 13
    }

    Rectangle {
        id: card
        anchors.fill: parent
        anchors.margins: 7
        radius: 12
        color: ZzzStyle.ink
        border.width: 2
        border.color: ZzzStyle.paper

        RowLayout {
            anchors.fill: parent
            anchors.margins: 7
            spacing: 9

            Rectangle {
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44
                Layout.alignment: Qt.AlignVCenter
                radius: 12
                color: ZzzStyle.accent
                border.width: 2
                border.color: ZzzStyle.paper
                rotation: -7
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.icon
                    color: ZzzStyle.ink
                    iconSize: 26
                    rotation: 7
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 4
                StyledText {
                    Layout.fillWidth: true
                    color: ZzzStyle.paper
                    font.family: ZzzStyle.body
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    font.letterSpacing: 0.6
                    text: root.name.toUpperCase()
                    elide: Text.ElideRight
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 12
                    spacing: 3
                    Repeater {
                        model: 12
                        Rectangle {
                            id: segment
                            required property int index
                            Layout.fillWidth: true
                            Layout.preferredHeight: 12
                            radius: 2
                            color: ZzzStyle.tile
                            clip: true
                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: parent.width * Math.max(0, Math.min(1, root.fraction * 12 - segment.index))
                                color: ZzzStyle.accent
                                radius: 2
                                Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 64
                Layout.preferredHeight: 40
                Layout.alignment: Qt.AlignVCenter
                radius: 8
                color: ZzzStyle.paper
                rotation: 3
                Text {
                    anchors.centerIn: parent
                    color: ZzzStyle.ink
                    font.family: displayFont.status === FontLoader.Ready ? displayFont.name : ZzzStyle.body
                    font.pixelSize: 24
                    font.weight: Font.Bold
                    text: Math.round(root.value * 100) + "%"
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }
}
