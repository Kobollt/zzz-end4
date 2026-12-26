import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.dock
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    readonly property bool storage: GlobalStates.launchpadStorage
    property bool open: GlobalStates.launchpadOpen

    property string clockText: {
        const d = new Date()
        const h = d.getHours().toString().padStart(2, "0")
        const m = d.getMinutes().toString().padStart(2, "0")
        return h + ":" + m
    }

    // ============================================================
    // CLOCK
    // ============================================================
    Timer {
        id: clockTimer
        interval: 15000
        running: root.open
        repeat: true
        onTriggered: {
            const d = new Date()
            const h = d.getHours().toString().padStart(2, "0")
            const m = d.getMinutes().toString().padStart(2, "0")
            root.clockText = h + ":" + m
        }
        Component.onCompleted: triggered()
    }

    // ============================================================
    // CLOSE
    // ============================================================
    function close() {
        GlobalStates.launchpadOpen = false
        GlobalStates.launchpadScreen = null
    }

    // ============================================================
    // LAUNCHPAD
    // ============================================================
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: launchpadWindow

            required property var modelData
            screen: modelData

            visible: overlayMotion.mounted && !GlobalStates.screenLocked
            readonly property bool requested: root.open && isLaunchpadScreen
            // Own the window/focus from the actual open request, even while
            // its async art is incubating. Suspension alone removes input.
            readonly property bool inputAllowed: requested && !GlobalStates.screenLocked
            property bool displayedStorage: root.storage
            // Capture the active mode on open, not from the soon-to-be-cleared
            // launchpadScreen during exit. Keep content alive until motion ends.
            onRequestedChanged: {
                if (requested) displayedStorage = root.storage
                syncFocus()
            }
            DockOverlayMotion {
                id: overlayMotion
                variant: launchpadWindow.displayedStorage ? "storage" : "more"
                requested: launchpadWindow.requested
                suspended: GlobalStates.screenLocked
                ready: launchpadLoader.status === Loader.Ready && launchpadLoader.item?.motionReady === true
                reducedMotion: Quickshell.env("ZZZ_REDUCE_MOTION") === "1"
                    || (WM.compositor === "hyprland" && Config.options.hyprland?.animations?.enable === false)
                    || (WM.compositor === "niri" && NiriConfig.options.animations?.enable === false)
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            // The desktop bar retains its reserved area. This overlay must cover
            // the entire physical output, including that reserved strip.
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            WlrLayershell.namespace: "quickshell:launchpad"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: inputAllowed ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            mask: Region { item: inputAllowed ? hitRegion : null }
            Item { id: hitRegion; anchors.fill: parent }

            readonly property bool isLaunchpadScreen:
                GlobalStates.launchpadScreen !== null
                && modelData.name === GlobalStates.launchpadScreen.name

            // ====================================================
            // FOCUS GRAB
            // ====================================================
            function syncFocus() {
                if (!inputAllowed || !visible) {
                    GlobalFocusGrab.removeDismissable(launchpadWindow)
                    return
                }
                GlobalFocusGrab.addDismissable(launchpadWindow)
                Qt.callLater(() => {
                    if (inputAllowed && visible && launchpadLoader.item) launchpadLoader.item.prepareFocus()
                })
            }
            Component.onCompleted: {
                GlobalStates.registerLaunchpadOverlay(modelData, overlayMotion)
                syncFocus()
            }
            Component.onDestruction: {
                GlobalStates.unregisterLaunchpadOverlay(overlayMotion)
                GlobalFocusGrab.removeDismissable(launchpadWindow)
            }
            Connections {
                target: GlobalFocusGrab
                function onDismissed() { if (launchpadWindow.inputAllowed && launchpadWindow.visible) root.close() }
            }
            Connections {
                target: root
                function onStorageChanged() {
                    if (launchpadWindow.requested) {
                        launchpadWindow.displayedStorage = root.storage
                        launchpadWindow.syncFocus()
                    }
                }
            }

            // ====================================================
            // LAUNCHPAD CONTENT
            // ====================================================
            Loader {
                id: launchpadLoader
                anchors.fill: parent
                active: overlayMotion.mounted
                asynchronous: true
                sourceComponent: launchpadContentComponent

                onLoaded: { if (launchpadWindow.requested) launchpadWindow.syncFocus() }
            }

            // One fullscreen shutter for both More and Storage. It sits above
            // the loader and covers the midpoint composition swap.
            DockOverlayAccent { anchors.fill: parent; z: 200; motion: overlayMotion; accent: ZzzStyle.accent }

            // ====================================================
            // LAUNCHPAD COMPONENT
            // ====================================================
            Component {
                id: launchpadContentComponent

                Item {
                    id: keyRoot
                    anchors.fill: parent
                    enabled: launchpadWindow.inputAllowed

                    readonly property bool motionReady: launchpadWindow.displayedStorage
                        ? storageLoader.status === Loader.Ready && storageLoader.item?.artReady === true
                        : fullBackdrop.artReady && morePanelPrint.artReady
                    property alias searchField: searchField
                    property bool focusPrepared: false
                    Connections {
                        target: launchpadWindow
                        function onRequestedChanged() { if (!launchpadWindow.requested) keyRoot.focusPrepared = false }
                        function onDisplayedStorageChanged() { keyRoot.focusPrepared = false }
                    }

                    function prepareFocus() {
                        if (launchpadWindow.displayedStorage) {
                            if (storageLoader.item) storageLoader.item.prepareFocus()
                            return
                        }
                        if (focusPrepared) {
                            // Lock/unlock is not a new opening: preserve the
                            // current search, selected tile and scroll offset.
                            if (searchField.focus) searchField.forceActiveFocus()
                            else if (apps?.appGrid?.focus) apps.appGrid.forceActiveFocus()
                            else if (backBtn.focus) backBtn.forceActiveFocus()
                            else keyRoot.forceActiveFocus()
                            return
                        }
                        focusPrepared = true
                        searchField.text = ""
                        searchField.focus = false
                        backBtn.focus = false
                        if (!focusAppsGrid()) keyRoot.forceActiveFocus()
                        Qt.callLater(function () {
                            // If the app model arrived after focus preparation,
                            // choose its first tile. Never steal an explicit tap
                            // or a character the person already started typing.
                            if (launchpadWindow.inputAllowed && !launchpadWindow.displayedStorage
                                    && keyRoot.activeFocus && !searchField.activeFocus)
                                focusAppsGrid()
                        })
                    }

                    function focusAppsGrid() {
                        if (!apps || !apps.appGrid || !apps.filteredApps || apps.filteredApps.length === 0)
                            return false

                        apps.appGrid.forceActiveFocus()
                        // Жестко ставим фокус на 1-е приложение
                        apps.appGrid.currentIndex = 0
                        apps.appGrid.positionViewAtIndex(0, GridView.Contain)
                        return true
                    }

                    function launchCurrentApp() {
                        if (!apps || !apps.filteredApps || apps.filteredApps.length === 0)
                            return false

                        let idx = 0
                        if (apps.appGrid && apps.appGrid.currentIndex >= 0)
                            idx = apps.appGrid.currentIndex

                        const app = apps.filteredApps[idx]
                        if (app) {
                            // Проверяем оба варианта вызова: launch (стандарт Quickshell) и execute
                            if (typeof app.launch === "function") {
                                app.launch()
                                root.close()
                                return true
                            } else if (typeof app.execute === "function") {
                                app.execute()
                                root.close()
                                return true
                            }
                        }
                        return false
                    }

                    focus: true

                    // =================================================
                    // BACK BUTTON 
                    // =================================================
                    Item {
                        id: backBtn
                        x: 32
                        y: 28
                        z: 100
                        width: 80
                        height: 44
                        opacity: overlayMotion.surfaceOpacity
                        transform: Translate { x: -18 * (1 - overlayMotion.settle) }

                        focus: false

                        property bool hovered: backMouseArea.containsMouse
                        property bool focused: activeFocus

                        property real hoverProgress: hovered ? 1 : 0

                        Behavior on hoverProgress {
                            NumberAnimation {
                                duration: 120
                                easing.type: Easing.OutCubic
                            }
                        }

                        Canvas {
                            id: backButtonShape
                            anchors.fill: parent
                            antialiasing: true

                            onPaint: {
                                const ctx = getContext("2d")
                                const w = width
                                const h = height
                                const top = 1
                                const bottom = h - 1
                                const leftBottom = 18
                                const oval = h / 2

                                ctx.clearRect(0, 0, w, h)

                                ctx.beginPath()
                                ctx.moveTo(0, top)
                                ctx.lineTo(w - oval, top)
                                ctx.bezierCurveTo(w + 2, top, w + 2, bottom, w - oval, bottom)
                                ctx.lineTo(leftBottom, bottom)
                                ctx.lineTo(0, top)
                                ctx.closePath()

                                const fillAlpha = 0.35 + 0.15 * backBtn.hoverProgress
                                ctx.fillStyle = "rgba(0, 0, 0, " + fillAlpha + ")"
                                ctx.fill()

                                ctx.strokeStyle = backBtn.focused ? "#ff3b22" : "#ba2b18"
                                ctx.lineWidth = backBtn.focused ? 4 : (2 + backBtn.hoverProgress)
                                ctx.lineJoin = "round"
                                ctx.lineCap = "round"
                                ctx.stroke()
                            }

                            Component.onCompleted: requestPaint()
                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()
                        }

                        Connections {
                            target: backBtn
                            function onHoverProgressChanged() { backButtonShape.requestPaint() }
                            function onActiveFocusChanged() { backButtonShape.requestPaint() }
                        }

                        Image {
                            id: backIcon
                            anchors.centerIn: parent
                            source: Qt.resolvedUrl("../../../assets/icons/back-button.svg")
                            width: 32
                            height: 32
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            layer.enabled: true
                            layer.effect: ColorOverlay {
                                color: backBtn.focused
                                       ? "#ff3b22"
                                       : (backBtn.hoverProgress > 0 ? "#e9341e" : "#ba2b18")
                            }
                        }

                        MouseArea {
                            id: backMouseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: backButtonShape.requestPaint()
                            onExited: backButtonShape.requestPaint()
                            onClicked: {
                                backBtn.forceActiveFocus()
                                root.close()
                            }
                        }
                    }

                    // =================================================
                    // KEYBOARD HANDLER (ЦЕНТРАЛИЗОВАННЫЙ)
                    // =================================================
                    Keys.priority: Keys.BeforeItem
                    Keys.onPressed: event => {
                        if (!launchpadWindow.inputAllowed)
                            return

                        // Esc
                        if (event.key === Qt.Key_Escape) {
                            if (searchField.activeFocus && searchField.text.length > 0) {
                                searchField.text = ""
                                searchField.focus = false
                                if (!focusAppsGrid()) keyRoot.forceActiveFocus()
                            } else {
                                root.close()
                            }
                            event.accepted = true
                            return
                        }

                        if (launchpadWindow.displayedStorage) return

                        // Enter
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (launchCurrentApp()) {
                                event.accepted = true
                            }
                            return
                        }

                        // Tab - строго по цепочке: Back -> Search -> App 1 -> ... -> App N -> Back
                        if (event.key === Qt.Key_Tab) {
                            if (backBtn.activeFocus) {
                                searchField.forceActiveFocus()
                            } else if (searchField.activeFocus || keyRoot.activeFocus) {
                                focusAppsGrid()
                            } else if (apps.appGrid && apps.appGrid.activeFocus) {
                                if (apps.appGrid.currentIndex < apps.filteredApps.length - 1) {
                                    apps.appGrid.currentIndex++
                                    apps.appGrid.positionViewAtIndex(apps.appGrid.currentIndex, GridView.Contain)
                                } else {
                                    backBtn.forceActiveFocus()
                                }
                            } else {
                                backBtn.forceActiveFocus()
                            }
                            event.accepted = true
                            return
                        }

                        // Shift+Tab - обратный порядок: App N -> ... -> App 1 -> Search -> Back
                        if (event.key === Qt.Key_Backtab) {
                            if (searchField.activeFocus) {
                                backBtn.forceActiveFocus()
                            } else if (backBtn.activeFocus) {
                                // переход на последнее приложение
                                if (apps && apps.appGrid && apps.filteredApps && apps.filteredApps.length > 0) {
                                    apps.appGrid.forceActiveFocus()
                                    apps.appGrid.currentIndex = apps.filteredApps.length - 1
                                    apps.appGrid.positionViewAtIndex(apps.appGrid.currentIndex, GridView.Contain)
                                } else {
                                    keyRoot.forceActiveFocus()
                                }
                            } else if (apps.appGrid && apps.appGrid.activeFocus) {
                                if (apps.appGrid.currentIndex > 0) {
                                    apps.appGrid.currentIndex--
                                    apps.appGrid.positionViewAtIndex(apps.appGrid.currentIndex, GridView.Contain)
                                } else {
                                    searchField.forceActiveFocus()
                                }
                            } else {
                                searchField.forceActiveFocus()
                            }
                            event.accepted = true
                            return
                        }

                        // Стрелки - отдаем на откуп GridView
                        if (event.key === Qt.Key_Left || event.key === Qt.Key_Right ||
                            event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                            
                            // Если фокуса нет на сетке, принудительно переводим его туда
                            if (apps.appGrid && !apps.appGrid.activeFocus && !searchField.activeFocus) {
                                focusAppsGrid()
                                event.accepted = true
                            }
                            // Если фокус уже на сетке, return пропускает событие вниз, и сетка сама двигает курсор
                            return
                        }

                        // Печать → автоматический переход в поиск
                        if (!searchField.activeFocus
                            && event.text
                            && event.text.length > 0
                            && event.text.charCodeAt(0) >= 32
                            && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
                        {
                            searchField.forceActiveFocus()
                            searchField.insert(searchField.cursorPosition, event.text)
                            event.accepted = true
                        }
                    }

                    // =================================================
                    // OUTSIDE CLICK
                    // =================================================
                    MouseArea {
                        anchors.fill: parent
                        z: 0
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: root.close()
                    }

                    // =================================================
                    // Fullscreen backdrop repeats More's own panel print. Storage
                    // keeps its previous artwork and tint.
                    DockOverlayBackdrop {
                        id: fullBackdrop
                        anchors.fill: parent
                        z: 1
                        motion: overlayMotion
                        active: !launchpadWindow.displayedStorage
                        artworkSource: Qt.resolvedUrl("../../../assets/images/more-menu-print.svg")
                        darken: "#45080a0c"
                    }
                    Rectangle {
                        anchors.fill: parent
                        z: 2
                        visible: launchpadWindow.displayedStorage
                        color: "#a6000000"
                        opacity: overlayMotion.backdropOpacity
                    }

                    // =================================================
                    Loader {
                        id: storageLoader
                        anchors.fill: parent
                        active: launchpadWindow.displayedStorage
                        z: 5
                        sourceComponent: Storage { dockMotion: overlayMotion; onDismissed: root.close() }
                        onLoaded: { if (launchpadWindow.inputAllowed) item.prepareFocus() }
                    }

                    // MAIN LAUNCHPAD
                    // =================================================
                    Item {
                        id: launchpad
                        visible: !launchpadWindow.displayedStorage
                        scale: overlayMotion.surfaceScale
                        opacity: overlayMotion.surfaceOpacity
                        transform: Translate { x: overlayMotion.offsetX; y: overlayMotion.offsetY }
                        z: 10
                        width: Math.min(960, parent.width - 64)
                        height: Math.min(620, parent.height - 96)
                        anchors.centerIn: parent

                        // MAIN PANEL
                        Rectangle {
                            id: panelBackground
                            anchors.fill: parent
                            radius: 24
                            gradient: Gradient {
                                GradientStop { position: 0; color: "#35363c" }
                                GradientStop { position: 0.60; color: "#292a30" }
                                GradientStop { position: 1; color: "#202126" }
                            }
                            border.width: 1
                            border.color: ZzzStyle.line
                            clip: true
                            z: 0
                        }

                        // A distinct, quiet screen-print insert: original
                        // halftone/register markings behind the opaque app tiles.
                        // The fullscreen artwork stays separate.
                        RoundedMenuPrint {
                            id: morePanelPrint
                            anchors.fill: panelBackground
                            artworkSource: launchpadWindow.displayedStorage ? "" : Qt.resolvedUrl("../../../assets/images/more-panel-motif.svg")
                            artworkAspect: 960 / 620
                            rasterWidth: 960
                            cornerRadius: panelBackground.radius
                            borderInset: panelBackground.border.width
                            z: 1
                        }

                        // PANEL MOUSE BLOCKER
                        MouseArea {
                            anchors.fill: parent
                            z: 0
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: {}
                        }

                        Row {
                            id: switchTitle
                            x: 30; y: 20
                            height: 44
                            spacing: 10
                            z: 5
                            Text {
                                text: "MORE"
                                color: ZzzStyle.paper
                                font { family: ZzzStyle.display; pixelSize: 38; weight: Font.Black; italic: true }
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 102; height: 32; radius: 16
                                color: ZzzStyle.accent
                                Text {
                                    anchors.centerIn: parent
                                    text: "APPS"
                                    color: ZzzStyle.ink
                                    font { family: ZzzStyle.display; pixelSize: 18; italic: true; weight: Font.Black }
                                }
                            }
                        }
                        Rectangle {
                            anchors.right: parent.right
                            anchors.rightMargin: 30
                            anchors.verticalCenter: switchTitle.verticalCenter
                            width: 112; height: 34; radius: 17
                            color: ZzzStyle.ink
                            border.color: ZzzStyle.line
                            z: 5
                            Text {
                                anchors.centerIn: parent
                                text: root.clockText
                                color: ZzzStyle.paper
                                font { family: ZzzStyle.body; pixelSize: 20; weight: Font.Black; italic: true }
                            }
                        }

                        // SEARCH CAPSULE
                        Rectangle {
                            id: searchCapsule
                            anchors {
                                top: switchTitle.bottom
                                topMargin: 18
                                left: parent.left
                                right: parent.right
                                leftMargin: 30
                                rightMargin: 30
                            }
                            height: 42
                            radius: height / 2
                            color: ZzzStyle.ink
                            border.width: 1
                            border.color: searchField.activeFocus ? ZzzStyle.accent : ZzzStyle.line
                            z: 5

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 1
                                radius: height / 2
                                color: "transparent"
                                border.width: 1
                                border.color: "#18000000"
                            }

                            // One hint in all focus states. The editable field
                            // and its centered caret paint above this hint.
                            Text {
                                id: searchHint
                                anchors.fill: searchField
                                text: "Search apps…"
                                visible: !searchField.text && !searchField.preeditText
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                font: searchField.font
                                color: ZzzStyle.muted
                            }
                            TextField {
                                id: searchField
                                anchors.fill: parent
                                anchors.leftMargin: 20
                                anchors.rightMargin: 20
                                background: Item {}
                                color: "#E8EAED"
                                placeholderText: ""
                                Accessible.name: searchHint.text
                                font {
                                    family: ZzzStyle.body
                                    weight: Font.Bold
                                    pixelSize: 17
                                    italic: true
                                }
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                selectByMouse: true
                                focus: false

                                onTextChanged: {
                                    apps.searchQuery = text
                                }

                                Keys.onPressed: event => {
                                    if (event.key === Qt.Key_Tab) {
                                        if (apps && apps.appGrid && apps.filteredApps && apps.filteredApps.length > 0) {
                                            apps.appGrid.forceActiveFocus()
                                            apps.appGrid.currentIndex = 0
                                            apps.appGrid.positionViewAtIndex(0, GridView.Contain)
                                        } else {
                                            backBtn.forceActiveFocus()
                                        }
                                        event.accepted = true
                                    } else if (event.key === Qt.Key_Backtab) {
                                        backBtn.forceActiveFocus()
                                        event.accepted = true
                                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                        if (keyRoot.launchCurrentApp())
                                            event.accepted = true
                                    }
                                }
                            }
                        }

                        // APPS
                        LaunchpadApps {
                            id: apps
                            storageMode: launchpadWindow.displayedStorage
                            anchors {
                                top: searchCapsule.bottom
                                topMargin: 18
                                left: parent.left
                                right: parent.right
                                bottom: chooseCapsule.top
                                leftMargin: 28
                                rightMargin: 28
                                bottomMargin: 12
                            }
                            z: 10
                        }

                        // BOTTOM CAPSULE 
                        Rectangle {
                            id: chooseCapsule
                            anchors {
                                bottom: parent.bottom
                                bottomMargin: 22
                                horizontalCenter: parent.horizontalCenter
                            }
                            width: 220
                            height: 36
                            radius: height / 2
                            color: "#FF0A0B0E"
                            border.width: 1
                            border.color: "#2AFFFFFF"
                            z: 5

                            Text {
                                anchors.centerIn: parent
                                text: apps.appCount + (apps.appCount === 1 ? " APP" : " APPS")
                                color: ZzzStyle.paper
                                font {
                                    family: ZzzStyle.body
                                    pixelSize: 13
                                    bold: true
                                    italic: true
                                }
                            }
                        }
                    }
                }
            }

            // ====================================================
            // WINDOW VISIBILITY
            // ====================================================
            onVisibleChanged: syncFocus()
            onInputAllowedChanged: syncFocus()
            Connections {
                target: overlayMotion
                function onReadyChanged() { if (overlayMotion.ready && launchpadWindow.inputAllowed) launchpadWindow.syncFocus() }
            }
        }
    }
}