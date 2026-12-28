pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.common

// The two bar layouts and their icon container share the same visibility rules.
Singleton {
    property bool microphoneMuted: Audio.source?.audio?.muted ?? false
    property bool bluetoothAvailable: BluetoothStatus.available
    readonly property bool volume: Config.options.bar.indicators.showVolume
    readonly property bool mutedMicrophone: Config.options.bar.indicators.showMutedMicrophone && microphoneMuted
    readonly property bool keyboardLayout: Config.options.bar.indicators.showKeyboardLayout
    readonly property bool network: Config.options.bar.indicators.showNetwork
    readonly property bool bluetooth: Config.options.bar.indicators.showBluetooth && bluetoothAvailable
    readonly property bool notifications: Config.options.bar.indicators.showNotifications && (Notifications.silent || Notifications.unread > 0)
    readonly property bool hasVisibleIcons: volume || mutedMicrophone || keyboardLayout || network || bluetooth || notifications
}
