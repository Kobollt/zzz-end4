import QtQuick

// Pure per-monitor decision for the raw Hyprland and normalized Niri
// snapshots. Floating windows do not ordinarily occupy the dock edge.
QtObject {
    id: root
    property var monitor: null
    property var workspaceById: ({})
    property var clients: []
    property bool screenLocked: false
    property bool dockEnabled: true
    property bool launchpadOpen: false
    property bool wallpaperSelectorOpen: false

    property var workspaceId: monitor?.activeWorkspace?.id
    property bool snapshotReady: true
    property bool compositorFullscreen: false
    readonly property bool hasBlockingWindows: {
        if (workspaceId === undefined || workspaceId === null)
            return false
        // A compositor fullscreen/maximized client deliberately covers the
        // dock, even if its floating flag is still true.
        if (compositorFullscreen || workspaceById[workspaceId]?.hasfullscreen)
            return true
        for (const client of clients) {
            if ((client?.workspace?.id ?? client?.workspaceId) !== workspaceId || client.mapped === false)
                continue
            if (client.floating !== true || Number(client.fullscreen ?? 0) > 0)
                return true
        }
        return false
    }
    readonly property bool visible: snapshotReady && !screenLocked && dockEnabled && !hasBlockingWindows
        && !launchpadOpen && !wallpaperSelectorOpen
}
