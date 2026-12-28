import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Item {
    id: root
    property bool borderless: Config.options.bar.borderless
    property bool showDate: Config.options.bar.verbose
    property bool vertical: Config.options.bar.vertical
    property bool isMaterial: Config.options.bar.cornerStyle === 3

    readonly property color foreground: isMaterial ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
    readonly property bool hasVisibleIcons: BarSystemIcons.hasVisibleIcons
    visible: hasVisibleIcons
    enabled: hasVisibleIcons
    implicitWidth: hasVisibleIcons ? (vertical ? 32 : iconGrid.implicitWidth + 4) : 0
    implicitHeight: hasVisibleIcons ? (vertical ? iconGrid.implicitHeight + 4 : 32) : 0

    MouseArea {
        objectName: "systemIconsClickTarget"
        anchors.fill: parent
        enabled: root.hasVisibleIcons
        onPressed: {
            GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
        }
    }

    // Grid naturally omits hidden children, so conditional icons and settings
    // toggles never leave blank cells (in either direction).
    Grid {
        id: iconGrid
        objectName: "systemIconsGrid"
        anchors.centerIn: parent
        columns: root.vertical ? 1 : 6
        spacing: root.isMaterial ? 2 : 10
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter

        MaterialSymbol {
            objectName: "volumeIcon"
            visible: BarSystemIcons.volume
            text: Audio.sink?.audio?.muted ? "volume_off" : "volume_up"
            iconSize: Appearance.font.pixelSize.larger
            color: root.foreground
        }
        MaterialSymbol {
            objectName: "mutedMicrophoneIcon"
            visible: BarSystemIcons.mutedMicrophone
            text: "mic_off"
            iconSize: Appearance.font.pixelSize.larger
            color: root.foreground
        }
        Loader {
            objectName: "keyboardLayoutIcon"
            active: BarSystemIcons.keyboardLayout
            visible: active
            height: Appearance.font.pixelSize.larger + 2
            source: "HyprlandXkbIndicator.qml"
            onLoaded: item.color = root.foreground
        }
        MaterialSymbol {
            objectName: "networkIcon"
            visible: BarSystemIcons.network
            text: Network.materialSymbol
            iconSize: Appearance.font.pixelSize.larger
            color: root.foreground
        }
        MaterialSymbol {
            objectName: "bluetoothIcon"
            visible: BarSystemIcons.bluetooth
            text: BluetoothStatus.connected ? "bluetooth_connected" : BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled"
            iconSize: Appearance.font.pixelSize.larger
            color: root.foreground
        }
        Loader {
            objectName: "notificationsIcon"
            active: BarSystemIcons.notifications
            visible: active
            source: "NotificationUnreadCount.qml"
        }
    }
}
