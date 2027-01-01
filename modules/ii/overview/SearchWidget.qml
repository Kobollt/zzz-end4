pragma ComponentBehavior: Bound

import Qt.labs.synchronizer
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Layouts
import Quickshell

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Item { // Wrapper
    id: root

    readonly property string xdgConfigHome: Directories.config
    readonly property int typingDebounceInterval: 200
    readonly property int typingResultLimit: 15 // Should be enough to cover the whole view

    readonly property int resultCount: appResults.count
    property string searchingText: LauncherSearch.query
    property bool showResults: searchingText != ""
    property bool hasFavorites: false
    property bool favoritesFocused: false
    readonly property bool displayActive: GlobalStates.overviewOpen
    readonly property bool clipboardMode: LauncherSearch.query.startsWith(Config.options.search.prefix.clipboard)
    property var clipboardRows: []
    property bool resultsPrepared: false
    property bool openingPresentation: false
    property bool decorationsReady: true
    property bool spotlightMode: false
    property int spotlightPanelWidth: 668
    property int spotlightResultsMaxHeight: 600
    signal spotlightToggleRequested()
    signal spotlightDragRequested(real dx, real dy)
    onOpeningPresentationChanged: if (openingPresentation) searchBar.animateWidth = false
    onClipboardModeChanged: if (displayActive) Qt.callLater(appResults.updateResults)
    onDisplayActiveChanged: {
        resultsPrepared = false
        if (displayActive) Qt.callLater(appResults.updateResults)
        else Qt.callLater(() => {
            if (!root.displayActive) {
                debounceTimer.stop()
                resultModel.values = []
                root.clipboardRows = []
                LauncherSearch.query = ""
            }
        })
    }
    signal focusFavoritesRequested()
    signal activateEmptyRequested()
    signal workspaceNavigationRequested(int direction)
    property bool missionControlNavigation: false

    implicitWidth: searchWidgetContent.implicitWidth + Appearance.sizes.elevationMargin * 2
    implicitHeight: searchWidgetContent.implicitHeight + searchBar.verticalPadding * 2 + Appearance.sizes.elevationMargin * 2

    function focusFirstItem() {
        appResults.currentIndex = 0;
    }

    function focusResults(preferIndex) {
        if (!appResults.visible || appResults.count === 0) {
            root.focusSearchInput();
            return;
        }
        if (preferIndex !== undefined && preferIndex >= 0) {
            appResults.currentIndex = Math.min(preferIndex, appResults.count - 1);
        } else if (appResults.currentIndex < 0 || appResults.currentIndex >= appResults.count) {
            appResults.currentIndex = 0;
        }
        appResults.forceActiveFocus();
        if (appResults.currentItem)
            appResults.currentItem.forceActiveFocus();
    }

    function focusSearchInput() {
        searchBar.forceFocus();
    }

    function disableExpandAnimation() {
        searchBar.animateWidth = false;
    }

    function cancelSearch() {
        searchBar.searchInput.text = ""; 
        LauncherSearch.query = "";
        searchBar.animateWidth = true;
    }

    function setSearchingText(text) {
        if (text.startsWith(Config.options.search.prefix.clipboard)) searchBar.animateWidth = false
        searchBar.searchInput.text = text;
        LauncherSearch.query = text;
    }

    Keys.onPressed: event => {
        // Prevent Esc and Backspace from registering
        if (event.key === Qt.Key_Escape)
            return;

        if (event.key === Qt.Key_Right
                && root.searchingText.startsWith(Config.options.search.prefix.clipboard)
                && !searchBar.searchInput.activeFocus
                && root.hasFavorites) {
            root.focusFavoritesRequested();
            event.accepted = true;
            return;
        }

        // Handle Backspace: focus and delete character if not focused
        if (event.key === Qt.Key_Backspace) {
            if (!searchBar.searchInput.activeFocus) {
                root.focusSearchInput();
                if (event.modifiers & Qt.ControlModifier) {
                    // Delete word before cursor
                    let text = searchBar.searchInput.text;
                    let pos = searchBar.searchInput.cursorPosition;
                    if (pos > 0) {
                        // Find the start of the previous word
                        let left = text.slice(0, pos);
                        let match = left.match(/(\s*\S+)\s*$/);
                        let deleteLen = match ? match[0].length : 1;
                        searchBar.searchInput.text = text.slice(0, pos - deleteLen) + text.slice(pos);
                        searchBar.searchInput.cursorPosition = pos - deleteLen;
                    }
                } else {
                    // Delete character before cursor if any
                    if (searchBar.searchInput.cursorPosition > 0) {
                        searchBar.searchInput.text = searchBar.searchInput.text.slice(0, searchBar.searchInput.cursorPosition - 1) + searchBar.searchInput.text.slice(searchBar.searchInput.cursorPosition);
                        searchBar.searchInput.cursorPosition -= 1;
                    }
                }
                // Always move cursor to end after programmatic edit
                searchBar.searchInput.cursorPosition = searchBar.searchInput.text.length;
                event.accepted = true;
            }
            // If already focused, let TextField handle it
            return;
        }

        // Only handle visible printable characters (ignore control chars, arrows, etc.)
        if (event.text && event.text.length === 1 && event.key !== Qt.Key_Enter && event.key !== Qt.Key_Return && event.key !== Qt.Key_Delete && event.text.charCodeAt(0) >= 0x20) // ignore control chars like Backspace, Tab, etc.
        {
            if (!searchBar.searchInput.activeFocus) {
                root.focusSearchInput();
                // Insert the character at the cursor position
                searchBar.searchInput.text = searchBar.searchInput.text.slice(0, searchBar.searchInput.cursorPosition) + event.text + searchBar.searchInput.text.slice(searchBar.searchInput.cursorPosition);
                searchBar.searchInput.cursorPosition += 1;
                event.accepted = true;
                root.focusFirstItem();
            }
        }
    }

    StyledRectangularShadow {
        target: searchWidgetContent
    }
    Rectangle { // Background
        id: searchWidgetContent
        anchors {
            top: parent.top
            horizontalCenter: parent.horizontalCenter
            topMargin: Appearance.sizes.elevationMargin
        }
        clip: true
        implicitWidth: root.spotlightMode ? root.spotlightPanelWidth : columnLayout.implicitWidth
        implicitHeight: columnLayout.implicitHeight
        radius: root.spotlightMode ? 22 : searchBar.height / 2 + searchBar.verticalPadding
        color: root.spotlightMode ? ZzzStyle.menuGlass : Appearance.colors.colBackgroundSurfaceContainer
        border.width: root.spotlightMode ? 1 : 0
        border.color: ZzzStyle.menuEdge

        Behavior on implicitHeight {
            id: searchHeightBehavior
            enabled: GlobalStates.overviewOpen && root.showResults && !root.openingPresentation
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }

        ColumnLayout {
            id: columnLayout
            anchors {
                top: parent.top
                horizontalCenter: parent.horizontalCenter
            }
            spacing: 0
            width: root.spotlightMode ? searchWidgetContent.implicitWidth : implicitWidth

            // clip: true
            layer.enabled: root.displayActive && GraphicsInfo.api !== GraphicsInfo.Software
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: searchWidgetContent.width
                    height: searchWidgetContent.height
                    radius: searchWidgetContent.radius
                }
            }

            SearchBar {
                id: searchBar
                spotlightMode: root.spotlightMode
                onSpotlightToggleRequested: root.spotlightToggleRequested()
                onSpotlightDragRequested: (dx, dy) => root.spotlightDragRequested(dx, dy)
                property real verticalPadding: 4
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.rightMargin: 4
                Layout.topMargin: verticalPadding
                Layout.bottomMargin: verticalPadding
                canFocusResults: appResults.visible && appResults.count > 0
                canFocusFavorites: root.hasFavorites
                missionControlNavigation: root.missionControlNavigation
                onWorkspaceNavigationRequested: direction => root.workspaceNavigationRequested(direction)
                onActivateResultRequested: {
                    if (root.missionControlNavigation && root.searchingText === "") root.activateEmptyRequested()
                    else if (appResults.count > 0)
                        (appResults.currentItem ?? appResults.itemAtIndex(0))?.clicked()
                }
                onFocusResultsRequested: root.focusResults(appResults.currentIndex === 0 && appResults.count > 1 ? 1 : appResults.currentIndex)
                onFocusFavoritesRequested: root.focusFavoritesRequested()
                Synchronizer on searchingText {
                    property alias source: root.searchingText
                }
            }

            Rectangle {
                // Separator
                visible: root.showResults && !root.spotlightMode
                Layout.fillWidth: true
                height: 1
                color: Appearance.colors.colOutlineVariant
            }

            StyledText {
                visible: root.spotlightMode && root.showResults && appResults.count > 0
                Layout.fillWidth: true
                Layout.leftMargin: 20
                Layout.topMargin: 4
                font.pixelSize: 12
                color: ZzzStyle.muted
                text: Translation.tr("Top result")
            }
            ListView { // App results
                id: appResults
                TouchpadScroll { view: appResults }
                visible: root.showResults && !(root.searchingText.startsWith(Config.options.search.prefix.clipboard) && appResults.count === 0)
                Layout.fillWidth: true
                implicitHeight: Math.min(root.spotlightMode ? root.spotlightResultsMaxHeight : 600, appResults.contentHeight + topMargin + bottomMargin)
                clip: true
                cacheBuffer: root.clipboardMode ? 80 : 320
                topMargin: 10
                bottomMargin: 10
                spacing: 2
                highlightMoveDuration: 100

                onFocusChanged: {
                    if (focus && (appResults.currentIndex < 0 || appResults.currentIndex >= appResults.count) && appResults.count > 0)
                        appResults.currentIndex = 0;
                }

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Right
                            && root.searchingText.startsWith(Config.options.search.prefix.clipboard)
                            && root.hasFavorites) {
                        root.focusFavoritesRequested();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Up && appResults.currentIndex <= 0) {
                        root.focusSearchInput();
                        event.accepted = true;
                    }
                }

                Connections {
                    target: root
                    function onSearchingTextChanged() {
                        if (appResults.count > 0)
                            appResults.currentIndex = 0;
                    }
                }

                function updateResults() {
                    if (!root.displayActive) return
                    const results = LauncherSearch.results ?? []
                    if (LauncherSearch.query.startsWith(Config.options.search.prefix.clipboard)) {
                        // Clipboard results are raw strings, not eager QML
                        // objects. Give the virtualized list its full snapshot
                        // once; do not rebuild all visible delegates mid-slide.
                        debounceTimer.stop()
                        if (root.clipboardRows.length !== results.length
                            || root.clipboardRows.some((entry, i) => entry !== results[i])) {
                            root.clipboardRows = results.slice()
                            root.focusFirstItem()
                        }
                    } else {
                        resultModel.values = results.slice(0, root.typingResultLimit)
                        root.focusFirstItem()
                        debounceTimer.restart()
                    }
                    root.resultsPrepared = true
                }
                Timer {
                    id: debounceTimer
                    interval: root.typingDebounceInterval
                    onTriggered: {
                        if (!root.displayActive) return
                        const all = LauncherSearch.results ?? []
                        if (!root.clipboardMode) resultModel.values = all
                    }
                }

                Connections {
                    target: LauncherSearch
                    function onResultsChanged() {
                        appResults.updateResults();
                    }
                }

                ScriptModel {
                    id: resultModel
                    objectProp: "key"
                }
                model: root.clipboardMode ? root.clipboardRows : resultModel

                Component.onCompleted: updateResults()

                delegate: SearchItem {
                    id: searchItem
                    // The selectable item for each search result
                    required property var modelData
                    required property int index
                    decorationsReady: root.decorationsReady
                    spotlightMode: root.spotlightMode
                    anchors.left: parent?.left
                    anchors.right: parent?.right
                    entry: typeof modelData === "string" ? LauncherSearch.clipboardRecord(modelData, index) : modelData
                    onCompletionRequested: prefix => {
                        root.setSearchingText(prefix)
                        searchBar.searchInput.cursorPosition = prefix.length
                        root.focusSearchInput()
                    }
                    suppressSelection: root.favoritesFocused
                    query: StringUtils.cleanOnePrefix(root.searchingText, [Config.options.search.prefix.action, Config.options.search.prefix.app, Config.options.search.prefix.clipboard, Config.options.search.prefix.emojis, Config.options.search.prefix.symbols, Config.options.search.prefix.math, Config.options.search.prefix.shellCommand, Config.options.search.prefix.webSearch])

                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Tab) {
                            if (LauncherSearch.results.length === 0)
                                return;
                            const tabbedText = LauncherSearch.resultDisplayName(searchItem.modelData);
                            LauncherSearch.query = tabbedText;
                            searchBar.searchInput.text = tabbedText;
                            event.accepted = true;
                            root.focusSearchInput();
                        }
                    }
                }
            }

            Item {
                visible: root.showResults && root.searchingText.startsWith(Config.options.search.prefix.clipboard) && appResults.count === 0
                Layout.fillWidth: true
                implicitHeight: emptyClipboardRow.implicitHeight + 32

                RowLayout {
                    id: emptyClipboardRow
                    anchors.centerIn: parent
                    spacing: 8

                    MaterialSymbol {
                        text: "content_paste_off"
                        iconSize: Appearance.font.pixelSize.larger
                        color: Appearance.colors.colSubtext
                    }

                    StyledText {
                        text: Translation.tr("Clipboard history is empty")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }
    }
}
