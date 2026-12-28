import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.models
import qs.modules.ii.overview as Overview
import qs.modules.ii.settings as Settings

ShellRoot {
    Overview.Overview { id: overview }
    WorkspaceModel { id: workspaceModel; screen: ({name: "headless"}) }
    FileView { id: activeFixture; path: "/tmp/qa/state/active-workspace"; blockLoading: false }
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
        property bool searchedStyle: false
        property bool selectedStyle: false
        property bool capturing: false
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
            if (capturing) return
            if (++ticks > 120) { console.log("QA_FAIL_NIRI_OVERVIEW timeout",stage); Qt.quit();return }
            if (!Config.ready || !WM.backend?.windowsReady || !WM.activeWorkspace?.output) return
            const elapsed=Date.now()-started
            try {
                if (stage===-1) {
                    check(WM.compositor==="niri", "wrong compositor")
                    check(WM.workspaces.length===6 && WM.ordinaryWorkspaces.length===4, "ordinary projection discarded raw state")
                    check(WM.workspaceById[900].name==="zzz-term-scratchpad", "raw stash identity lost")
                    check(workspaceModel._niriRealId(2)===102, "bar visual #2 maps to stash")
                    check(workspaceModel.biggestWindowForNumber(2)?.class==="firefox", "bar #2 missing ordinary Firefox")
                    check(workspaceModel._niriRealId(3)===104, "named ordinary workspace misnumbered")
                    check(!workspaceModel.activateWorkspaceNumber(4), "nonexistent ordinary slot selected an internal workspace")
                    check(!WM.focusOrdinaryWorkspace(900) && !WM.focusOrdinaryWorkspace(901), "stash focus available from ordinary UI")
                    Config.options.overview.enable=true; Config.options.overview.style="default"; Config.options.overview.scale=.18; Config.options.overview.centerIcons=true
                    invoke("workspacesToggle"); next()
                } else if (stage===0 && elapsed>=600) {
                    check(GlobalStates.overviewOpen && overview.workspacePreviewLoaded, "preview not loaded")
                    const preview=overview.workspacePreview
                    check(!preview.niriStyle && preview.implicitWidth > preview.implicitHeight, "default layout not horizontal")
                    check(preview.workspaces.length===3, "wrong workspaces: "+JSON.stringify(preview.workspaces))
                    check(preview.workspaces.map(ws => ws.id).join(",")==="101,102,104", "internal stashes leaked into preview")
                    check(preview.ordinaryNumber(102)===2 && preview.ordinaryNumber(104)===3, "overview numbers not compacted")
                    check(preview.windowsForWorkspace(101).length===2, "real IPC windows not displayed")
                    check(preview.windowsForWorkspace(102).length===1 && preview.windowsForWorkspace(102)[0].appId==="firefox", "inactive ordinary Firefox not displayed")
                    check(!preview.windowsForWorkspace(900).length && !preview.windowsForWorkspace(901).length, "internal windows exposed")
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
                    check(actions.text().includes('focus-workspace 3'), 'actual index not used: '+actions.text())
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
                    if (!searchedStyle) {
                        check(!!find(section, i=>i.text==="Enable" && i.visible), "Enable hidden")
                        check(!!find(section, i=>i.text==="Center icons" && i.visible), "Center icons hidden")
                        check(!!find(section, i=>i.text==="Scale (%)" && i.visible), "Scale hidden")
                        check(field.matches.some(r=>r.group==="Overview" && r.name==="Style"), "style not indexed")
                        field.text="Niri Like"
                        searchedStyle=true
                        started=Date.now()
                        return
                    }
                    const style=find(section, i=>i.text==="Style" && i.visible && i.selected!==undefined)
                    check(!!style, "Style selector missing")
                    check(style.options.some(o=>o.value==="niri" && o.displayName==="Niri Like"), "Niri Like choice missing")
                    check(field.matches.some(r=>r.group==="Overview" && r.name==="Niri Like"), "Niri Like not searchable")
                    const choice=find(style, i=>i.buttonText==="Niri Like" && i.visible)
                    check(!!choice, "Niri Like button not visible")
                    if (!selectedStyle) {
                        choice.clicked()
                        check(Config.options.overview.style==="niri" && choice.toggled, "Style setting not applied")
                        selectedStyle=true
                        started=Date.now()
                        return
                    }
                    check(choice.toggled && Config.options.overview.style==="niri", "Style did not remain selected")
                    actions.reload()
                    capturing=true
                    check(settings.grabToImage(result=>{
                        check(result.saveToFile("/tmp/qa/settings-niri-like.png"), "settings capture failed")
                        capturing=false
                        invoke("workspacesToggle"); next()
                    }), "settings screenshot request failed")
                } else if (stage===9 && elapsed>=800) {
                    check(overview.workspacePreviewLoaded && overview.workspacePreview.niriStyle, "Niri Like preview did not open")
                    const p=overview.workspacePreview
                    check(p.implicitHeight>p.cardHeight+20 && p.implicitHeight<=p.maximumPreviewHeight, "vertical viewport not bounded")
                    check(p.implicitWidth===p.cardWidth+20 && p.workspaces.map(ws=>ws.id).join(",")==="101,102,104", "vertical layout or real IDs wrong")
                    capturing=true
                    check(p.grabToImage(result=>{
                        check(result.saveToFile("/tmp/qa/vertical-preview.png"), "preview capture failed")
                        GlobalStates.overviewOpen=false
                        check(actions.text().includes('focus-window --id 10'), "wrong window IPC ID")
                        check(workspaceModel.activateWorkspaceNumber(2), "bar #2 cannot focus ordinary workspace")
                        capturing=false
                        next()
                    }), "preview screenshot request failed")
                } else if (stage===10 && elapsed>=300) {
                    WM.switchWorkspaceRelative("next", "headless"); next()
                } else if (stage===11 && elapsed>=300) {
                    check(workspaceModel.activateWorkspaceNumber(3), "named ordinary slot cannot be activated"); next()
                } else if (stage===12 && elapsed>=300) {
                    check(WM.switchOrdinaryWorkspace(1,"other-output"), "secondary output workspace unavailable"); next()
                } else if (stage===13 && elapsed>=350) {
                    actions.reload(); activeFixture.setText("901"); next()
                } else if (stage===14 && elapsed>=500) {
                    if (WM.activeWorkspace?.id!==901) return
                    check(workspaceModel.specialWorkspaceActive && workspaceModel.specialWorkspaceName==="Minimized", "active stash presented as regular workspace")
                    check(workspaceModel.activeNumber===2 && workspaceModel._niriRealId(2)===102, "stash hijacked normal #2")
                    const lines=actions.text().trim().split("\n")
                    check(lines.filter(a => a==="focus-workspace 3").length===3, "preview, bar, or scroll routed incorrectly: "+lines.join("; "))
                    check(lines.includes("focus-workspace reading"), "ordinary name not used")
                    check(lines.includes("focus-monitor other-output") && lines.includes("focus-workspace 1"), "secondary monitor not focused")
                    check(!lines.some(a => ["focus-workspace 2","focus-workspace 102","focus-workspace 900","focus-workspace 901","focus-workspace zzz-minimized","focus-workspace zzz-term-scratchpad"].includes(a)), "stash or native ID selected via regular UI")
                    console.log("QA_PASS_NIRI_OVERVIEW",15); Qt.quit()
                }
            } catch(e) { console.log("QA_FAIL_NIRI_OVERVIEW",stage,e.message); Qt.quit() }
        }
    }
}
