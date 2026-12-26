import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

Item {
    id: root

    signal poweroffClicked()
    signal rebootClicked()

    property real btnSize: 42
    property real spacing: 10

    implicitWidth: btnSize * 2 + spacing
    implicitHeight: btnSize

    Row {
        anchors.centerIn: parent
        spacing: root.spacing

        // Power off
        Rectangle {
            width: root.btnSize
            height: root.btnSize
            radius: root.btnSize / 2
            color: powerMa.containsMouse ? "#2A0B0B" : "#000000"
            border.width: 1.5
            border.color: "#ba2b18"

            MaterialSymbol {
                anchors.centerIn: parent
                text: "power_settings_new"
                iconSize: 22
                color: powerMa.containsMouse ? "#ff3b22" : "#ba2b18"
            }

            MouseArea {
                id: powerMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.poweroffClicked()
            }
        }

        // Reboot
        Rectangle {
            width: root.btnSize
            height: root.btnSize
            radius: root.btnSize / 2
            color: rebootMa.containsMouse ? "#2A1E0B" : "#000000"
            border.width: 1.5
            border.color: "#E8A33D"

            MaterialSymbol {
                anchors.centerIn: parent
                text: "restart_alt"
                iconSize: 22
                color: rebootMa.containsMouse ? "#ffbf57" : "#E8A33D"
            }

            MouseArea {
                id: rebootMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.rebootClicked()
            }
        }
    }
}
