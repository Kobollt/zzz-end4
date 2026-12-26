import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

Scope {
    id: root
    property var player: null
    property bool requested: true
    property string helper: Quickshell.shellPath("scripts/lyrics/lyrics.py")
    readonly property string title: player?.trackTitle?.trim() ?? ""
    readonly property string artist: player?.trackArtist?.trim() ?? ""
    readonly property int duration: Math.round(player?.length || 0)
    readonly property string key: JSON.stringify([title, artist, duration])
    property string status: "no_info"
    property string source: ""
    property string plainText: ""
    property var lines: []
    property var slots: []
    property int index: -2
    property int generation: 0
    property bool ready: false

    function sync() {
        const pos = player?.position || 0
        let lo=0, hi=lines.length
        while (lo<hi) {
            const mid=(lo+hi)>>1
            if (lines[mid].time <= pos) lo=mid+1
            else hi=mid
        }
        if (index === lo-1) return
        index = lo-1
        const window = []
        for (let i=index-3;i<=index+3;++i)
            window.push(lines[i] ? lines[i].text || "♪" : "")
        slots = window
    }
    function restart() {
        if (!ready) return
        generation++
        debounce.stop()
        deadline.stop()
        if (worker.running) worker.running=false
        lines=[]; slots=[]; plainText=""; source=""; index=-2
        status = requested && title && artist ? "loading" : "no_info"
        if (status==="loading") debounce.restart()
    }
    onKeyChanged: restart()
    onPlayerChanged: restart()
    onRequestedChanged: if (requested && !["ok","plain","loading"].includes(status)) restart()
    Component.onCompleted: { ready=true; restart() }

    Timer {
        id: debounce
        interval: 180
        onTriggered: {
            if (worker.running) { restart(); return }
            worker.token=root.generation
            worker.command=["python3",root.helper,root.title,root.artist,String(root.duration)]
            worker.running=true
            deadline.restart()
        }
    }
    Timer {
        id: deadline
        interval: 12500
        onTriggered: {
            root.generation++
            worker.running=false
            root.status="error"
        }
    }
    Process {
        id: worker
        property int token: -1
        stdout: StdioCollector {
            onStreamFinished: {
                if (worker.token !== root.generation) return
                deadline.stop()
                try {
                    const data=JSON.parse(text)
                    root.source=data.source || ""
                    root.plainText=data.plain || ""
                    root.lines=data.lines || []
                    if (data.status==="ok") root.sync()
                    root.status=data.status || "error"
                } catch (_) { root.status="error" }
            }
        }
    }
    Timer {
        interval: 120
        repeat: true
        running: root.requested && root.status==="ok"
        onTriggered: root.sync()
    }
}
