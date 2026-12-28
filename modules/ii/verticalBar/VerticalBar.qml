import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.UPower
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.bar

Scope {
    id: bar
    property bool showBarBackground: Config.options.bar.showBackground

    Variants {
        model: {
            const screens = Quickshell.screens;
            const list = Config.options.bar.screenList;
            if (!list || list.length === 0)
                return screens;
            return screens.filter(screen => list.includes(screen.name));
        }
        LazyLoader {
            id: barLoader
            active: GlobalStates.barOpen
            required property ShellScreen modelData
            component: PanelWindow {
                id: barRoot
                screen: barLoader.modelData
                visible: GlobalStates.effectiveBarOpen

                LazyLoader {
                    active: Config.options.bar.cornerStyle === 4 && GlobalStates.effectiveBarOpen
                    component: BarFrame {
                        monitor: barLoader.modelData
                        covered: barRoot.overlayCovered
                        panelSpan: barRoot.height
                        panelLayer: barRoot.WlrLayershell.layer
                        extent: Config.options.bar.bottom
                            ? barRoot.width - barContent.x
                            : barContent.x + barContent.width
                    }
                }

                property var brightnessMonitor: Brightness.getMonitorForScreen(barLoader.modelData)
                
                Timer {
                    id: showBarTimer
                    interval: (Config?.options.bar.autoHide.showWhenPressingSuper.delay ?? 100)
                    repeat: false
                    onTriggered: { barRoot.superShow = true }
                }
                Connections {
                    target: GlobalStates
                    function onSuperDownChanged() {
                        if (!Config?.options.bar.autoHide.showWhenPressingSuper.enable) return;
                        if (GlobalStates.superDown) showBarTimer.restart();
                        else { showBarTimer.stop(); barRoot.superShow = false; }
                    }
                }
                property bool superShow: false
                readonly property bool overlayMounted: GlobalStates.barOverlayMounted(barLoader.modelData)
                readonly property bool overlayCovered: GlobalStates.barOverlayCovered(barLoader.modelData)
                readonly property bool rawMustShow: hoverRegion.containsMouse || superShow
                // Mouse leave caused by an overlay input mask must not change
                // auto-hide geometry or its exclusive zone during the wipe.
                property bool mustShow: false
                function syncMustShow() {
                    if (!overlayMounted && !GlobalStates.screenLocked) mustShow = rawMustShow
                }
                onRawMustShowChanged: syncMustShow()
                onOverlayMountedChanged: syncMustShow()
                exclusionMode: ExclusionMode.Ignore
                exclusiveZone: (Config?.options.bar.autoHide.enable && (!mustShow || !Config?.options.bar.autoHide.pushWindows))
                    ? (Config.options.bar.cornerStyle === 4 ? Math.max(1, Math.min(32, Config.options.bar.frameThickness)) : 0)
                    :
                    Appearance.sizes.baseVerticalBarWidth + (Config.options.bar.cornerStyle === 1 ? Appearance.sizes.hyprlandGapsOut : 0)
                    + (Config.options.bar.cornerStyle === 3 ? (Config.options.hyprland.general.gapsOut || 5) : 0)
                WlrLayershell.namespace: "quickshell:verticalBar"
                implicitWidth: Appearance.sizes.verticalBarWidth + Appearance.rounding.screenRounding
                    + (Config.options.bar.cornerStyle === 3 ? (Config.options.hyprland.general.gapsOut || 5) : 0)
                mask: Region { item: barRoot.overlayMounted || GlobalStates.screenLocked ? null : hoverMaskRegion }
                color: "transparent"

                anchors {
                    left: !Config.options.bar.bottom
                    right: Config.options.bar.bottom
                    top: true
                    bottom: true
                }

                FrameBarInsets {
                    id: frameInsets
                    framed: Config.options.bar.cornerStyle === 4
                    thickness: Config.options.bar.frameThickness
                    panelSpan: barRoot.height
                    screenSpan: barRoot.screen?.height ?? 0
                }

                margins {
                    top: -frameInsets.expansion
                    bottom: -frameInsets.expansion
                }

                function syncPersistentFocus() {
                    if (visible && !GlobalStates.screenLocked) GlobalFocusGrab.addPersistent(barRoot)
                    else GlobalFocusGrab.removePersistent(barRoot)
                }
                Component.onCompleted: { syncMustShow(); syncPersistentFocus() }
                onVisibleChanged: { syncMustShow(); syncPersistentFocus() }
                Component.onDestruction: GlobalFocusGrab.removePersistent(barRoot)

                MouseArea {
                    id: hoverRegion
                    opacity: barRoot.overlayCovered ? 0 : 1
                    enabled: !barRoot.overlayMounted && !GlobalStates.screenLocked
                    hoverEnabled: true
                    anchors.fill: parent

                    Item {
                        id: hoverMaskRegion
                        anchors {
                            fill: barContent
                            // Reclaimed ends are backdrop only, not bar hitboxes.
                            topMargin: frameInsets.contentEndInset
                            bottomMargin: frameInsets.contentEndInset
                            leftMargin: -Config.options.bar.autoHide.hoverRegionWidth
                            rightMargin: -Config.options.bar.autoHide.hoverRegionWidth
                        }
                    }

                    RoundCorner {
                        id: topPillCorner
                        visible: barContent.centerOnly && showBarBackground && Config.options.bar.cornerStyle === 0
                        y: barContent.centerPillY - implicitSize
                        implicitSize: Appearance.rounding.screenRounding
                        color: Appearance.colors.colLayer0
                        corner: RoundCorner.CornerEnum.BottomLeft

                        states: State {
                            name: "right"
                            when: Config.options.bar.bottom
                            AnchorChanges {
                                target: topPillCorner
                                anchors.left: undefined
                                anchors.right: barContent.right
                            }
                            PropertyChanges {
                                target: topPillCorner
                                corner: RoundCorner.CornerEnum.BottomRight
                            }
                        }
                        AnchorChanges {
                            target: topPillCorner
                            anchors.left: barContent.right
                            anchors.right: undefined
                        }
                    }

                    RoundCorner {
                        id: bottomPillCorner
                        visible: barContent.centerOnly && showBarBackground && Config.options.bar.cornerStyle === 0
                        y: barContent.centerPillY + barContent.centerPillHeight
                        implicitSize: Appearance.rounding.screenRounding
                        color: Appearance.colors.colLayer0
                        corner: RoundCorner.CornerEnum.TopLeft

                        states: State {
                            name: "right"
                            when: Config.options.bar.bottom
                            AnchorChanges {
                                target: bottomPillCorner
                                anchors.left: undefined
                                anchors.right: barContent.right
                            }
                            PropertyChanges {
                                target: bottomPillCorner
                                corner: RoundCorner.CornerEnum.TopRight
                            }
                        }
                        AnchorChanges {
                            target: bottomPillCorner
                            anchors.left: barContent.right
                            anchors.right: undefined
                        }
                    }

                    VerticalBarContent {
                        id: barContent
                        frameEndInset: frameInsets.contentEndInset
                        Component.onCompleted: GlobalStates.registerBar(barContent, barLoader.modelData, true)
                        Component.onDestruction: GlobalStates.unregisterBar(barContent)
                        
                        implicitWidth: Appearance.sizes.verticalBarWidth
                        anchors {
                            top: parent.top
                            bottom: parent.bottom
                            left: parent.left
                            right: undefined
                            leftMargin: (Config?.options.bar.autoHide.enable && !mustShow) 
                                ? -Appearance.sizes.verticalBarWidth 
                                : (Config.options.bar.cornerStyle === 3 ? (Config.options.hyprland.general.gapsOut || 5) : 0)
                        }
                        Behavior on anchors.leftMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        Behavior on anchors.rightMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }

                        states: State {
                            name: "right"
                            when: Config.options.bar.bottom
                            AnchorChanges {
                                target: barContent
                                anchors {
                                    top: parent.top
                                    bottom: parent.bottom
                                    left: undefined
                                    right: parent.right
                                }
                            }
                            PropertyChanges {
                                target: barContent
                                anchors.topMargin: 0
                                anchors.rightMargin: (Config?.options.bar.autoHide.enable && !mustShow) ? -Appearance.sizes.verticalBarWidth : 0
                            }
                        }
                    }

                    // Round decorators
                    Loader {
                        id: roundDecorators
                        anchors {
                            top: parent.top
                            bottom: parent.bottom
                            left: barContent.right
                            right: undefined
                        }
                        width: Appearance.rounding.screenRounding
                        active: showBarBackground && Config.options.bar.cornerStyle === 0 && !barContent.centerOnly

                        states: State {
                            name: "right"
                            when: Config.options.bar.bottom
                            AnchorChanges {
                                target: roundDecorators
                                anchors {
                                    top: parent.top
                                    bottom: parent.bottom
                                    left: undefined
                                    right: barContent.left
                                }
                            }
                        }

                        sourceComponent: Item {
                            implicitHeight: Appearance.rounding.screenRounding
                            RoundCorner {
                                id: topCorner
                                anchors { left: parent.left; right: parent.right; top: parent.top }
                                implicitSize: Appearance.rounding.screenRounding
                                color: showBarBackground ? Appearance.colors.colLayer0 : "transparent"
                                corner: RoundCorner.CornerEnum.TopLeft
                                states: State {
                                    name: "bottom"
                                    when: Config.options.bar.bottom
                                    PropertyChanges { topCorner.corner: RoundCorner.CornerEnum.TopRight }
                                }
                            }
                            RoundCorner {
                                id: bottomCorner
                                anchors {
                                    bottom: parent.bottom
                                    left: !Config.options.bar.bottom ? parent.left : undefined
                                    right: Config.options.bar.bottom ? parent.right : undefined
                                }
                                implicitSize: Appearance.rounding.screenRounding
                                color: showBarBackground ? Appearance.colors.colLayer0 : "transparent"
                                corner: RoundCorner.CornerEnum.BottomLeft
                                states: State {
                                    name: "bottom"
                                    when: Config.options.bar.bottom
                                    PropertyChanges { bottomCorner.corner: RoundCorner.CornerEnum.BottomRight }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "bar"
        function toggle(): void { GlobalStates.barOpen = !GlobalStates.barOpen }
        function close(): void { GlobalStates.barOpen = false }
        function open(): void { GlobalStates.barOpen = true }
    }

    CompositorGlobalShortcut {
        name: "barToggle"
        description: "Toggles bar on press"
        onPressed: { GlobalStates.barOpen = !GlobalStates.barOpen; }
    }
    CompositorGlobalShortcut {
        name: "barOpen"
        description: "Opens bar on press"
        onPressed: { GlobalStates.barOpen = true; }
    }
    CompositorGlobalShortcut {
        name: "barClose"
        description: "Closes bar on press"
        onPressed: { GlobalStates.barOpen = false; }
    }
}
