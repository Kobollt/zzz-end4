import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import Qt.labs.synchronizer
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: overviewScope
    property bool dontAutoCancelSearch: false
    // Standalone search is a transient view. Do not bind a new global shortcut
    // or change the user's configured overview style/settings.
    property bool spotlightMode: false
    property real spotlightX: -1
    property real spotlightY: -1
    readonly property Item spotlightSearch: searchWidget
    function toggleSpotlight() {
        if (GlobalStates.screenLocked) return
        if (!GlobalStates.overviewOpen) {
            spotlightMode = true
            GlobalStates.overviewOpen = true
        } else {
            spotlightMode = !spotlightMode
            Qt.callLater(() => searchWidget.focusSearchInput())
        }
    }
    function moveSpotlight(dx, dy) {
        if (!spotlightMode || !Number.isFinite(dx) || !Number.isFinite(dy)) return
        spotlightX = Math.max(12, Math.min(Math.max(12, panelWindow.layoutWidth - columnLayout.width - 12), columnLayout.x + dx))
        spotlightY = Math.max(12, Math.min(Math.max(12, panelWindow.height - 155), columnLayout.y + dy))
    }
    readonly property int resultCount: searchWidget.resultCount
    readonly property bool favoritesLoaded: favoritesPanel.status === Loader.Ready
    readonly property bool hasClipboardFavorites: favoritesPanel.item?.hasFavorites ?? false
    readonly property bool workspacePreviewLoaded: overviewLoader.status === Loader.Ready
    readonly property var workspacePreview: overviewLoader.item
    readonly property var warmSurface: panelWindow
    readonly property bool clipboardMotionRequested: GlobalStates.overviewOpen && panelWindow.isClipboardMode && !GlobalStates.screenLocked
    readonly property bool clipboardReady: searchWidget.resultsPrepared && favoritesPanel.status === Loader.Ready
    readonly property bool reducedMotion: Quickshell.env("ZZZ_REDUCE_MOTION") === "1"
        || (WM.compositor === "niri" ? NiriConfig.options.animations?.enable === false : Config.options.hyprland.animations.enable === false)
    property bool clipboardPresented: false
    property bool clipboardWaitingFrame: false
    property real clipboardProgress: 1
    readonly property bool clipboardOpening: clipboardMotionRequested && clipboardProgress < 0.999

    function updateClipboardPresentation() {
        if (!clipboardMotionRequested) {
            clipboardWaitingFrame = false
            clipboardFallback.stop()
            clipboardEntrance.stop()
            clipboardPresented = false
            clipboardProgress = 1
            return
        }
        if (clipboardPresented) return
        clipboardProgress = reducedMotion ? 1 : 0
        if (!clipboardReady) return
        clipboardPresented = true
        if (!reducedMotion) {
            clipboardWaitingFrame = true
            clipboardFallback.restart()
        }
    }
    function beginClipboardMotion() {
        if (!clipboardWaitingFrame) return
        clipboardWaitingFrame = false
        clipboardFallback.stop()
        if (!clipboardMotionRequested) return
        clipboardEntrance.start()
    }
    onClipboardMotionRequestedChanged: updateClipboardPresentation()
    onClipboardReadyChanged: updateClipboardPresentation()
    onReducedMotionChanged: if (clipboardMotionRequested && reducedMotion) {
        clipboardWaitingFrame = false
        clipboardFallback.stop()
        clipboardEntrance.stop()
        clipboardProgress = 1
        updateClipboardPresentation()
    }
    NumberAnimation {
        id: clipboardEntrance
        target: overviewScope; property: "clipboardProgress"
        from: 0; to: 1; duration: 205
        easing.type: Easing.OutCubic
    }
    Timer {
        id: clipboardFallback
        interval: 100; repeat: false
        onTriggered: overviewScope.beginClipboardMotion()
    }

    PanelWindow {
        id: panelWindow
        property string searchingText: ""
        readonly property bool isClipboardMode: searchingText.startsWith(Config.options.search.prefix.clipboard)
        onIsClipboardModeChanged: if (isClipboardMode) overviewScope.spotlightMode = false
        Binding {
            target: panelWindow
            property: "screen"
            when: WM.compositor === "niri" || panelWindow.missionControl || overviewScope.spotlightMode
            value: Quickshell.screens.find(s => s.name === (WM.compositor === "niri" ? WM.activeWorkspace?.output : WM.focusedMonitor?.name)) ?? Quickshell.screens[0]
            restoreMode: Binding.RestoreBindingOrValue
        }
        readonly property bool requested: GlobalStates.overviewOpen && !GlobalStates.screenLocked
        readonly property bool presentationOpen: requested && (!isClipboardMode || overviewScope.clipboardPresented)
        readonly property bool inputAllowed: presentationOpen && (!isClipboardMode || overviewScope.clipboardProgress > 0.001)
        readonly property bool warmRenderer: WM.compositor === "niri" && Config.ready
        readonly property real layoutWidth: screen?.width ?? Math.max(1, width)
        // Keep only a tiny transparent, non-input Niri surface when closed.
        // Reopening then reuses the actual QRhi rather than rebuilding it.
        visible: !GlobalStates.screenLocked && (presentationOpen || warmRenderer)
        exclusiveZone: 0

        WlrLayershell.namespace: "quickshell:overview"
        WlrLayershell.layer: WlrLayer.Overlay
        // An already mapped warm OnDemand surface never acquires the
        // Niri keyboard merely by calling forceActiveFocus on a Qt item.
        // This is a keyboard-driven modal search, so claim the seat only
        // during its interactive interval; the 1px idle surface stays inert.
        WlrLayershell.keyboardFocus: inputAllowed
            ? (WM.compositor === "niri" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)
            : WlrKeyboardFocus.None
        color: "transparent"

        mask: Region {
            item: panelWindow.inputAllowed ? columnLayout : null
            Region {
                item: (panelWindow.inputAllowed && favoritesPanel.visible) ? favoritesPanel : null
            }
        }

        anchors {
            top: true
            bottom: panelWindow.requested
            left: true
            right: panelWindow.requested
        }

        Connections {
            target: GlobalStates
            function onOverviewOpenChanged() {
                if (!GlobalStates.overviewOpen) {
                    searchWidget.disableExpandAnimation();
                    overviewScope.dontAutoCancelSearch = false;
                    overviewScope.spotlightMode = false;
                    GlobalFocusGrab.dismiss();
                } else {
                    if (!overviewScope.dontAutoCancelSearch) {
                        searchWidget.cancelSearch();
                    }
                    if (panelWindow.inputAllowed) searchWidget.focusSearchInput();
                }
            }
            function onScreenLockedChanged() {
                if (GlobalStates.screenLocked) GlobalStates.overviewOpen = false
            }
        }
        // A newly mapped Hyprland surface must exist before registering its
        // focus grab. Activating the grab while the panel is still unmapped
        // can clear the grab immediately and close the overview on launch.
        property bool grabAttached: false
        function attachGrab() {
            if (!inputAllowed || grabAttached) return
            searchWidget.focusSearchInput()
            grabAttached = true
            GlobalFocusGrab.addDismissable(panelWindow)
        }
        onInputAllowedChanged: {
            if (inputAllowed) {
                if (WM.compositor !== "hyprland") {
                    grabAttached = true
                    GlobalFocusGrab.addDismissable(panelWindow)
                }
                Qt.callLater(() => { if (panelWindow.inputAllowed) searchWidget.focusSearchInput() })
            } else {
                grabAttached = false
                GlobalFocusGrab.removeDismissable(panelWindow)
            }
        }
        FrameAnimation {
            running: WM.compositor === "hyprland" && panelWindow.inputAllowed && !panelWindow.grabAttached
            property int readyFrames: 0
            onRunningChanged: if (running) readyFrames = 0
            onTriggered: if (++readyFrames >= 2) panelWindow.attachGrab()
        }
        Component.onDestruction: GlobalFocusGrab.removeDismissable(panelWindow)
        FrameAnimation {
            running: overviewScope.clipboardWaitingFrame && panelWindow.presentationOpen
            property int readyFrames: 0
            onRunningChanged: if (running) readyFrames = 0
            onTriggered: if (++readyFrames >= 2) overviewScope.beginClipboardMotion()
        }

        Connections {
            target: GlobalFocusGrab
            function onDismissed() {
                GlobalStates.overviewOpen = false;
            }
        }
        implicitWidth: requested ? (screen?.width ?? 1) : 1
        implicitHeight: requested ? (screen?.height ?? 1) : 1

        function setSearchingText(text) {
            searchWidget.setSearchingText(text);
            searchWidget.focusFirstItem();
        }

        readonly property bool missionControl: Config.options.overview.style === "mission-control"
        Column {
            id: columnLayout
            visible: panelWindow.presentationOpen
            enabled: panelWindow.inputAllowed
            opacity: panelWindow.isClipboardMode ? Math.max(0.02, Math.min(1, overviewScope.clipboardProgress * 3)) : 1
            transform: Translate { y: panelWindow.isClipboardMode ? -12 * (1 - overviewScope.clipboardProgress) : 0 }
            // Explicit geometry avoids QML anchors overwriting x/y when switching modes.
            x: overviewScope.spotlightMode ? Math.max(12, Math.min(Math.max(12, panelWindow.layoutWidth - width - 12), overviewScope.spotlightX >= 0 ? overviewScope.spotlightX : (panelWindow.layoutWidth - width) / 2)) : (panelWindow.width - width) / 2
            y: overviewScope.spotlightMode ? Math.max(12, Math.min(Math.max(12, panelWindow.height - 155), overviewScope.spotlightY >= 0 ? overviewScope.spotlightY : panelWindow.height * 0.18)) : 0
            spacing: -8

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    if (overviewLoader.item?.dragging) { overviewLoader.item.cancelDrag(); event.accepted = true; return }
                    GlobalStates.overviewOpen = false;
                } else if (!panelWindow.searchingText && !overviewScope.spotlightMode && panelWindow.missionControl && [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(event.key)) {
                    overviewLoader.item?.step(event.key === Qt.Key_Left || event.key === Qt.Key_Up ? -1 : 1); event.accepted = true;
                } else if (event.key === Qt.Key_Left) {
                    if (!panelWindow.searchingText && !overviewScope.spotlightMode)
                        WM.switchWorkspaceRelative("prev");
                } else if (event.key === Qt.Key_Right) {
                    if (!panelWindow.searchingText && !overviewScope.spotlightMode)
                        WM.switchWorkspaceRelative("next");
                }
            }

            SearchWidget {
                id: searchWidget
                objectName: "overview-search-widget"
                spotlightMode: overviewScope.spotlightMode
                spotlightPanelWidth: Math.max(180, Math.min(668, panelWindow.layoutWidth - 52))
                spotlightResultsMaxHeight: Math.max(52, Math.min(600, panelWindow.height - columnLayout.y - 135))
                onSpotlightToggleRequested: overviewScope.toggleSpotlight()
                onSpotlightDragRequested: (dx, dy) => overviewScope.moveSpotlight(dx, dy)
                missionControlNavigation: !overviewScope.spotlightMode && panelWindow.missionControl && overviewLoader.status === Loader.Ready
                onWorkspaceNavigationRequested: direction => overviewLoader.item?.step(direction)
                anchors.horizontalCenter: parent.horizontalCenter
                hasFavorites: favoritesPanel.item?.hasFavorites ?? false
                openingPresentation: overviewScope.clipboardOpening
                decorationsReady: !overviewScope.clipboardOpening
                favoritesFocused: favoritesPanel.item?.activeFocus ?? false
                onFocusFavoritesRequested: favoritesPanel.item?.focusFirstItem()
                onActivateEmptyRequested: if (panelWindow.missionControl) overviewLoader.item?.confirmSelection()
                Synchronizer on searchingText {
                    property alias source: panelWindow.searchingText
                }
            }

            Loader {
                id: overviewLoader
                active: GlobalStates.overviewOpen && !overviewScope.spotlightMode && (Config?.options.overview.enable ?? true)
                    && ((WM.compositor !== "niri" && !panelWindow.missionControl) || panelWindow.searchingText === "")
                sourceComponent: panelWindow.missionControl ? missionComponent : WM.compositor === "niri" ? actualNiriComponent
                    : (Config?.options.overview.style ?? "default") === "niri" ? niriComponent : defaultComponent

                Component { id: missionComponent; MissionControl { screen: panelWindow.screen } }

                Component {
                    id: actualNiriComponent
                    NiriWorkspacePreview {
                        screen: panelWindow.screen
                    }
                }

                Component {
                    id: defaultComponent
                    OverviewWidget {
                        screen: panelWindow.screen
                        visible: (panelWindow.searchingText == "")
                    }
                }

                Component {
                    id: niriComponent
                    NiriOverview {
                        screen: panelWindow.screen
                        panelWindow: panelWindow
                        visible: (panelWindow.searchingText == "")
                    }
                }
            }
        }

        Loader {
            id: favoritesPanel
            active: GlobalStates.overviewOpen && panelWindow.isClipboardMode && !GlobalStates.screenLocked
            asynchronous: true
            visible: active && panelWindow.presentationOpen
            enabled: panelWindow.inputAllowed
            opacity: Math.max(0.02, Math.min(1, overviewScope.clipboardProgress * 3))
            transform: Translate { y: -12 * (1 - overviewScope.clipboardProgress) }
            readonly property real searchRightVisualX: (panelWindow.layoutWidth + searchWidget.width) / 2 - Appearance.sizes.elevationMargin
            readonly property real availableRightSpace: panelWindow.layoutWidth - searchRightVisualX - 12 - Appearance.sizes.elevationMargin * 2
            sourceComponent: ClipboardFavoritesPanel {
                searchQuery: StringUtils.cleanPrefix(panelWindow.searchingText, Config.options.search.prefix.clipboard)
                openingPresentation: overviewScope.clipboardOpening
                decorationsReady: !overviewScope.clipboardOpening
                onReturnFocusRequested: searchWidget.focusResults()
                panelWidth: Math.max(240, Math.min(360, favoritesPanel.availableRightSpace))
            }
            x: Math.max(0, Math.min(panelWindow.layoutWidth - width, searchRightVisualX + 12 - Appearance.sizes.elevationMargin))
            y: columnLayout.y
        }
    }

    function toggleClipboard() {
        if (GlobalStates.screenLocked) return
        overviewScope.spotlightMode = false
        if (GlobalStates.overviewOpen && overviewScope.dontAutoCancelSearch) {
            GlobalStates.overviewOpen = false;
            return;
        }
        overviewScope.dontAutoCancelSearch = true;
        panelWindow.setSearchingText(Config.options.search.prefix.clipboard);
        GlobalStates.overviewOpen = true;
    }

    function toggleEmojis() {
        overviewScope.spotlightMode = false
        if (GlobalStates.overviewOpen && overviewScope.dontAutoCancelSearch) {
            GlobalStates.overviewOpen = false;
            return;
        }
        overviewScope.dontAutoCancelSearch = true;
        panelWindow.setSearchingText(Config.options.search.prefix.emojis);
        GlobalStates.overviewOpen = true;
    }

    function toggleSymbols() {
        overviewScope.spotlightMode = false
        if (GlobalStates.overviewOpen && overviewScope.dontAutoCancelSearch) {
            GlobalStates.overviewOpen = false;
            return;
        }
        overviewScope.dontAutoCancelSearch = true;
        panelWindow.setSearchingText(Config.options.search.prefix.symbols);
        GlobalStates.overviewOpen = true;
    }

    IpcHandler {
        target: "search"

        function toggle() {
            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
        }
        function workspacesToggle() {
            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
        }
        function close() {
            GlobalStates.overviewOpen = false;
        }
        function open() {
            GlobalStates.overviewOpen = true;
        }
        function toggleReleaseInterrupt() {
            GlobalStates.superReleaseMightTrigger = false;
        }
        function clipboardToggle() {
            overviewScope.toggleClipboard();
        }
        function spotlightToggle() {
            overviewScope.toggleSpotlight();
        }
    }

    CompositorGlobalShortcut {
        name: "searchToggle"
        description: "Toggles search on press"

        onPressed: {
            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
        }
    }
    CompositorGlobalShortcut {
        name: "overviewWorkspacesClose"
        description: "Closes overview on press"

        onPressed: {
            GlobalStates.overviewOpen = false;
        }
    }
    CompositorGlobalShortcut {
        name: "overviewWorkspacesToggle"
        description: "Toggles overview on press"

        onPressed: {
            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
        }
    }
    CompositorGlobalShortcut {
        name: "searchToggleRelease"
        description: "Toggles search on release"

        onPressed: {
            GlobalStates.superReleaseMightTrigger = true;
        }

        onReleased: {
            if (!GlobalStates.superReleaseMightTrigger) {
                GlobalStates.superReleaseMightTrigger = true;
                return;
            }
            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
        }
    }
    CompositorGlobalShortcut {
        name: "searchToggleReleaseInterrupt"
        description: "Interrupts possibility of search being toggled on release. " + "This is necessary because GlobalShortcut.onReleased in quickshell triggers whether or not you press something else while holding the key. " + "To make sure this works consistently, use binditn = MODKEYS, catchall in an automatically triggered submap that includes everything."

        onPressed: {
            GlobalStates.superReleaseMightTrigger = false;
        }
    }
    CompositorGlobalShortcut {
        name: "overviewClipboardToggle"
        description: "Toggle clipboard query on overview widget"

        onPressed: {
            overviewScope.toggleClipboard();
        }
    }

    CompositorGlobalShortcut {
        name: "overviewEmojiToggle"
        description: "Toggle emoji query on overview widget"

        onPressed: {
            overviewScope.toggleEmojis();
        }
    }

    CompositorGlobalShortcut {
        name: "overviewSymbolsToggle"
        description: "Toggle material symbols search on overview widget"

        onPressed: {
            overviewScope.toggleSymbols();
        }
    }
}