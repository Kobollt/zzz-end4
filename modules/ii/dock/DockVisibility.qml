import QtQuick

// Pure per-monitor visibility decision. Hyprland's workspace window count
// includes floating clients; use its already available client snapshot instead
// of treating every window as a tiled workspace occupant.
QtObject {
    id: root
    property var monitor: null
    property var workspaceById: ({})
    property var clients: []
    property bool screenLocked: false
    property bool dockEnabled: true
    property bool launchpadOpen: false
    property bool wallpaperSelectorOpen: false

    readonly property var workspaceId: monitor?.activeWorkspace?.id
    readonly property bool hasBlockingWindows: {
        if (workspaceId === undefined || workspaceId === null)
            return false
        // A compositor fullscreen/maximized client deliberately covers the
        // dock, even if its floating flag is still true.
        if (workspaceById[workspaceId]?.hasfullscreen)
            return true
        for (const client of clients) {
            if (client?.workspace?.id !== workspaceId || client.mapped === false)
                continue
            if (client.floating !== true || Number(client.fullscreen ?? 0) > 0)
                return true
        }
        return false
    }
    readonly property bool visible: !screenLocked && dockEnabled && !hasBlockingWindows
        && !launchpadOpen && !wallpaperSelectorOpen
}
