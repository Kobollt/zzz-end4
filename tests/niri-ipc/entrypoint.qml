import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common

ShellRoot {
    // Actual singleton backend and keyboard service in one QML process.
    FileView { id: queryLog; path:"/tmp/qa/state/queries"; blockLoading:false }
    FileView { id: active; path:"/tmp/qa/state/active"; blockLoading:false }
    FileView { id: keyboard; path:"/tmp/qa/state/keyboard"; blockLoading:false }
    FileView { id: flood; path:"/tmp/qa/state/meaningful-flood"; blockLoading:false }
    FileView { id: disconnect; path:"/tmp/qa/state/disconnect"; blockLoading:false }
    Timer {
        id: qa
        interval: 180; repeat:true; running:true
        property int stage:-1
        property int ticks:0
        property double started:0
        property var baseline: null
        property bool refreshedLog: false
        function check(x,msg){if(!x)throw new Error(msg)}
        function next(){stage++;started=Date.now();queryLog.reload()}
        function count(){const rows=queryLog.text().trim().split("\n");const counts={};for(const row of rows)counts[row]=(counts[row]??0)+1;return counts}
        onTriggered: {
            if (++ticks>80){console.log("QA_FAIL_NIRI_IPC timeout",stage);Qt.quit();return}
            // Referencing NiriXkb starts the shared consumer.
            const xkb=NiriXkb.currentIdx
            if (!Config.ready || !WM.backend?.windowsReady || !WM.activeWorkspace || !NiriIpc.ready || !NiriXkb.layoutNames.length) return
            const elapsed=Date.now()-started
            try {
                if(stage===-1){
                    check(WM.compositor==="niri" && NiriIpc.connected,"not connected")
                    const candidate=NiriIpc.candidateForSocket(Quickshell.env("NIRI_SOCKET"))
                    check(candidate.startsWith("/proc/") && NiriIpc.executable===candidate,"matching CLI not selected: "+NiriIpc.executable)
                    check(NiriIpc.candidateForSocket("/tmp/niri.qa.0.sock")==="" && NiriIpc.candidateForSocket("/tmp/test.sock")==="", "bad socket accepted")
                    check(NiriIpc.validExecutable("/usr/bin/niri") && NiriIpc.validExecutable("/custom/niri-zoom (deleted)") && !NiriIpc.validExecutable("/usr/bin/python3"),"binary validation")
                    check(WM.activeWorkspace.id===101 && xkb===0,"initial snapshot")
                    next()
                }else if(stage===0 && elapsed>=600){
                    baseline=count();check(baseline["event-stream"]===1 && baseline.windows>=1 && baseline.workspaces>=1 && baseline.outputs>=1 && baseline["keyboard-layouts"]>=1,"initial query counts "+JSON.stringify(baseline));next()
                }else if(stage===1 && elapsed>=700){
                    let now=count()
                    check(JSON.stringify(now)===JSON.stringify(baseline),"Zoom/Casts/Overview flooded queries "+JSON.stringify(now))
                    active.setText("102");keyboard.setText("1");flood.setText("yes");next()
                }else if(stage===2 && elapsed>=400){
                    check(WM.activeWorkspace.id===102 && NiriXkb.currentIdx===1,"meaningful event starved by flood")
                    flood.setText("no");next()
                }else if(stage===3 && elapsed>=500){
                    let now=count()
                    check(now.windows>baseline.windows && now.workspaces>baseline.workspaces && now["keyboard-layouts"]>baseline["keyboard-layouts"],"correct queries not refreshed")
                    check(now.outputs===baseline.outputs && now["event-stream"]===1,"unnecessary output queries or reconnect")
                    console.log("QA_NIRI_IPC_COUNTS",JSON.stringify(baseline),JSON.stringify(now))
                    check(WM.backend.switchWorkspace(102),"workspace id routing");next()
                }else if(stage===4 && elapsed>=350){
                    check(WM.backend.moveWindowToWorkspace("10",102),"move id routing");next()
                }else if(stage===5 && elapsed>=350){
                    check(!WM.backend.moveWindowToWorkspace("10",999),"unknown workspace accepted")
                    check(WM.backend.moveWindowToWorkspace("10",201),"named cross-monitor target unsupported");next()
                }else if(stage===6 && elapsed>=350){
                    if(!refreshedLog){queryLog.reload();refreshedLog=true;started=Date.now();return}
                    const rows=queryLog.text().split("\n")
                    check(rows.includes("action focus-workspace 3") && rows.includes("action move-window-to-workspace --window-id 10 3") && rows.includes("action move-window-to-workspace --window-id 10 reading"),"incorrect native action refs "+rows.join("; "))
                    check(!rows.some(r=>r.includes("focus-workspace 102")||r.includes("workspace --window-id 10 102")||r==="wrong-cli"),"stock CLI or IPC id leaked")
                    disconnect.setText("yes");refreshedLog=false;next()
                }else if(stage===7 && elapsed>=1800){
                    if(!refreshedLog){queryLog.reload();refreshedLog=true;return}
                    const now=count()
                    check(NiriIpc.connected && now["event-stream"]===2,"shared reconnect failed")
                    check(now.outputs===baseline.outputs+1,"reconnect did not refresh outputs exactly once: "+JSON.stringify(now))
                    console.log("QA_PASS_NIRI_IPC",8);Qt.quit()
                }
            }catch(e){console.log("QA_FAIL_NIRI_IPC",stage,e.message);Qt.quit()}
        }
    }
}
