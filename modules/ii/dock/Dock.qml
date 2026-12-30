import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Io
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root
    // The title alone uses original industrial lettering; other fonts unchanged.

    property real iconsHeight: 64
    property real labelsHeight: 30

    property real itemWidth: 80
    property real itemSpacing: 20

    // =========================================================
    // EMBLEM
    // =========================================================

    property real emblemWidth: 190
    property real emblemHeight: iconsHeight + 7

    // Насколько эмблема выступает вверх
    property real emblemOverflow: 12

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: dockWindow

            required property var modelData

            screen: modelData

            readonly property bool framed: Config.options.bar.cornerStyle === 4 && GlobalStates.effectiveBarOpen
                && (!Config.options.bar.screenList.length || Config.options.bar.screenList.includes(screen?.name))
            Component.onCompleted: GlobalStates.registerFrameDock(dockWindow)
            Component.onDestruction: GlobalStates.unregisterFrameDock(dockWindow)
            DockSlide {
                id: slide
                shown: dockVisibility.visible && dockWindow.reveal
                reducedMotion: GlobalStates.screenLocked || Quickshell.env("ZZZ_REDUCE_MOTION") === "1"
                    || (WM.compositor === "hyprland" && !Config.options.hyprland.animations.enable)
                    || (WM.compositor === "niri" && !NiriConfig.options.animations.enable)
            }
            visible: !GlobalStates.screenLocked
                && (dockVisibility.visible || slide.progress > 0)

            anchors {
                bottom: true
                left: true
                right: true
            }

            implicitHeight:
                root.iconsHeight
                + root.labelsHeight
                + root.emblemOverflow

            // Normal layer-shell placement follows all three live frame
            // reservations and the actual bar edge, including auto-hide.
            exclusiveZone: 0

            readonly property bool onNiri: WM.compositor === "niri"
            property var thisMonitorData: onNiri
                ? WM.monitorFor(screen)
                : HyprlandData.monitors.find(m => m.name === screen?.name)

            DockVisibility {
                id: dockVisibility
                monitor: dockWindow.thisMonitorData
                workspaceId: dockWindow.onNiri
                    ? WM.activeWorkspaceForMonitor(dockWindow.screen?.name)?.id
                    : monitor?.activeWorkspace?.id
                workspaceById: dockWindow.onNiri ? WM.workspaceById : HyprlandData.workspaceById
                clients: dockWindow.onNiri ? WM.windowList : HyprlandData.windowList
                snapshotReady: !dockWindow.onNiri || (WM.backend?.windowsReady === true && workspaceId != null)
                compositorFullscreen: dockWindow.onNiri && WM.fullscreenOnMonitor(dockWindow.screen?.name)
                screenLocked: GlobalStates.screenLocked
                dockEnabled: Config.options.dock.enable
                launchpadOpen: GlobalStates.launchpadPresented
                wallpaperSelectorOpen: GlobalStates.wallpaperPresented
            }

            property bool reveal:
                !Config.options.dock.hoverToReveal
                || hoverArea.hovered || hideDelay.running

            WlrLayershell.namespace: "quickshell:dock"

            color: "transparent"

            // =========================================================
            // HOVER
            // =========================================================

            HoverHandler {
                id: hoverArea
                blocking: false
                onHoveredChanged: if (hovered) hideDelay.stop(); else hideDelay.restart()
            }
            Timer {
                id: hideDelay
                interval: 180
            }

            // =========================================================
            // DOCK CONTENT
            // =========================================================

            Item {
                id: dockContent
                enabled: dockVisibility.visible && dockWindow.reveal
                opacity: slide.progress
                transform: Translate { y: (1 - slide.progress) * (dockContent.height + root.emblemOverflow) }

                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }

                height:
                    root.iconsHeight
                    + root.labelsHeight

                Rectangle {
                    id: dockPrint
                    anchors.fill: parent
                    color: "#161618"
                    clip: true
                    readonly property real flank: Math.max(0, (width - iconsRow.width) / 2)
                    readonly property string wall: Config.options.background.wallpaperPath
                    Item {
                        width: dockPrint.flank
                        height: parent.height
                        clip: true
                        Image {
                            id: portrait
                            width: parent.width * 1.36
                            height: width * 9/16
                            x: parent.width * .17
                            y: parent.height * .5 - height * .38
                            source: {
                                const path = /[.](mp4|webm|mov|avi|mkv)$/i.test(dockPrint.wall)
                                    ? Config.options.background.thumbnailPath : dockPrint.wall
                                return path ? Qt.resolvedUrl(path) : ""
                            }
                            asynchronous: true
                            sourceSize.width: 1200
                            fillMode: Image.PreserveAspectCrop
                            opacity: .21
                            layer.enabled: true
                            layer.effect: MultiEffect { saturation: -1 }
                        }
                        Rectangle {
                            anchors.fill: parent
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: "#161618" }
                                GradientStop { position: .2; color: "#151517" }
                                GradientStop { position: .39; color: "#00101012" }
                                GradientStop { position: .59; color: "#00101012" }
                                GradientStop { position: 1; color: "#161618" }
                            }
                        }
                    }
                    Repeater {
                        model: 2
                        Item {
                            required property int index
                            width: 135; height: parent.height
                            x: index ? parent.width-width : 0
                            visible: dockPrint.flank > 520
                            Repeater {
                                model: 3
                                Rectangle {
                                    required property int index
                                    width: 17; height: 150; rotation: 34
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: 27 + index*28
                                    color: "#12ffffff"
                                }
                            }
                        }
                    }
                    Rectangle { width: parent.width; height: 1; color: "#1fffffff"; visible: !dockWindow.framed }
                }

                // =====================================================
                // ICONS
                // =====================================================

                Rectangle {
                    id: iconsBackground

                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                    }

                    height: root.iconsHeight

                    color: "transparent"

                    // =================================================
                    // ICONS — STRICTLY CENTERED
                    // =================================================

                    Row {
                        id: iconsRow

                        anchors.centerIn: parent

                        spacing: root.itemSpacing

                        z: 10

                        Repeater {
                            model: Config.options.dock.customItems

                            delegate: Item {
                                required property var modelData
                                required property int index

                                width: root.itemWidth
                                height: root.iconsHeight

                                z: 10

                                // =============================================
                                // ICON
                                // =============================================

                                Image {
                                    id: dockIcon

                                    anchors.centerIn: parent

                                    width: 38
                                    height: 38

                                    source: Qt.resolvedUrl(
                                        "../../../assets/icons/" + modelData.icon
                                    )

                                    fillMode: Image.PreserveAspectFit

                                    smooth: true
                                    mipmap: true
                                    asynchronous: false

                                    visible: status === Image.Ready

                                    z: 20

                                    opacity: 1.0
                                }

                                // =============================================
                                // CLICK AREA
                                // =============================================

                                MouseArea {
                                    id: clickArea

                                    anchors.fill: parent

                                    hoverEnabled: true

                                    acceptedButtons: Qt.LeftButton

                                    cursorShape: Qt.PointingHandCursor

                                    z: 30

                                    onClicked: {
                                        console.log(
                                            "[Dock] clicked:",
                                            modelData.action
                                        )

                                        switch (modelData.action) {

                                        case "more":
                                            console.log("[Dock] More clicked")

                                            GlobalStates.launchpadStorage = false
                                            GlobalStates.launchpadScreen = dockWindow.screen
                                            GlobalStates.launchpadOpen = true

                                            break
                                        case "settings":
                                            console.log("[Dock] Options clicked")
                                            GlobalStates.settingsOpen =
                                                !GlobalStates.settingsOpen
                                            break

                                        case "storage":
                                            console.log("[Dock] Storage clicked")
                                            GlobalStates.launchpadStorage = true
                                            GlobalStates.launchpadScreen = dockWindow.screen
                                            GlobalStates.launchpadOpen = true
                                            break

                                        case "wallpapers":
                                            console.log("[Dock] Wallpapers clicked")
                                            GlobalStates.wallpaperSelectorOpen = !GlobalStates.wallpaperSelectorOpen
                                            break

                                        case "lock":
                                            console.log("[Dock] Lock clicked")
                                            GlobalStates.screenLocked = true
                                            break

                                        default:
                                            console.warn(
                                                "[Dock] Unknown action:",
                                                modelData.action
                                            )
                                            break
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // =================================================
                    // SHELL / KOBOLLT EMBLEM
                    // =================================================

                    DockEditorialWordmark {
                        id: shellEmblem
                        anchors {
                            right: parent.right
                            rightMargin: 200
                            bottom: parent.bottom
                        }
                        width: root.emblemWidth
                        height: root.emblemHeight
                        accent: ZzzStyle.accent
                        z: 100
                    }

                }

                // =====================================================
                // LABELS
                // =====================================================

                Rectangle {
                    id: labelsBackground

                    anchors {
                        left: parent.left
                        right: parent.right
                        top: iconsBackground.bottom
                    }

                    height: root.labelsHeight

                    color: "transparent"
                    opacity: 0.92

                    // =================================================
                    // LABELS — STRICTLY CENTERED
                    // =================================================

                    Row {
                        id: labelsRow

                        anchors.centerIn: parent

                        spacing: 0

                        Repeater {
                            model:
                                Config.options.dock.customItems

                            delegate: Item {
                                required property var modelData
                                required property int index

                                width:
                                    root.itemWidth
                                    + root.itemSpacing

                                height:
                                    root.labelsHeight

                                // =========================================
                                // LABEL
                                // =========================================

                                Text {
                                    anchors {
                                        left: parent.left
                                        right: separator.left

                                        top: parent.top
                                        bottom: parent.bottom
                                    }

                                    text: modelData.label

                                    color: "#737373"

                                    font.pixelSize: 14
                                    font.bold: true

                                    horizontalAlignment:
                                        Text.AlignHCenter

                                    verticalAlignment:
                                        Text.AlignVCenter
                                }

                                // =========================================
                                // VERTICAL SEPARATOR
                                // =========================================

                                Rectangle {
                                    id: separator

                                    visible:
                                        index <
                                        Config.options.dock.customItems.length - 1

                                    anchors {
                                        right: parent.right

                                        top: parent.top
                                        bottom: parent.bottom
                                    }

                                    width: 1

                                    color: "#262626"
                                }
                            }
                        }
                    }
                }
            }

            // =========================================================
            // HOVER MASK
            // =========================================================

            Item {
                id: hoverMaskRegion

                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }

                height:
                    dockWindow.reveal
                    ? parent.height
                    : Config.options.dock.hoverRegionHeight
            }

            mask: Region {
                item: dockVisibility.visible ? hoverMaskRegion : null
            }
        }
    }
}