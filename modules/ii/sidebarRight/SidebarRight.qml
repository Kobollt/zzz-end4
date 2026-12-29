import qs
import qs.services
import qs.modules.common
import QtQuick
import Quickshell.Io
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root
    readonly property bool presented: panelWindow.reallyVisible && panelWindow.visible
    readonly property bool transitionMounted: panelWindow.reallyVisible
    readonly property bool contentReady: sidebarContentLoader.status === Loader.Ready
    readonly property Item entranceItem: entranceWrapper
    readonly property bool animatedEntrance: panelWindow.animatedEntrance
    property int sidebarWidth: Appearance.sizes.sidebarWidth
    readonly property bool centerOnly: Config.options.bar.layouts.leftLayout.length === 0 && Config.options.bar.layouts.rightLayout.length === 0 && !Config.options.bar.vertical

    PanelWindow {
        id: panelWindow

        readonly property bool animatedEntrance: WM.compositor !== "hyprland"
        property bool reallyVisible: false
        property bool entranceReady: false
        readonly property bool warmRenderer: WM.compositor === "niri" && Config.ready
        readonly property bool inputAllowed: visible && reallyVisible && GlobalStates.sidebarRightOpen && !GlobalStates.screenLocked
        visible: !GlobalStates.screenLocked && (warmRenderer || (reallyVisible && (animatedEntrance || sidebarContentLoader.status === Loader.Ready)))

        onReallyVisibleChanged: if (!reallyVisible) entranceReady = false

        Component.onCompleted: reallyVisible = GlobalStates.sidebarRightOpen

        Connections {
            target: GlobalStates
            function onScreenLockedChanged() {
                if (GlobalStates.screenLocked) {
                    GlobalStates.sidebarRightOpen = false
                    panelWindow.reallyVisible = false
                }
            }
            function onSidebarRightOpenChanged() {
                if (GlobalStates.sidebarRightOpen) {
                    if (GlobalStates.screenLocked) {
                        GlobalStates.sidebarRightOpen = false
                        return
                    }
                    panelWindow.reallyVisible = true;
                } else {
                    Qt.callLater(panelWindow.finishClose)
                }
            }
        }

        function finishClose() {
            if (!GlobalStates.sidebarRightOpen
                    && (!animatedEntrance || entranceWrapper.entranceProgress <= 0.0001))
                reallyVisible = false
        }

        function hide() {
            GlobalStates.sidebarRightOpen = false;
        }

        Component.onDestruction: GlobalFocusGrab.removeDismissable(panelWindow)
        onInputAllowedChanged: {
            if (inputAllowed) {
                GlobalFocusGrab.addDismissable(panelWindow);
            } else {
                GlobalFocusGrab.removeDismissable(panelWindow);
            }
        }

        Connections {
            target: GlobalFocusGrab
            function onDismissed() {
                panelWindow.hide();
            }
        }

        exclusiveZone: 0
        implicitWidth: reallyVisible || !warmRenderer ? sidebarWidth : 1
        implicitHeight: reallyVisible || !warmRenderer ? 0 : 1
        WlrLayershell.namespace: "quickshell:sidebarRight"
        WlrLayershell.keyboardFocus: inputAllowed
            ? (WM.compositor === "niri" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)
            : WlrKeyboardFocus.None
        color: "transparent"

        anchors {
            top: true
            right: true
            bottom: reallyVisible || !warmRenderer
            left: animatedEntrance && (reallyVisible || !warmRenderer)
        }

        margins {
            top: {
                if (!centerOnly) return 0;
                switch (Config.options.bar.cornerStyle) {
                case 0: return -Appearance.sizes.barHeight;
                case 1: return -Appearance.sizes.barHeight + Appearance.sizes.hyprlandGapsOut;
                case 2: return -Appearance.sizes.barHeight + Appearance.sizes.hyprlandGapsOut;
                case 3: return -Appearance.sizes.barHeight - Appearance.sizes.hyprlandGapsOut;
                default: return 0;
                }
            }
        }

        mask: Region { item: panelWindow.inputAllowed ? hitRegion : null }

        Item {
            id: hitRegion
            anchors.fill: parent

            // Wait for the real compositor configure and one buffered frame.
            // A warm one-pixel surface and a new surface both have provisional
            // geometry: neither must advance the slide before it is on screen.
            FrameAnimation {
                running: panelWindow.animatedEntrance && panelWindow.inputAllowed && !panelWindow.entranceReady
                    && hitRegion.width > 1 && hitRegion.height > 1 && sidebarContentLoader.status === Loader.Ready
                property int readyFrames: 0
                onRunningChanged: if (running) readyFrames = 0
                onTriggered: if (++readyFrames >= 2) panelWindow.entranceReady = true
            }

            MouseArea {
                id: outsideClickArea
                anchors.fill: parent
                enabled: panelWindow.animatedEntrance && panelWindow.inputAllowed
                visible: panelWindow.animatedEntrance && panelWindow.reallyVisible
                onClicked: panelWindow.hide()
            }

            Item {
                id: entranceWrapper
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: sidebarWidth
                clip: true

                visible: panelWindow.reallyVisible
                readonly property bool open: panelWindow.inputAllowed && panelWindow.entranceReady
                // Anchor to the actual right edge; animate only local travel.
                // Absolute x would animate from the 0/1px startup configure.
                x: parent.width - width * entranceProgress
                property real entranceProgress: !panelWindow.animatedEntrance || open ? 1 : 0
                onEntranceProgressChanged: if (entranceProgress <= 0.0001) panelWindow.finishClose()

                Behavior on entranceProgress {
                    id: slideBehavior
                    enabled: panelWindow.animatedEntrance && !GlobalStates.screenLocked
                    NumberAnimation {
                        duration: slideBehavior.targetValue > 0.5
                            ? Appearance.animation.sidebarSlideEnter.duration
                            : Appearance.animation.sidebarSlideExit.duration
                        // Cubic motion travels smoothly from the edge rather
                        // than crossing a third of the sidebar width in one frame.
                        easing.type: slideBehavior.targetValue > 0.5 ? Easing.OutCubic : Easing.InCubic
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: (mouse) => { mouse.accepted = true }
                    z: -1
                }

                Loader {
                    id: sidebarContentLoader
                    active: panelWindow.reallyVisible || Config?.options.sidebar.keepRightSidebarLoaded
                    asynchronous: true
                    anchors {
                        fill: parent
                        margins: Appearance.sizes.hyprlandGapsOut
                        leftMargin: Appearance.sizes.elevationMargin
                    }
                    width: sidebarWidth - Appearance.sizes.hyprlandGapsOut - Appearance.sizes.elevationMargin
                    height: parent.height - Appearance.sizes.hyprlandGapsOut * 2

                    focus: GlobalStates.sidebarRightOpen
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) {
                            panelWindow.hide();
                            event.accepted = true
                        }
                    }

                    sourceComponent: SidebarRightContent { presentationActive: panelWindow.reallyVisible }
                }
            }
        }

        IpcHandler {
            target: "sidebarRight"

            function toggle(): void {
                GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
            }

            function close(): void {
                GlobalStates.sidebarRightOpen = false;
            }

            function open(): void {
                GlobalStates.sidebarRightOpen = true;
            }
        }

        CompositorGlobalShortcut {
            name: "sidebarRightToggle"
            description: "Toggles right sidebar on press"

            onPressed: {
                GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
            }
        }
        CompositorGlobalShortcut {
            name: "sidebarRightOpen"
            description: "Opens right sidebar on press"

            onPressed: {
                GlobalStates.sidebarRightOpen = true;
            }
        }
        CompositorGlobalShortcut {
            name: "sidebarRightClose"
            description: "Closes right sidebar on press"

            onPressed: {
                GlobalStates.sidebarRightOpen = false;
            }
        }
    }
}