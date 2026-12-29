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

    implicitWidth: vertical ? Appearance.sizes.verticalBarWidth : 28
    implicitHeight: vertical ? 17 : Appearance.sizes.barHeight

    hoverEnabled: !Config.options.bar.tooltips.clickToShow
    Accessible.name: Translation.tr("Battery") + " " + displayText + "%"

    // Match the rounded Material Symbols in SystemIcons. Keep the existing
    // fixed 28×bar-height slot, but use a shorter, softer optical silhouette
    // and an antialiased, proportionally filled interior. No width changes
    // when the number goes from 9 to 100 or the charging mark appears.
    Item {
        id: batteryVisual
        objectName: "batteryVisual"
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        width: Math.min(26, Math.max(20, root.width))
        height: 14
        scale: Math.max(0, Math.min(1, root.width / width, root.height / height))

        Rectangle {
            id: batteryBody
            objectName: "batteryBody"
            anchors.left: parent.left
            y: 0
            readonly property real tipOverlap: 0.65
            width: parent.width - batteryTip.width + tipOverlap
            height: parent.height
            radius: 4.8
            antialiasing: true
            color: "transparent"
            border.width: 1.35
            border.pixelAligned: false
            border.color: root.foreground

            Rectangle {
                objectName: "batteryFill"
                anchors {
                    left: parent.left
                    top: parent.top
                    bottom: parent.bottom
                    margins: 2.2
                }
                width: Math.max(0, (batteryBody.width - 4.4) * root.level)
                radius: Math.min(3.2, width / 2, height / 2)
                antialiasing: true
                color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, root.isLow && !root.isCharging ? 0.16 : 0.23)
                visible: width > 0
            }

            Row {
                objectName: "batteryReadout"
                anchors.centerIn: parent
                anchors.alignWhenCentered: false
                spacing: 0

                MaterialSymbol {
                    objectName: "batteryCharging"
                    width: visible ? (batteryVisual.width < 24 ? 4 : root.displayText.length > 2 ? 6 : 7) : 0
                    height: batteryBody.height - 3
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    iconSize: batteryVisual.width < 24 ? 6 : 8
                    text: "bolt"
                    fill: 1
                    color: root.foreground
                    visible: root.showCharging
                }

                StyledText {
                    objectName: "batteryLabel"
                    width: Math.ceil(implicitWidth)
                    height: batteryBody.height - 3
                    text: root.displayText
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    font.pixelSize: batteryVisual.width < 24 ? (root.showCharging ? 7 : 8) : (root.showCharging && root.displayText.length > 2 ? 9 : 10)
                    font.weight: Font.Medium
                    color: root.foreground
                }
            }
        }

        Rectangle {
            id: batteryTip
            objectName: "batteryTip"
            x: batteryBody.width - batteryBody.tipOverlap
            y: (batteryBody.height - height) / 2
            width: 2.3
            height: 5.2
            radius: width / 2
            antialiasing: true
            color: root.foreground
        }
    }

    BatteryPopup {
        hoverTarget: root
    }
}
