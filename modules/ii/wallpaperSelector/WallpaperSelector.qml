import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.dock

import QtQuick
import QtQuick.Controls

import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland


Scope {
    id: root
    readonly property bool presented: overlayMotion.mounted
    readonly property bool contentReady: overlayMotion.ready
    readonly property real progress: overlayMotion.progress

    DockOverlayMotion {
        id: overlayMotion
        variant: "wallpapers"
        requested: GlobalStates.wallpaperSelectorOpen
        suspended: GlobalStates.screenLocked
        ready: wallpaperSelectorLoader.status === Loader.Ready
        reducedMotion: Quickshell.env("ZZZ_REDUCE_MOTION") === "1"
            || (WM.compositor === "hyprland" && Config.options.hyprland?.animations?.enable === false)
            || (WM.compositor === "niri" && NiriConfig.options.animations?.enable === false)
    }

    Loader {
        id: wallpaperSelectorLoader
        asynchronous: true
        active: overlayMotion.mounted
        sourceComponent: PanelWindow {
            id: panelWindow
            visible: overlayMotion.mounted && !GlobalStates.screenLocked
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:wallpaperSelector"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: overlayMotion.interactive && !GlobalStates.screenLocked
                ? (WM.compositor === "niri" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)
                : WlrKeyboardFocus.None
            mask: Region { item: overlayMotion.interactive && !GlobalStates.screenLocked ? hitRegion : null }

            function syncFocus() {
                if (overlayMotion.interactive && visible && !GlobalStates.screenLocked) {
                    GlobalFocusGrab.addDismissable(panelWindow)
                    Qt.callLater(() => { if (overlayMotion.interactive && visible && !GlobalStates.screenLocked) content.forceActiveFocus() })
                } else GlobalFocusGrab.removeDismissable(panelWindow)
            }
            function registerMotion() {
                GlobalStates.wallpaperOverlayScreen = panelWindow.screen
                GlobalStates.wallpaperOverlayMotion = overlayMotion
            }
            Component.onCompleted: { registerMotion(); syncFocus() }
            onScreenChanged: registerMotion()
            Component.onDestruction: {
                if (GlobalStates.wallpaperOverlayMotion === overlayMotion) {
                    GlobalStates.wallpaperOverlayScreen = null
                    GlobalStates.wallpaperOverlayMotion = null
                }
                GlobalFocusGrab.removeDismissable(panelWindow)
            }
            onVisibleChanged: syncFocus()
            Connections { target: overlayMotion; function onRequestedChanged() { panelWindow.syncFocus() }
                function onSuspendedChanged() { panelWindow.syncFocus() }
                function onReadyChanged() { panelWindow.syncFocus() } }
            Connections {
                target: GlobalFocusGrab
                function onDismissed() { if (overlayMotion.interactive && panelWindow.visible && !GlobalStates.screenLocked) GlobalStates.wallpaperSelectorOpen = false }
            }

            Item { id: hitRegion; anchors.fill: parent }
            Rectangle {
                anchors.fill: parent
                color: Appearance.colors.colLayer0
                opacity: overlayMotion.backdropOpacity
            }
            Rectangle {
                anchors.fill: parent
                color: "#98080a0d"
                opacity: overlayMotion.backdropOpacity
            }
            WallpaperSelectorContent {
                id: content
                anchors.fill: parent
                enabled: overlayMotion.interactive
                opacity: overlayMotion.surfaceOpacity
                scale: overlayMotion.surfaceScale
                transform: Translate { x: overlayMotion.offsetX; y: overlayMotion.offsetY }
            }
            DockOverlayAccent {
                anchors.fill: content
                z: 2
                motion: overlayMotion
                accent: ZzzStyle.accent
            }
        }
    }

    // =========================================================
    // TOGGLE
    // =========================================================

    function toggleWallpaperSelector() {

        if (
            Config.options.wallpaperSelector.useSystemFileDialog
        ) {

            Wallpapers.openFallbackPicker(
                Appearance.m3colors.darkmode
            )

            return
        }

        GlobalStates.wallpaperSelectorOpen =
            !GlobalStates.wallpaperSelectorOpen
    }


    // =========================================================
    // IPC
    // =========================================================

    IpcHandler {

        target: "wallpaperSelector"

        function toggle(): void {

            root.toggleWallpaperSelector()
        }

        function random(): void {

            Wallpapers.randomFromCurrentFolder()
        }
    }


    // =========================================================
    // GLOBAL SHORTCUT
    // =========================================================

    CompositorGlobalShortcut {

        name:
            "wallpaperSelectorToggle"

        description:
            "Toggle wallpaper selector"

        onPressed: {

            root.toggleWallpaperSelector()
        }
    }


    // =========================================================
    // RANDOM WALLPAPER SHORTCUT
    // =========================================================

    CompositorGlobalShortcut {

        name:
            "wallpaperSelectorRandom"

        description:
            "Select random wallpaper in current folder"

        onPressed: {

            Wallpapers.randomFromCurrentFolder()
        }
    }
}