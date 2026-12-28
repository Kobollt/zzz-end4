pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.services
import qs.modules.common as C

NestableObject {
    id: root

    required property var screen
    readonly property string monitorName: screen?.name ?? ""

    readonly property var hyprMonitor: WM.compositor === "hyprland" ? Hyprland.monitorFor(screen) : null
    readonly property var liveMonitorData: WM.compositor === "hyprland"
        ? HyprlandData.monitors.find(m => m.id === hyprMonitor?.id)
        : null

    readonly property Toplevel activeWindow: ToplevelManager.activeToplevel
    readonly property int shownCount: C.Config.options.bar.workspaces.shown

    readonly property var niriOrdinaryWorkspaces: WM.compositor === "niri"
        ? WM.ordinaryWorkspaces.filter(ws => ws.output === root.monitorName).sort((a,b) => a.idx - b.idx) : []
    readonly property var activeNiriWorkspace: WM.compositor === "niri"
        ? WM.workspaces.find(ws => ws.output === root.monitorName && ws.is_active) ?? null : null

    readonly property int activeNumber: {
        if (WM.compositor === "hyprland")
            return hyprMonitor?.activeWorkspace?.id ?? 1
        const index = root.niriOrdinaryWorkspaces.findIndex(ws => ws.id === root.activeNiriWorkspace?.id)
        if (index >= 0) return index + 1
        // The active stash has no normal number. Keep the nearest ordinary
        // group visible without treating the stash as a numbered workspace.
        return Math.max(1, root.niriOrdinaryWorkspaces.filter(ws => ws.idx < (root.activeNiriWorkspace?.idx ?? 1)).length)
    }

    readonly property bool currentWorkspaceNotFake: WM.compositor === "hyprland"
        ? (activeWindow?.activated ?? false) // Active empty workspace = fake. At least, that's how I like to call it.
        : true 
    readonly property int fakeWorkspace: currentWorkspaceNotFake ? -9999 : activeNumber

    readonly property int group: Math.floor((activeNumber - 1) / shownCount)

    readonly property var specialWorkspace: WM.compositor === "hyprland" ? liveMonitorData?.specialWorkspace
        : (WM.isInternalNiriWorkspace(root.activeNiriWorkspace) ? root.activeNiriWorkspace : null)
    readonly property string specialWorkspaceName: WM.compositor === "niri"
        ? (specialWorkspace?.name === "zzz-minimized" ? "Minimized" : "Scratchpad")
        : (specialWorkspace?.name.replace("special:", "") ?? "special")
    readonly property bool specialWorkspaceActive: WM.compositor === "hyprland" ? specialWorkspaceName !== "" : !!specialWorkspace

    property list<bool> occupied: []
    property list<var> biggestWindow: occupied.map((_, index) => {
        const number = getWorkspaceIdAt(index)
        return root.biggestWindowForNumber(number)
    })

    function getWorkspaceId(group, index) {
        return group * root.shownCount + index + 1
    }
    function getWorkspaceIdAt(index) {
        return root.getWorkspaceId(root.group, index)
    }

    function _niriRealId(number) {
        return root.niriOrdinaryWorkspaces[number - 1]?.id ?? null
    }

    function activateWorkspaceNumber(number) {
        return WM.switchOrdinaryWorkspace(number, root.monitorName)
    }

    function biggestWindowForNumber(number) {
        if (WM.compositor === "hyprland") {
            // Pyprland moves the focused dropdown onto a workspace with larger tiled windows.
            if (activeWindow?.appId === "kitty-dropterm") {
                const terminal = HyprlandData.clientForToplevel(activeWindow)
                if (terminal?.workspace?.id === number) return terminal
            }
            return HyprlandData.biggestWindowForWorkspace(number)
        }

        const realId = root._niriRealId(number)
        if (realId === null) return null
        const winsInWs = WM.windowList.filter(w => w.workspaceId === realId)
        if (winsInWs.length === 0) return null
        const win = winsInWs.find(w => w.focused) ?? winsInWs[0]
        return { class: win.appId, title: win.title, id: win.id }
    }

    function updateWorkspaceOccupied() {
        if (WM.compositor === "hyprland") {
            root.occupied = Array.from({ length: root.shownCount }, (_, i) => {
                const thisWorkspaceId = getWorkspaceId(root.group, i)
                return Hyprland.workspaces.values.some(ws => ws.id === thisWorkspaceId)
            })
        } else {
            root.occupied = Array.from({ length: root.shownCount }, (_, i) => {
                const number = getWorkspaceId(root.group, i)
                const realId = root._niriRealId(number)
                if (realId === null) return false
                return WM.windowList.some(w => w.workspaceId === realId)
            })
        }
    }

    Component.onCompleted: updateWorkspaceOccupied()

    // Hyprland
    Connections {
        target: Hyprland.workspaces
        enabled: WM.compositor === "hyprland"
        function onValuesChanged() {
            root.updateWorkspaceOccupied()
        }
    }
    Connections {
        target: Hyprland
        enabled: WM.compositor === "hyprland"
        function onFocusedWorkspaceChanged() {
            root.updateWorkspaceOccupied()
        }
    }

    // Niri
    Connections {
        target: WM
        enabled: WM.compositor !== "hyprland"
        function onWorkspacesChanged() {
            root.updateWorkspaceOccupied()
        }
        function onWindowListChanged() {
            root.updateWorkspaceOccupied()
        }
    }

    onNiriOrdinaryWorkspacesChanged: updateWorkspaceOccupied()
    onGroupChanged: {
        updateWorkspaceOccupied()
    }
}