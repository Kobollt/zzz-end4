import QtQuick

// Presentation lifecycle only. Never assign backend.locked or invoke unlock.
// The existing WlSessionLock binding and PAM-authorized release remain the
// authoritative lock/unlock path.
QtObject {
    id: root
    required property var backend
    required property var ui
    required property var shell

    property bool awaitingAcquire: false
    property bool secureConfirmed: false
    property bool watcherHeld: false
    property bool previousWatchFiles: true

    function holdWatcher() {
        if (watcherHeld) return
        previousWatchFiles = shell.watchFiles
        watcherHeld = true
        shell.watchFiles = false
    }

    // Called before the normal IPC/global-shortcut request changes the UI flag.
    // Other existing UI entry points are also covered by uiConnection.
    function prepareRequest() {
        holdWatcher()
        if (!ui.screenLocked && !backend.locked && !backend.secure) {
            awaitingAcquire = true
            secureConfirmed = false
        }
    }

    function handleUiChange() {
        if (ui.screenLocked) {
            holdWatcher()
            if (!secureConfirmed) awaitingAcquire = true
        }
        observeBackend()
    }

    function observeBackend() {
        if (backend.locked || backend.secure) holdWatcher()
        if (ui.screenLocked && backend.locked && backend.secure) {
            secureConfirmed = true
            awaitingAcquire = false
        }
        // v0.3.2 can reject acquisition synchronously without emitting
        // lockStateChanged. Re-read the actual getters after the QML binding
        // has settled; never interpret only !secure as failure.
        settle.restart()
    }

    function reconcile() {
        if (ui.screenLocked && backend.locked && backend.secure) {
            secureConfirmed = true
            awaitingAcquire = false
        }
        if (ui.screenLocked && awaitingAcquire && !secureConfirmed
                && !backend.locked && !backend.secure) {
            awaitingAcquire = false
            // No local lock was acquired and the backend is already inactive.
            // Reset the application's visual flag only; never release an
            // owned/pending or compositor-confirmed secure lock.
            console.warn("Lock request not acquired; restoring unlocked UI state.")
            ui.screenLocked = false
        }
        if (!ui.screenLocked && !backend.locked && !backend.secure) {
            awaitingAcquire = false
            secureConfirmed = false
            if (watcherHeld) {
                watcherHeld = false
                shell.watchFiles = previousWatchFiles
            }
        }
        // If a confirmed lock disappears unexpectedly, do not try to unlock,
        // re-arm, or reset the UI. Retain the conservative failure state.
    }

    property Timer settle: Timer {
        interval: 100
        repeat: false
        onTriggered: root.reconcile()
    }
    property Connections uiConnection: Connections {
        target: root.ui
        function onScreenLockedChanged() { root.handleUiChange() }
    }
    property Connections backendConnection: Connections {
        target: root.backend
        function onLockStateChanged() { root.observeBackend() }
        function onSecureStateChanged() { root.observeBackend() }
    }

    Component.onCompleted: {
        if (ui.screenLocked || backend.locked || backend.secure)
            handleUiChange()
    }
}
