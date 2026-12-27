import QtQuick

// A preview/confirmation is transient. A later persisted wallpaper always
// wins, including a change initiated by a keyboard shortcut or another tool.
QtObject {
    id: root
    property string configuredPath: ""
    property string previewPath: ""
    property string confirmedPath: ""
    property int confirmationTimeout: 8000
    readonly property string effectivePath: previewPath || confirmedPath || configuredPath

    function confirm(path: string) {
        previewPath = ""
        confirmedPath = path === configuredPath ? "" : path
    }

    onConfiguredPathChanged: {
        confirmedPath = ""
        previewPath = ""
    }
    onConfirmedPathChanged: {
        if (confirmedPath.length > 0) expiry.restart()
        else expiry.stop()
    }

    property Timer expiry: Timer {
        interval: root.confirmationTimeout
        repeat: false
        onTriggered: root.confirmedPath = ""
    }
}
