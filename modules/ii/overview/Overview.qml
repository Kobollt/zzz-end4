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
        Binding {
            target: panelWindow
            property: "screen"
            when: WM.compositor === "niri"
            value: Quickshell.screens.find(s => s.name === WM.activeWorkspace?.output) ?? Quickshell.screens[0]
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

        Column {
            id: columnLayout
            visible: panelWindow.presentationOpen
            enabled: panelWindow.inputAllowed
            opacity: panelWindow.isClipboardMode ? Math.max(0.02, Math.min(1, overviewScope.clipboardProgress * 3)) : 1
            transform: Translate { y: panelWindow.isClipboardMode ? -12 * (1 - overviewScope.clipboardProgress) : 0 }
            anchors {
                horizontalCenter: parent.horizontalCenter
                top: parent.top
            }
            spacing: -8

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    GlobalStates.overviewOpen = false;
                } else if (event.key === Qt.Key_Left) {
                    if (!panelWindow.searchingText)
                        WM.switchWorkspaceRelative("prev");
                } else if (event.key === Qt.Key_Right) {
                    if (!panelWindow.searchingText)
                        WM.switchWorkspaceRelative("next");
                }
            }

            SearchWidget {
                id: searchWidget
                anchors.horizontalCenter: parent.horizontalCenter
                hasFavorites: favoritesPanel.item?.hasFavorites ?? false
                openingPresentation: overviewScope.clipboardOpening
                decorationsReady: !overviewScope.clipboardOpening
                favoritesFocused: favoritesPanel.item?.activeFocus ?? false
                onFocusFavoritesRequested: favoritesPanel.item?.focusFirstItem()
                Synchronizer on searchingText {
                    property alias source: panelWindow.searchingText
                }
            }

            Loader {
                id: overviewLoader
                active: GlobalStates.overviewOpen && (Config?.options.overview.enable ?? true)
                    && (WM.compositor !== "niri" || panelWindow.searchingText === "")
                sourceComponent: WM.compositor === "niri" ? actualNiriComponent
                    : (Config?.options.overview.style ?? "default") === "niri" ? niriComponent : defaultComponent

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
        if (GlobalStates.overviewOpen && overviewScope.dontAutoCancelSearch) {
            GlobalStates.overviewOpen = false;
            return;
        }
        overviewScope.dontAutoCancelSearch = true;
        panelWindow.setSearchingText(Config.options.search.prefix.clipboard);
        GlobalStates.overviewOpen = true;
    }

    function toggleEmojis() {
        if (GlobalStates.overviewOpen && overviewScope.dontAutoCancelSearch) {
            GlobalStates.overviewOpen = false;
            return;
        }
        overviewScope.dontAutoCancelSearch = true;
        panelWindow.setSearchingText(Config.options.search.prefix.emojis);
        GlobalStates.overviewOpen = true;
    }

    function toggleSymbols() {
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