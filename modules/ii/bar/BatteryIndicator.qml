pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick

MouseArea {
    id: root
    property bool vertical: false
    property bool borderless: Config.options.bar.borderless
    property bool isMaterial: Config.options.bar.cornerStyle === 3
    readonly property var chargeState: Battery.chargeState
    readonly property bool isCharging: Battery.isCharging
    readonly property bool isPluggedIn: Battery.isPluggedIn
    readonly property real percentage: Battery.percentage
    readonly property real level: Number.isFinite(percentage) ? Math.max(0, Math.min(1, percentage)) : 0
    readonly property bool isLow: level <= Config.options.battery.low / 100
    readonly property string displayText: String(Math.round(level * 100))
    readonly property bool showCharging: isCharging && level < 1
    readonly property color foreground: isLow && !isCharging ? Appearance.m3colors.m3error
        : isMaterial ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer1

    implicitWidth: vertical ? Appearance.sizes.verticalBarWidth : batteryVisual.width
    implicitHeight: vertical ? batteryVisual.height + 2 : Appearance.sizes.barHeight

    hoverEnabled: !Config.options.bar.tooltips.clickToShow
    Accessible.name: Translation.tr("Battery") + " " + displayText + "%"

    // A compact upright battery with a separate, fixed-width number.
    // Keep the icon upright on either bar orientation, including at 100%.
    Item {
        id: batteryVisual
        objectName: "batteryVisual"
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        width: 24
        height: 30
        scale: Math.max(0, Math.min(1, root.width / width, root.height / height))

        Rectangle {
            id: batteryTip
            objectName: "batteryTip"
            anchors.horizontalCenter: parent.horizontalCenter
            width: 4
            height: 2
            radius: 1
            color: root.foreground
        }

        Rectangle {
            id: batteryBody
            objectName: "batteryBody"
            anchors.top: batteryTip.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: 12
            height: 15
            radius: 2
            color: "transparent"
            border.width: 1
            border.color: root.foreground

            Rectangle {
                objectName: "batteryFill"
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                    margins: 2
                }
                height: root.level > 0 ? Math.max(1, Math.round((batteryBody.height - 4) * root.level)) : 0
                radius: 1
                color: root.foreground
                visible: !root.showCharging && height > 0
            }

            MaterialSymbol {
                objectName: "batteryCharging"
                anchors.centerIn: parent
                width: batteryBody.width - 2
                height: batteryBody.height - 2
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                iconSize: 10
                text: "bolt"
                fill: 1
                color: root.foreground
                visible: root.showCharging
            }
        }

        StyledText {
            objectName: "batteryLabel"
            anchors.top: batteryBody.bottom
            anchors.topMargin: 1
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            height: 12
            text: root.displayText
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: 10
            font.weight: Font.Medium
            color: root.foreground
        }
    }

    BatteryPopup {
        hoverTarget: root
    }
}
