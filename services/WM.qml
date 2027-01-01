pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string compositor: detectCompositor()
    property QtObject backend: null

    function switchWorkspaceRelative(direction, output) {
        if (compositor === "niri") backend?.switchWorkspaceRelative(direction, output)
        else backend?.switchWorkspaceRelative(direction)
    }

    function detectCompositor() {
        const desktop = (Quickshell.env("XDG_CURRENT_DESKTOP") ?? "").toLowerCase();
        const session = (Quickshell.env("XDG_SESSION_DESKTOP") ?? "").toLowerCase();
        const combined = desktop + " " + session;

        if (combined.includes("hyprland")) return "hyprland";
        if (combined.includes("niri")) return "niri";
        if (combined.includes("sway")) return "sway";
        if (combined.includes("mango")) return "mango";
        return "unknown";
    }

    Component { id: hyprlandComp; HyprlandBackend {} }
    Component { id: niriComp; NiriBackend {} }
    // Component { id: swayComp; SwayBackend {} }
    // Component { id: mangoComp; MangoBackend {} }

    Component.onCompleted: {
        switch (root.compositor) {
        case "hyprland": backend = hyprlandComp.createObject(root); break;
        case "niri":     backend = niriComp.createObject(root); break;
        // case "sway":  backend = swayComp.createObject(root); break;
        // case "mango": backend = mangoComp.createObject(root); break;
        default:
            console.log("[WM] Unknown compositor: " + root.compositor + ", falling back to Hyprland backend");
            backend = hyprlandComp.createObject(root);
        }
    }

    // Proxies
    readonly property var windowList: backend?.windowList ?? []
    readonly property var workspaces: backend?.workspaces ?? []
    readonly property var ordinaryWorkspaces: compositor === "niri" ? backend?.ordinaryWorkspaces ?? [] : workspaces
    readonly property var workspaceById: backend?.workspaceById ?? ({})
    readonly property var activeWorkspace: backend?.activeWorkspace ?? null
    readonly property var monitors: backend?.monitors ?? []
    readonly property var focusedMonitor: backend?.focusedMonitor ?? null

    function focusWindow(id) { backend?.focusWindow(id) }
    function closeWindow(id) { backend?.closeWindow(id) }
    function switchWorkspace(id) { backend?.switchWorkspace(id) }
    function isInternalNiriWorkspace(ws) { return compositor === "niri" && (backend?.isInternalWorkspace(ws) ?? false) }
    function focusOrdinaryWorkspace(id) {
        return compositor === "niri" ? backend?.focusOrdinaryWorkspace(id) ?? false : false
    }
    function switchOrdinaryWorkspace(number, output) {
        if (compositor === "niri") return backend?.switchOrdinaryWorkspace(number, output) ?? false
        backend?.switchWorkspace(number)
        return true
    }
    function moveWindowToWorkspace(id, wsId, keepFocus) { return backend?.moveWindowToWorkspace(id, wsId, keepFocus) }
    function monitorFor(screen) { return backend?.monitorFor(screen) ?? null }
    function activeWorkspaceForMonitor(monitorName) { return backend?.activeWorkspaceForMonitor(monitorName) ?? null }
    function biggestWindowForWorkspace(wsId) { return backend?.biggestWindowForWorkspace(wsId) ?? null }
    function fullscreenOnMonitor(monitorName) { return backend?.fullscreenOnMonitor(monitorName) ?? false }
    function monitorGeometry(screen) { return backend?.monitorGeometry(screen) ?? { x: 0, y: 0, scale: 1 } }
}
