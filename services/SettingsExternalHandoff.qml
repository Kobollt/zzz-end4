pragma Singleton
import QtQuick
import Quickshell
import qs

// External managers/pickers opened from Options must not inherit its transient
// visual lifetime or focus grab. Snapshot only the already chosen command/URL,
// wait for its exit animation, then open it independently.
Singleton {
    id: root
    property var pending: null
    property int generation: 0

    function enqueue(kind, value) {
        if (GlobalStates.screenLocked || pending !== null) return false
        pending = {kind:kind,value:value}
        ++generation
        GlobalStates.settingsOpen = false
        launchWhenClear()
        return true
    }
    function detached(argv) {
        return enqueue("process", Array.from(argv))
    }
    function openUrl(url) {
        return enqueue("url", String(url))
    }
    function cancel() {
        pending = null
        ++generation
    }
    function launchWhenClear() {
        if (pending === null || GlobalStates.settingsOverlayPresented
                || GlobalStates.settingsOpen || GlobalStates.screenLocked) return
        const ticket = generation
        Qt.callLater(() => {
            if (ticket !== generation || pending === null || GlobalStates.settingsOverlayPresented
                    || GlobalStates.settingsOpen || GlobalStates.screenLocked) return
            const job = pending
            pending = null
            if (job.kind === "process") Quickshell.execDetached(job.value)
            else if (job.kind === "url") Qt.openUrlExternally(job.value)
        })
    }
    Connections {
        target: GlobalStates
        function onSettingsOverlayPresentedChanged() { root.launchWhenClear() }
        function onSettingsOpenChanged() { if (GlobalStates.settingsOpen) root.cancel() }
        function onScreenLockedChanged() { if (GlobalStates.screenLocked) root.cancel() }
    }
}
