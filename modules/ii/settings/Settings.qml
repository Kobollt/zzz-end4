//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions as CF
import qs.modules.ii.dock

Scope {
    id: root

    Component.onCompleted: {
        GlobalStates.settingsOpen = false;
    }

    DockOverlayMotion {
        id: overlayMotion
        variant: "options"
        requested: GlobalStates.settingsOpen
        suspended: GlobalStates.screenLocked
        ready: settingsContent.entryReady && optionsBackdrop.artReady // wait for first page, then animate once
        reducedMotion: Quickshell.env("ZZZ_REDUCE_MOTION") === "1"
            || (WM.compositor === "hyprland" && Config.options.hyprland?.animations?.enable === false)
            || (WM.compositor === "niri" && NiriConfig.options.animations?.enable === false)
    }

    Binding {
        target: GlobalStates
        property: "settingsOverlayPresented"
        value: overlayMotion.mounted
        restoreMode: Binding.RestoreValue
    }

    Binding {
        target: GlobalStates
        property: "settingsOverlayMotion"
        value: overlayMotion
        restoreMode: Binding.RestoreValue
    }
    Binding {
        target: GlobalStates
        property: "settingsOverlayScreen"
        value: panelWindow.screen
        restoreMode: Binding.RestoreValue
    }

    // Keep the backing-window request latched through exit. Starting a timer
    // only after mounted=false can briefly unmap the window before the timer
    // binds, precisely the RHI recreation race we want to avoid.
    property bool windowHold: false
    Timer {
        id: hideGrace
        interval: 450; repeat: false
        onTriggered: {
            if (!overlayMotion.requested && !overlayMotion.mounted) root.windowHold = false
            else if (!overlayMotion.requested) restart()
        }
    }
    Connections {
        target: overlayMotion
        function onRequestedChanged() {
            if (overlayMotion.requested) {
                root.windowHold = true
                settingsWindow.userMoved = false
                hideGrace.stop()
            } else if (root.windowHold && !GlobalStates.screenLocked) {
                hideGrace.restart()
            }
        }
        function onMountedChanged() {
            if (!overlayMotion.mounted && root.windowHold && !GlobalStates.screenLocked)
                hideGrace.restart()
        }
    }
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked) {
                hideGrace.stop()
                root.windowHold = false
            } else if (overlayMotion.requested) {
                root.windowHold = true
            }
        }
    }

    PanelWindow {
        id: panelWindow
        visible: (overlayMotion.mounted || root.windowHold) && !GlobalStates.screenLocked

        function hide() { GlobalStates.settingsOpen = false }
        function syncFocus() {
            if (overlayMotion.interactive && visible && !GlobalStates.screenLocked) {
                GlobalFocusGrab.addDismissable(panelWindow)
                Qt.callLater(() => { if (overlayMotion.interactive && visible && !GlobalStates.screenLocked && !GlobalFocusGrab.hasActive(settingsWindow)) settingsWindow.forceActiveFocus() })
            } else GlobalFocusGrab.removeDismissable(panelWindow)
        }

        // The desktop bar retains its reserved area. This overlay must cover
        // the entire physical output, including that reserved strip.
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell:settings"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: overlayMotion.interactive && !GlobalStates.screenLocked
            ? (WM.compositor === "niri" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)
            : WlrKeyboardFocus.None
        color: "transparent"
        // Keep the visual exit alive, but don't leave a full-screen invisible
        // input blocker or a grab after the user closes Options.
        mask: Region { item: overlayMotion.interactive && !GlobalStates.screenLocked ? hitRegion : null }

        anchors { top: true; bottom: true; left: true; right: true }
        onVisibleChanged: syncFocus()
        Component.onDestruction: GlobalFocusGrab.removeDismissable(panelWindow)
        Connections { target: overlayMotion; function onRequestedChanged() { panelWindow.syncFocus() }
            function onSuspendedChanged() { panelWindow.syncFocus() }
            function onInteractiveChanged() { panelWindow.syncFocus() } }
        Connections {
            target: GlobalFocusGrab
            function onDismissed() { if (overlayMotion.interactive && panelWindow.visible && !GlobalStates.screenLocked) panelWindow.hide() }
        }
        Item { id: hitRegion; anchors.fill: parent }
        DockOverlayBackdrop {
            id: optionsBackdrop
            anchors.fill: parent
            motion: overlayMotion
            active: !ZzzStyle.liquid
            artworkSource: Qt.resolvedUrl("OptionsBackdrop.svg")
            retainArtwork: true
            decodeWidth: 1920
            // The opaque Options artwork includes the existing scrim, baked
            // into its SVG. Avoid compositing three fullscreen draws each frame.
            precompositedArtwork: true
            darken: "#45080a0c"
        }
        // The compositor may blur real pixels behind this translucent scrim.
        // No captured wallpaper or synthetic blur is substituted.
        Rectangle {
            anchors.fill: parent
            visible: ZzzStyle.liquid && overlayMotion.mounted
            color: "#35080a0c"
            opacity: overlayMotion.backdropOpacity
        }
        MouseArea {
            anchors.fill: parent
            enabled: overlayMotion.interactive && !GlobalStates.screenLocked
            onClicked: mouse => {
                // Empty settings padding is still inside the panel. Mapping
                // the event into the actual moved/scaled surface avoids
                // treating transparent children as the outside scrim.
                const point = mapToItem(settingsWindow, mouse.x, mouse.y)
                if (!settingsWindow.visible || !settingsWindow.contains(point))
                    panelWindow.hide()
            }
        }

        RoundedOptionsSurface {
            id: settingsWindow
            enabled: overlayMotion.interactive
            visible: overlayMotion.mounted
            // The common pages get a little more room on wide displays.
            // Retain the old compact breakpoint/Back space on smaller ones.
            readonly property bool compactStage: parent.width < 1340
            width: Math.max(1, Math.min(parent.width - 48, compactStage ? 1100 : parent.width - 240, 1180))
            height: Math.max(1, Math.min(parent.height - (compactStage ? 112 : 48), 830))
            color: ZzzStyle.options.menuGlass
            border.width: 1
            border.color: ZzzStyle.options.windowEdge
            z: 1
            property bool userMoved: false
            anchors.centerIn: userMoved ? undefined : parent
            anchors.verticalCenterOffset: compactStage ? 32 : 0
            opacity: overlayMotion.surfaceOpacity
            scale: overlayMotion.surfaceScale
            transform: Translate { x: overlayMotion.offsetX; y: overlayMotion.offsetY }

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    panelWindow.hide()
                    event.accepted = true
                }
            }
            Rectangle {
                id: dragHandle
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                height: 13
                color: "transparent"
                z: 2
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.SizeAllCursor
                    drag.target: settingsWindow
                    drag.axis: Drag.XAndYAxis
                    onPressed: settingsWindow.userMoved = true
                    onDoubleClicked: settingsWindow.userMoved = false
                }
            }
            SettingsContent { id: settingsContent; anchors.fill: parent; surfaceRadius: settingsWindow.radius; surfaceBorder: settingsWindow.border.width; presented: overlayMotion.mounted }
        }
        DockBackButton {
            x: 32; y: 28
            z: 3
            text: Translation.tr("Back")
            opacity: overlayMotion.surfaceOpacity
            enabled: overlayMotion.interactive
            motionEnabled: !overlayMotion.reducedMotion
            onClicked: panelWindow.hide()
        }
        // SDDM-style stage shutter must be a window sibling, independent
        // of the page's opacity and rounded surface.
        DockOverlayAccent { anchors.fill: parent; z: 4; motion: overlayMotion; accent: ZzzStyle.options.accent }
    }

    IpcHandler {
        target: "settings"
        function toggle(): void { GlobalStates.settingsOpen = !GlobalStates.settingsOpen; }
        function open(): void   { GlobalStates.settingsOpen = true; }
        function close(): void  { GlobalStates.settingsOpen = false; }
    }

    CompositorGlobalShortcut {
        name: "settingsToggle"
        description: "Toggles settings panel"
        onPressed: GlobalStates.settingsOpen = !GlobalStates.settingsOpen;
    }
}