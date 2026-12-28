pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property var windowList: []
    property bool windowsReady: false
    // Keep the full native workspace list for compositor state and hidden
    // scratchpad/minimize workflows. The bar and preview use ordinaryWorkspaces.
    property var workspaces: []
    readonly property var ordinaryWorkspaces: workspaces.filter(ws => !root.isInternalWorkspace(ws))
    property var workspaceById: ({})
    property var activeWorkspace: null
    property var monitors: []
    property var focusedMonitor: null

    function isInternalWorkspace(ws) {
        return ws?.name === "zzz-term-scratchpad" || ws?.name === "zzz-minimized"
    }

    function ordinaryWorkspacesForMonitor(output) {
        return root.ordinaryWorkspaces.filter(ws => ws.output === output).sort((a, b) => a.idx - b.idx)
    }

    function focusOrdinaryWorkspace(id) {
        const ws = root.ordinaryWorkspaces.find(item => item.id === id)
        if (!ws) return false
        // The native API accepts a workspace name or a per-output index, not
        // its globally unique numeric id. Use the actual IPC reference.
        const reference = String(ws.name || ws.idx)
        if (ws.output && root.activeWorkspace?.output !== ws.output) {
            // Focus the target output first; indices are local to it.
            actionProc.command = ["bash", "-c", 'niri msg action focus-monitor "$1" && niri msg action focus-workspace "$2"', "_", ws.output, reference]
        } else {
            actionProc.command = ["niri", "msg", "action", "focus-workspace", reference]
        }
        actionProc.running = true
        return true
    }

    function switchOrdinaryWorkspace(number, output) {
        const ws = root.ordinaryWorkspacesForMonitor(output)[number - 1]
        return ws ? root.focusOrdinaryWorkspace(ws.id) : false
    }

    function switchWorkspaceRelative(direction, output) {
        const targetOutput = output || root.activeWorkspace?.output
        const active = root.workspaces.find(ws => ws.output === targetOutput && ws.is_active)
        const ordinary = root.ordinaryWorkspacesForMonitor(targetOutput)
        if (!ordinary.length) return
        if (!active) {
            root.focusOrdinaryWorkspace(ordinary[0].id)
            return
        }
        const next = direction === "next" ? ordinary.find(ws => ws.idx > active.idx)
            : ordinary.slice().reverse().find(ws => ws.idx < active.idx)
        const target = next || (root.isInternalWorkspace(active)
            ? (direction === "next" ? ordinary[ordinary.length - 1] : ordinary[0]) : null)
        if (target) root.focusOrdinaryWorkspace(target.id)
    }

    function normalizeWindow(w) {
        return {
            id: String(w.id),
            address: String(w.id),
            title: w.title ?? "",
            appId: w.app_id ?? "",
            class: w.app_id ?? "",
            workspaceId: w.workspace_id,
            floating: w.is_floating ?? false,
            fullscreen: w.is_fullscreen === true ? 1 : 0,
            focused: w.is_focused ?? false,
            width: w.layout?.window_size?.[0] ?? 0,
            height: w.layout?.window_size?.[1] ?? 0
        };
    }

    function focusWindow(id) {
        actionProc.command = ["niri", "msg", "action", "focus-window", "--id", id];
        actionProc.running = true;
    }
    function closeWindow(id) {
        actionProc.command = ["niri", "msg", "action", "close-window", "--id", id];
        actionProc.running = true;
    }
    function switchWorkspace(id) {
        actionProc.command = ["niri", "msg", "action", "focus-workspace", String(id)];
        actionProc.running = true;
    }
    function moveWindowToWorkspace(id, wsId) {
        actionProc.command = ["niri", "msg", "action", "move-window-to-workspace", "--window-id", id, String(wsId)];
        actionProc.running = true;
    }

    function monitorFor(screen) {
        if (!screen) return null;
        return root.monitors.find(m => m.name === screen.name) ?? null;
    }

    function activeWorkspaceForMonitor(monitorName) {
        if (!monitorName) return null;
        return root.workspaces.find(ws => ws.output === monitorName && ws.is_active) ?? null;
    }

    function biggestWindowForWorkspace(wsId) {
        const wins = root.windowList.filter(w => w.workspaceId === wsId);
        if (wins.length === 0) return null;
        return wins.reduce((a, b) => (a.width * a.height >= b.width * b.height ? a : b));
    }

    function fullscreenOnMonitor(monitorName) {
        const mon = root.monitors.find(m => m.name === monitorName);
        if (!mon || !mon.logical) return false;
        const ws = root.workspaces.find(w => w.output === monitorName && w.is_active);
        if (!ws) return false;
        return root.windowList.some(w => w.workspaceId === ws.id
            && w.width === mon.logical.width
            && w.height === mon.logical.height);
    }

    function monitorGeometry(screen) {
        const m = root.monitors.find(mm => mm.name === screen?.name);
        if (!m || !m.logical) return { x: 0, y: 0, scale: 1 };
        return { x: m.logical.x, y: m.logical.y, scale: m.logical.scale };
    }

    Process { id: actionProc }

    function updateAll() {
        getWindows.running = true;
        getWorkspaces.running = true;
        getOutputs.running = true;
    }

    Component.onCompleted: {
        updateAll();
        eventStream.running = true;
    }

    Process {
        id: getWindows
        command: ["niri", "msg", "-j", "windows"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.windowList = JSON.parse(text).map(root.normalizeWindow);
                    root.windowsReady = true;
                } catch (e) { console.log("[NiriBackend] windows parse error: " + e) }
            }
        }
    }

    Process {
        id: getWorkspaces
        command: ["niri", "msg", "-j", "workspaces"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const raw = JSON.parse(text);
                    root.workspaces = raw;
                    let byId = {};
                    for (const ws of raw) byId[ws.id] = ws;
                    root.workspaceById = byId;
                    root.activeWorkspace = raw.find(ws => ws.is_focused) ?? null;
                } catch (e) { console.log("[NiriBackend] workspaces parse error: " + e) }
            }
        }
    }

    Process {
        id: getOutputs
        command: ["niri", "msg", "-j", "outputs"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const raw = JSON.parse(text);
                    root.monitors = Object.keys(raw).map(name => {
                        const o = raw[name];
                        return {
                            name: name,
                            make: o.make ?? "",
                            model: o.model ?? "",
                            current_mode: o.current_mode,
                            modes: o.modes,
                            logical: o.logical
                        };
                    });
                    root.focusedMonitor = root.monitors.find(m => root.workspaces.find(ws => ws.output === m.name && ws.is_focused)) ?? null;
                } catch (e) { console.log("[NiriBackend] outputs parse error: " + e) }
            }
        }
    }

    Process {
        id: eventStream
        command: ["niri", "msg", "-j", "event-stream"]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: (line) => { if (line.trim().length > 0) refreshDebounce.restart() }
        }
        onExited: restartTimer.restart()
    }
    Timer { id: restartTimer; interval: 1000; onTriggered: eventStream.running = true }
    Timer { id: refreshDebounce; interval: 80; onTriggered: root.updateAll() }
}
