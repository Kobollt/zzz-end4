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
    readonly property var focusedMonitor: monitors.find(m => root.workspaces.some(ws => ws.output === m.name && ws.is_focused)) ?? null

    function isInternalWorkspace(ws) {
        return ws?.name === "zzz-term-scratchpad" || ws?.name === "zzz-minimized"
    }

    function ordinaryWorkspacesForMonitor(output) {
        return root.ordinaryWorkspaces.filter(ws => ws.output === output).sort((a, b) => a.idx - b.idx)
    }

    function focusWorkspaceRecord(ws) {
        if (!ws) return false
        // The native API accepts a workspace name or a per-output index, not
        // its globally unique numeric id. Use the actual IPC reference.
        const reference = String(ws.name || ws.idx)
        if (ws.output && root.activeWorkspace?.output !== ws.output) {
            // Pass the validated CLI and references as separate positional
            // arguments; neither socket path nor workspace names become code.
            actionProc.command = ["bash", "-c", '"$1" msg action focus-monitor "$2" && "$1" msg action focus-workspace "$3"', "_", NiriIpc.executable, ws.output, reference]
        } else {
            actionProc.command = NiriIpc.command(["action", "focus-workspace", reference])
        }
        actionProc.running = true
        return true
    }

    function focusOrdinaryWorkspace(id) {
        return root.focusWorkspaceRecord(root.ordinaryWorkspaces.find(item => item.id === id))
    }

    function promoteEmptyWorkspace(id) {
        const ws = root.ordinaryWorkspaces.find(w => w.id === id)
        if (!ws || ws.name || ws.output !== root.activeWorkspace?.output || actionProc.running || root.windowList.some(w => w.workspaceId === id)) return false
        const ordinary = root.ordinaryWorkspacesForMonitor(ws.output)
        const raw = root.workspaces.filter(w => w.output === ws.output).sort((a,b) => a.idx-b.idx)
        if (ordinary[ordinary.length - 1]?.id !== id || raw[raw.length - 1]?.id !== id) return false
        let n = ordinary.length
        while (root.workspaces.some(w => w.name === `Workspace ${n}`)) n++
        actionProc.command = NiriIpc.command(["action", "set-workspace-name", `Workspace ${n}`, "--workspace", String(ws.idx)])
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
        actionProc.command = NiriIpc.command(["action", "focus-window", "--id", String(id)]);
        actionProc.running = true;
    }
    function closeWindow(id) {
        actionProc.command = NiriIpc.command(["action", "close-window", "--id", String(id)]);
        actionProc.running = true;
    }
    function switchWorkspace(id) {
        return root.focusWorkspaceRecord(root.workspaceById[id]);
    }
    function moveWindowToWorkspace(id, wsId, keepFocus) {
        const ws = root.workspaceById[wsId]
        const win = root.windowList.find(w => w.id === String(id))
        const source = win ? root.workspaceById[win.workspaceId] : null
        // An unnamed reference is local to an output. Do not silently move
        // to an unrelated workspace on another output.
        if (!ws || !source || (!ws.name && ws.output !== source.output)) return false
        actionProc.command = NiriIpc.command(["action", "move-window-to-workspace", "--window-id", String(id), ...(keepFocus ? ["--focus", "false"] : []), String(ws.name || ws.idx)]);
        actionProc.running = true;
        return true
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

    property bool windowsDirty: false
    property bool workspacesDirty: false
    property bool outputsDirty: false

    function requestRefresh(windows, workspaces, outputs) {
        windowsDirty = windowsDirty || windows
        workspacesDirty = workspacesDirty || workspaces
        outputsDirty = outputsDirty || outputs
        // Fixed batching, not a trailing debounce: continuous events cannot
        // postpone an actual workspace switch indefinitely.
        if (!refreshBatch.running) refreshBatch.start()
    }
    function flushRefresh() {
        if (!NiriIpc.ready) return
        if (windowsDirty && !getWindows.running) { windowsDirty = false; getWindows.running = true }
        if (workspacesDirty && !getWorkspaces.running) { workspacesDirty = false; getWorkspaces.running = true }
        if (outputsDirty && !getOutputs.running) { outputsDirty = false; getOutputs.running = true }
        if (windowsDirty || workspacesDirty || outputsDirty) refreshBatch.start()
    }
    function updateAll() { requestRefresh(true, true, true) }
    Timer { id: refreshBatch; interval: 80; onTriggered: root.flushRefresh() }
    Connections {
        target: NiriIpc
        function onReadyChanged() { if (NiriIpc.ready) root.updateAll() }
        function onSnapshotInvalidated(windows, workspaces, outputs) {
            root.requestRefresh(windows, workspaces, outputs)
        }
    }
    Component.onCompleted: {
        NiriIpc.start()
        if (NiriIpc.ready) updateAll()
    }

    Process {
        id: getWindows
        command: NiriIpc.command(["-j", "windows"])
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
        command: NiriIpc.command(["-j", "workspaces"])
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
        command: NiriIpc.command(["-j", "outputs"])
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
                } catch (e) { console.log("[NiriBackend] outputs parse error: " + e) }
            }
        }
    }

}
