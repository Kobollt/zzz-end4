import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell.Io
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Scope { // Scope
    id: root
    property bool detach: false
    property bool pin: false
    property Component contentComponent: SidebarLeftContent {}
    property Item sidebarContent
    readonly property bool centerOnly: Config.options.bar.layouts.leftLayout.length === 0 && Config.options.bar.layouts.rightLayout.length === 0 && !Config.options.bar.vertical

    function toggleDetach() {
        root.detach = !root.detach;
    }

    Process { // Dodge cursor away, pin, move cursor back
        id: pinWithFunnyHyprlandWorkaroundProc
        property var hook: null
        property int cursorX;
        property int cursorY;
        function doIt() {
            command = ["hyprctl", "cursorpos"]
            hook = (output) => {
                cursorX = parseInt(output.split(",")[0]);
                cursorY = parseInt(output.split(",")[1]);
                doIt2();
            }
            running = true;
        }
        function doIt2(output) {
            command = ["bash", "-c", "hyprctl dispatch 'hl.dsp.cursor.move({x=9999,y=9999})'"];
            hook = () => {
                doIt3();
            }
            running = true;
        }
        function doIt3(output) {
            root.pin = !root.pin;
            command = ["bash", "-c", `sleep 0.01; hyprctl dispatch 'hl.dsp.cursor.move({x=${cursorX},y=${cursorY}})'`];
            hook = null
            running = true;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                pinWithFunnyHyprlandWorkaroundProc.hook(text);
            }
        }
    }

    function togglePin() {
        if (!root.pin) pinWithFunnyHyprlandWorkaroundProc.doIt()
        else root.pin = !root.pin;
    }

    Component.onCompleted: {
        root.sidebarContent = contentComponent.createObject(null, {
            "scopeRoot": root,
        });
        sidebarLoader.item.contentParent.children = [root.sidebarContent];
    }

    onDetachChanged: {
        if (root.detach) {
            GlobalFocusGrab.removeDismissable(sidebarLoader.item) // Remove sidebar from the focus grab system
            sidebarContent.parent = null; // Detach content from sidebar
            sidebarLoader.active = false; // Unload sidebar
            detachedSidebarLoader.active = true; // Load detached window
            detachedSidebarLoader.item.contentParent.children = [sidebarContent];
        } else {
            sidebarContent.parent = null; // Detach content from window
            detachedSidebarLoader.active = false; // Unload detached window
            sidebarLoader.active = true; // Load sidebar
            sidebarLoader.item.contentParent.children = [sidebarContent];
        }
    }

    Loader {
        id: sidebarLoader
        active: true
        
        sourceComponent: PanelWindow { // Window
            id: panelWindow

            readonly property bool animatedEntrance: WM.compositor !== "hyprland"

            property bool reallyVisible: false
            property bool entranceReady: false
            readonly property bool warmRenderer: WM.compositor === "niri" && Config.ready
            readonly property bool inputAllowed: visible && reallyVisible && GlobalStates.sidebarLeftOpen && !GlobalStates.screenLocked
            visible: !GlobalStates.screenLocked && (reallyVisible || warmRenderer)

            onReallyVisibleChanged: if (!reallyVisible) entranceReady = false

            Component.onCompleted: reallyVisible = GlobalStates.sidebarLeftOpen

            Connections {
                target: GlobalStates
                function onScreenLockedChanged() {
                    if (GlobalStates.screenLocked && !root.pin) {
                        GlobalStates.sidebarLeftOpen = false
                        panelWindow.reallyVisible = false
                    }
                }
                function onSidebarLeftOpenChanged() {
                    if (GlobalStates.sidebarLeftOpen) {
                        if (GlobalStates.screenLocked) {
                            GlobalStates.sidebarLeftOpen = false
                            return
                        }
                        panelWindow.reallyVisible = true;
                        if (WM.compositor === "niri" && !root.pin)
                            Qt.callLater(() => { if (GlobalStates.sidebarLeftOpen && !GlobalStates.screenLocked) sidebarLeftBackground.forceActiveFocus() })
                    } else {
                        Qt.callLater(panelWindow.finishClose)
                    }
                }
            }

            function finishClose() {
                if (!GlobalStates.sidebarLeftOpen
                        && (!animatedEntrance || sidebarLeftBackground.entranceProgress <= 0.0001))
                    reallyVisible = false
            }

            property bool extend: false
            property real sidebarWidth: panelWindow.extend ? Appearance.sizes.sidebarWidthExtended : Appearance.sizes.sidebarWidth
            property var contentParent: sidebarLeftBackground

            function hide() {
                GlobalStates.sidebarLeftOpen = false
            }

            exclusionMode: ExclusionMode.Normal
            exclusiveZone: root.pin && reallyVisible ? sidebarWidth : 0
            implicitWidth: reallyVisible || !warmRenderer ? Appearance.sizes.sidebarWidthExtended + Appearance.sizes.elevationMargin : 1
            implicitHeight: reallyVisible || !warmRenderer ? 0 : 1
            WlrLayershell.namespace: "quickshell:sidebarLeft"
            // Hyprland 0.49: OnDemand is Exclusive, Exclusive just breaks click-outside-to-close
            WlrLayershell.keyboardFocus: inputAllowed
                ? (WM.compositor === "niri" && !root.pin ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)
                : WlrKeyboardFocus.None
            color: "transparent"

            anchors {
                top: true
                left: true
                bottom: reallyVisible || !warmRenderer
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

            mask: Region {
                item: panelWindow.inputAllowed ? (panelWindow.animatedEntrance ? fullMaskArea : sidebarLeftBackground) : null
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

            // Content
            Item {
                id: fullMaskArea
                anchors.fill: parent
            }

            MouseArea {
                id: outsideClickArea
                anchors.fill: parent
                enabled: panelWindow.animatedEntrance && panelWindow.inputAllowed
                visible: panelWindow.animatedEntrance && panelWindow.reallyVisible
                onClicked: panelWindow.hide()
            }

            // The one-pixel idle surface has no useful sidebar geometry.
            // Start the slide only after the actual configured panel is ready.
            FrameAnimation {
                running: panelWindow.animatedEntrance && panelWindow.inputAllowed && !panelWindow.entranceReady
                    && fullMaskArea.width > 1 && fullMaskArea.height > 1
                property int readyFrames: 0
                onRunningChanged: if (running) readyFrames = 0
                onTriggered: if (++readyFrames >= 2) panelWindow.entranceReady = true
            }

            StyledRectangularShadow {
                target: sidebarLeftBackground
                visible: panelWindow.reallyVisible
                radius: sidebarLeftBackground.radius
            }
            Rectangle {
                id: sidebarLeftBackground
                anchors.top: parent.top
                anchors.topMargin: Appearance.sizes.hyprlandGapsOut
                width: panelWindow.sidebarWidth - Appearance.sizes.hyprlandGapsOut - Appearance.sizes.elevationMargin
                height: parent.height - Appearance.sizes.hyprlandGapsOut * 2
                color: Appearance.colors.colLayer0
                border.width: 1
                border.color: Appearance.colors.colLayer0Border
                radius: Appearance.rounding.screenRounding - Appearance.sizes.hyprlandGapsOut + 1

                readonly property bool animatedEntrance: panelWindow.animatedEntrance
                visible: panelWindow.reallyVisible
                readonly property bool sidebarOpen: panelWindow.inputAllowed && panelWindow.entranceReady
                x: Appearance.sizes.hyprlandGapsOut - (1 - entranceProgress)
                    * (width + Appearance.sizes.hyprlandGapsOut + Appearance.sizes.elevationMargin)
                property real entranceProgress: !animatedEntrance || sidebarOpen ? 1 : 0
                onEntranceProgressChanged: if (entranceProgress <= 0.0001) panelWindow.finishClose()

                Behavior on entranceProgress {
                    id: slideBehavior
                    enabled: sidebarLeftBackground.animatedEntrance && !GlobalStates.screenLocked
                    NumberAnimation {
                        duration: slideBehavior.targetValue > 0.5
                            ? Appearance.animation.elementMoveEnter.duration
                            : Appearance.animation.elementMoveExit.duration
                        easing.type: slideBehavior.targetValue > 0.5 ? Easing.OutCubic : Easing.InCubic
                    }
                }

                Behavior on width {
                    animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: (mouse) => { mouse.accepted = true }
                }

                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Escape) {
                        panelWindow.hide();
                        event.accepted = true
                    }
                    if (event.modifiers === Qt.ControlModifier) {
                        if (event.key === Qt.Key_O) {
                            panelWindow.extend = !panelWindow.extend;
                        } else if (event.key === Qt.Key_D) {
                            root.toggleDetach();
                        } else if (event.key === Qt.Key_P) {
                            root.togglePin();
                        }
                        event.accepted = true;
                    }
                }
            }
        }
    }

    Loader {
        id: detachedSidebarLoader
        active: false

        sourceComponent: FloatingWindow {
            id: detachedSidebarRoot
            property var contentParent: detachedSidebarBackground
            color: "transparent"

            visible: GlobalStates.sidebarLeftOpen
            onVisibleChanged: {
                if (!visible) GlobalStates.sidebarLeftOpen = false;
            }
            
            Rectangle {
                id: detachedSidebarBackground
                anchors.fill: parent
                color: Appearance.colors.colLayer0

                Keys.onPressed: (event) => {
                    if (event.modifiers === Qt.ControlModifier) {
                        if (event.key === Qt.Key_D) {
                            root.toggleDetach();
                        }
                        event.accepted = true;
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "sidebarLeft"

        function toggle(): void {
            GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen
        }

        function close(): void {
            GlobalStates.sidebarLeftOpen = false
        }

        function open(): void {
            GlobalStates.sidebarLeftOpen = true
        }
    }

    CompositorGlobalShortcut {
        name: "sidebarLeftToggle"
        description: "Toggles left sidebar on press"

        onPressed: {
            GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen;
        }
    }

    CompositorGlobalShortcut {
        name: "sidebarLeftOpen"
        description: "Opens left sidebar on press"

        onPressed: {
            GlobalStates.sidebarLeftOpen = true;
        }
    }

    CompositorGlobalShortcut {
        name: "sidebarLeftClose"
        description: "Closes left sidebar on press"

        onPressed: {
            GlobalStates.sidebarLeftOpen = false;
        }
    }

    CompositorGlobalShortcut {
        name: "sidebarLeftToggleDetach"
        description: "Detach left sidebar into a window/Attach it back"

        onPressed: {
            root.detach = !root.detach;
        }
    }

}