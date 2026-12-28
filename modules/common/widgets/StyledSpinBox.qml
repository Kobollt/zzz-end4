import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls

/**
 * Material 3 styled SpinBox component.
 */
SpinBox {
    id: root

    property bool optionsStyle: false
    readonly property color foreground: optionsStyle ? ZzzStyle.paper : Appearance.colors.colOnLayer2
    readonly property color controlSurface: optionsStyle ? ZzzStyle.controlSurface : Appearance.colors.colLayer2
    readonly property color controlHover: optionsStyle ? ZzzStyle.controlHover : Appearance.colors.colLayer2Hover
    readonly property color controlPressed: optionsStyle ? ZzzStyle.controlPressed : Appearance.colors.colLayer2Active
    property real baseHeight: 35
    property real radius: Appearance.rounding.small
    property real innerButtonRadius: Appearance.rounding.unsharpen
    editable: true
    leftPadding: baseHeight
    rightPadding: baseHeight
    verticalPadding: 0
    implicitWidth: leftPadding + contentItem.implicitWidth + rightPadding
    implicitHeight: baseHeight

    opacity: root.enabled ? 1 : 0.4

    background: Rectangle {
        color: root.controlSurface
        radius: root.radius
    }

    contentItem: Item {
        implicitHeight: root.baseHeight
        implicitWidth: Math.max(labelText.implicitWidth, 40)

        StyledTextInput {
            id: labelText
            anchors.fill: parent
            horizontalAlignment: TextInput.AlignHCenter
            verticalAlignment: TextInput.AlignVCenter
            text: root.value // displayText would make the numbers weird like 1,000 instead of 1000
            color: root.foreground
            font.family: Appearance.font.family.numbers
            font.variableAxes: Appearance.font.variableAxes.numbers
            font.pixelSize: Appearance.font.pixelSize.small
            validator: root.validator
            onTextChanged: {
                root.value = parseFloat(text);
            }
        }
    }

    down.indicator: Rectangle {
        HoverHandler { enabled: root.enabled && (root.wrap || root.value > root.from); cursorShape: Qt.PointingHandCursor }
        anchors {
            verticalCenter: parent.verticalCenter
            left: parent.left
        }
        implicitHeight: root.baseHeight
        implicitWidth: root.baseHeight
        topLeftRadius: root.radius
        bottomLeftRadius: root.radius
        topRightRadius: root.innerButtonRadius
        bottomRightRadius: root.innerButtonRadius

        color: root.down.pressed ? root.controlPressed :
            root.down.hovered ? root.controlHover :
            ColorUtils.transparentize(root.controlSurface)
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        MaterialSymbol {
            anchors.centerIn: parent
            text: "remove"
            iconSize: 20
            color: root.foreground
        }
    }

    up.indicator: Rectangle {
        HoverHandler { enabled: root.enabled && (root.wrap || root.value < root.to); cursorShape: Qt.PointingHandCursor }
        anchors {
            verticalCenter: parent.verticalCenter
            right: parent.right
        }
        implicitHeight: root.baseHeight
        implicitWidth: root.baseHeight
        topRightRadius: root.radius
        bottomRightRadius: root.radius
        topLeftRadius: root.innerButtonRadius
        bottomLeftRadius: root.innerButtonRadius

        color: root.up.pressed ? root.controlPressed :
            root.up.hovered ? root.controlHover :
            ColorUtils.transparentize(root.controlSurface)
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        MaterialSymbol {
            anchors.centerIn: parent
            text: "add"
            iconSize: 20
            color: root.foreground
        }
    }
}
