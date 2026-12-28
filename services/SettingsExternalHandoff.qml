pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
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
    property string avatarError: ""
    function pickAvatar(directory) {
        if (avatarPicker.running) return
        avatarError = ""
        enqueue("avatar", directory)
    }
    Process {
        id: avatarPicker
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim()
                if (!path.startsWith("/") || GlobalStates.screenLocked) return
                Config.options.profile.avatarPath = path.slice(0, path.lastIndexOf("/")) || "/"
                Config.options.profile.avatarPicture = path
            }
        }
        onExited: code => {
            if (code === 127) root.avatarError = Translation.tr("Install kdialog or zenity to choose an image.")
            else if (code > 1) root.avatarError = Translation.tr("Could not open image picker")
            if (!GlobalStates.screenLocked) GlobalStates.settingsOpen = true
        }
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
            if (job.kind === "avatar")
                avatarPicker.exec(["bash", Quickshell.shellPath("scripts/pick-image.sh"), "avatar", job.value])
            else if (job.kind === "process") Quickshell.execDetached(job.value)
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
