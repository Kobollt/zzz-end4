import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    required property string text
    property bool shown: false
    property real horizontalPadding: 10
    property real verticalPadding: 5
    property alias font: tooltipTextObject.font
    property color surfaceColor: "#f51b1d22"
    property color labelColor: ZzzStyle.paper
    property color edgeColor: ZzzStyle.menuEdge
    implicitWidth: tooltipTextObject.width + 2 * root.horizontalPadding
    implicitHeight: tooltipTextObject.implicitHeight + 2 * root.verticalPadding

    property bool isVisible: backgroundRectangle.opacity > 0

    Rectangle {
        id: backgroundRectangle
        anchors {
            bottom: root.bottom
            horizontalCenter: root.horizontalCenter
        }
        color: root.surfaceColor
        border.width: 1
        border.color: root.edgeColor
        radius: 13
        opacity: shown ? 1 : 0
        implicitWidth: root.implicitWidth
        implicitHeight: root.implicitHeight
        clip: true

        Behavior on opacity { NumberAnimation { duration: 115; easing.type: Easing.OutQuad } }

        StyledText {
            id: tooltipTextObject
            anchors.centerIn: parent
            width: Math.min(380, implicitWidth)
            text: root.text
            font.pixelSize: Appearance?.font.pixelSize.smaller ?? 14
            font.hintingPreference: Font.PreferNoHinting // Prevent shaky text
            color: root.labelColor
            wrapMode: Text.Wrap
        }
    }   
}

