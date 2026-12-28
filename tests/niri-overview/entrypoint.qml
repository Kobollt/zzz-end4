import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.overview as Overview
import qs.modules.ii.settings as Settings

ShellRoot {
    Overview.Overview { id: overview }
    FloatingWindow {
        id: optionsWindow
        visible: qa.stage >= 6
        width: 1180; height: 780
        Settings.SettingsContent { id: settings; anchors.fill: parent; presented: optionsWindow.visible; pageActivated: optionsWindow.visible }
    }
    FileView { id: actions; path: "/tmp/qa/state/actions"; blockLoading: false }
    Process { id: command }
    Timer {
        id: qa
        interval: 180; repeat: true; running: true
        property int stage: -1
        property int ticks: 0
        property double started: 0
        property real oldWidth: 0
        property var field: null
        function next() { stage++; started=Date.now() }
        function check(condition, message) { if (!condition) throw new Error(message) }
        function invoke(method) {
            command.command = ["qs", "--no-color", "-p", "/tmp/qa/fixture/shell.qml", "ipc", "call", "search", method]
            command.running = true
        }
        function find(item, predicate) {
            if (!item) return null
            if (predicate(item)) return item
            for (const child of item.children ?? []) { const match=find(child,predicate); if(match) return match }
            return null
        }
        onTriggered: {
            if (++ticks > 120) { console.log("QA_FAIL_NIRI_OVERVIEW timeout",stage); Qt.quit();return }
            if (!Config.ready || !WM.backend?.windowsReady || !WM.activeWorkspace?.output) return
            const elapsed=Date.now()-started
            try {
                if (stage===-1) {
                    check(WM.compositor==="niri", "wrong compositor")
                    Config.options.overview.enable=true; Config.options.overview.scale=.18; Config.options.overview.centerIcons=true
                    invoke("workspacesToggle"); next()
                } else if (stage===0 && elapsed>=600) {
                    check(GlobalStates.overviewOpen && overview.workspacePreviewLoaded, "preview not loaded")
                    const preview=overview.workspacePreview
                    check(preview.workspaces.length===2, "wrong workspaces: "+JSON.stringify(preview.workspaces))
                    check(preview.windowsForWorkspace(101).length===2, "real IPC windows not displayed")
                    check(preview.windowsForWorkspace(102).length===1, "inactive workspace not displayed")
                    oldWidth=preview.cardWidth
                    Config.options.overview.scale=.30; Config.options.overview.centerIcons=false; next()
                } else if (stage===1 && elapsed>=350) {
                    const preview=overview.workspacePreview
                    check(preview.cardWidth>oldWidth && !preview.centerIcons, "preview settings not applied")
                    preview.activateWorkspace(preview.workspaces[1]); next()
                } else if (stage===2 && elapsed>=400) {
                    check(!GlobalStates.overviewOpen, "workspace activation did not close")
                    actions.reload(); next()
                } else if (stage===3 && elapsed>=300) {
                    check(actions.text().includes('focus-workspace 2'), 'internal ID sent instead of index: '+actions.text())
                    invoke("workspacesToggle"); next()
                } else if (stage===4 && elapsed>=600) {
                    check(overview.workspacePreviewLoaded, "preview failed to reopen")
                    overview.workspacePreview.activateWindow(overview.workspacePreview.windowsForWorkspace(101)[0]); next()
                } else if (stage===5 && elapsed>=350) {
                    check(!GlobalStates.overviewOpen, "window activation did not close")
                    Config.options.overview.enable=false
                    invoke("workspacesToggle"); next()
                } else if (stage===6 && elapsed>=650) {
                    check(GlobalStates.overviewOpen && !overview.workspacePreviewLoaded, "disable overview broke shell search or retained preview")
                    GlobalStates.overviewOpen=false
                    Config.options.overview.enable=true
                    invoke("clipboardToggle"); next()
                } else if (stage===7 && elapsed>=650) {
                    check(GlobalStates.overviewOpen && !overview.workspacePreviewLoaded, "clipboard created unnecessary workspace preview")
                    GlobalStates.overviewOpen=false
                    field=find(settings, i=>typeof i.clearSearch==="function" && i.matches!==undefined)
                    check(!!field, "settings search missing")
                    field.text="Overview"; next()
                } else if (stage===8 && elapsed>=1500) {
                    if (!settings.activePageLoader?.item || settings.pendingPage!==-1) return
                    const section=find(settings.activePageLoader.item, i=>i.objectName==="overview-settings")
                    check(settings.currentPage===4 && section?.visible, "Overview absent from real Interface Settings")
                    check(!!find(section, i=>i.text==="Enable" && i.visible), "Enable hidden")
                    check(!!find(section, i=>i.text==="Center icons" && i.visible), "Center icons hidden")
                    check(!!find(section, i=>i.text==="Scale (%)" && i.visible), "Scale hidden")
                    check(!find(section, i=>i.text==="Style" && i.visible), "Hyprland style exposed")
                    check(!field.matches.some(r=>r.group==="Overview" && r.name==="Style"), "unsupported settings indexed")
                    actions.reload(); next()
                } else if (stage===9 && elapsed>=300) {
                    check(actions.text().includes('focus-window --id 10'), "wrong window IPC ID")
                    console.log("QA_PASS_NIRI_OVERVIEW",10); Qt.quit()
                }
            } catch(e) { console.log("QA_FAIL_NIRI_OVERVIEW",stage,e.message); Qt.quit() }
        }
    }
}
