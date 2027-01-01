pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

RowLayout {
    id: root
    spacing: 6
    property bool animateWidth: false
    property alias searchInput: searchInput
    property string searchingText
    property bool canFocusResults: false
    property bool canFocusFavorites: false
    property bool spotlightMode: false
    signal spotlightToggleRequested()
    signal spotlightDragRequested(real dx, real dy)
    property bool missionControlNavigation: false
    signal workspaceNavigationRequested(int direction)

    signal activateResultRequested()
    signal focusResultsRequested()
    signal focusFavoritesRequested()

    function forceFocus() {
        searchInput.forceActiveFocus();
    }

    enum SearchPrefixType { Action, App, Clipboard, Emojis, Symbols, Math, ShellCommand, WebSearch, Keybinds, Help, Download, DefaultSearch }

    property var searchPrefixType: {
        if (root.searchingText === Config.options.search.prefix.help) return SearchBar.SearchPrefixType.Help;
        if (root.searchingText.startsWith(Config.options.search.prefix.ytDownload)) return SearchBar.SearchPrefixType.Download;
        if (root.searchingText.startsWith(Config.options.search.prefix.action)) return SearchBar.SearchPrefixType.Action;
        if (root.searchingText.startsWith(Config.options.search.prefix.app)) return SearchBar.SearchPrefixType.App;
        if (root.searchingText.startsWith(Config.options.search.prefix.clipboard)) return SearchBar.SearchPrefixType.Clipboard;
        if (root.searchingText.startsWith(Config.options.search.prefix.emojis)) return SearchBar.SearchPrefixType.Emojis;
        if (root.searchingText.startsWith(Config.options.search.prefix.symbols)) return SearchBar.SearchPrefixType.Symbols;
        if (root.searchingText.startsWith(Config.options.search.prefix.math)) return SearchBar.SearchPrefixType.Math;
        if (root.searchingText.startsWith(Config.options.search.prefix.shellCommand)) return SearchBar.SearchPrefixType.ShellCommand;
        if (root.searchingText.startsWith(Config.options.search.prefix.webSearch)) return SearchBar.SearchPrefixType.WebSearch;
        if (root.searchingText.startsWith(Config.options.search.prefix.keybinds ?? "<")) return SearchBar.SearchPrefixType.Keybinds;
        return SearchBar.SearchPrefixType.DefaultSearch;
    }
    
    MaterialShapeWrappedMaterialSymbol {
        id: searchIcon
        visible: !root.spotlightMode
        Layout.alignment: Qt.AlignVCenter
        iconSize: Appearance.font.pixelSize.huge
        shape: switch(root.searchPrefixType) {
            case SearchBar.SearchPrefixType.Action: return MaterialShape.Shape.Pill;
            case SearchBar.SearchPrefixType.App: return MaterialShape.Shape.Clover4Leaf;
            case SearchBar.SearchPrefixType.Clipboard: return MaterialShape.Shape.Gem;
            case SearchBar.SearchPrefixType.Emojis: return MaterialShape.Shape.Sunny;
            case SearchBar.SearchPrefixType.Symbols: return MaterialShape.Shape.Clover4Leaf;
            case SearchBar.SearchPrefixType.Math: return MaterialShape.Shape.PuffyDiamond;
            case SearchBar.SearchPrefixType.ShellCommand: return MaterialShape.Shape.PixelCircle;
            case SearchBar.SearchPrefixType.WebSearch: return MaterialShape.Shape.SoftBurst;
            case SearchBar.SearchPrefixType.Keybinds: return MaterialShape.Shape.Cookie4Sided;
            default: return MaterialShape.Shape.Cookie7Sided;
        }
        text: switch (root.searchPrefixType) {
            case SearchBar.SearchPrefixType.Help: return "help";
            case SearchBar.SearchPrefixType.Download: return "download";
            case SearchBar.SearchPrefixType.Action: return "settings_suggest";
            case SearchBar.SearchPrefixType.App: return "apps";
            case SearchBar.SearchPrefixType.Clipboard: return "content_paste_search";
            case SearchBar.SearchPrefixType.Emojis: return "add_reaction";
            case SearchBar.SearchPrefixType.Symbols: return "interests";
            case SearchBar.SearchPrefixType.Math: return "calculate";
            case SearchBar.SearchPrefixType.ShellCommand: return "terminal";
            case SearchBar.SearchPrefixType.WebSearch: return "travel_explore";
            case SearchBar.SearchPrefixType.DefaultSearch: return "search";
            case SearchBar.SearchPrefixType.Keybinds: return "keyboard_command_key";
            default: return "search";
        }
        MouseArea {
            id: normalSpotlightGrip
            anchors.fill: parent
            enabled: root.searchPrefixType === SearchBar.SearchPrefixType.DefaultSearch
            hoverEnabled: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.spotlightToggleRequested()
            StyledToolTip { extraVisibleCondition: normalSpotlightGrip.enabled && normalSpotlightGrip.containsMouse; text: Translation.tr("Spotlight search") }
        }
    }
    Item {
        visible: root.spotlightMode
        Layout.preferredWidth: 48
        Layout.preferredHeight: 60
        MaterialSymbol {
            anchors.centerIn: parent
            iconSize: 28
            text: "search"
            color: ZzzStyle.muted
        }
        MouseArea {
            id: spotlightGrip
            objectName: "spotlight-drag-grip"
            anchors.fill: parent
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property point lastPoint
            onPressed: mouse => { lastPoint = mapToItem(null, mouse.x, mouse.y) }
            onPositionChanged: mouse => {
                if (!pressed) return
                const point = mapToItem(null, mouse.x, mouse.y)
                root.spotlightDragRequested(point.x - lastPoint.x, point.y - lastPoint.y)
                lastPoint = point
            }
        }
    }
    ToolbarTextField { // Search box
        id: searchInput
        Layout.topMargin: 4
        Layout.bottomMargin: 4
        implicitHeight: root.spotlightMode ? 58 : 40
        Layout.fillWidth: root.spotlightMode
        colBackground: root.spotlightMode ? "transparent" : Appearance.colors.colLayer1
        color: root.spotlightMode ? ZzzStyle.paper : Appearance.colors.colOnLayer1
        placeholderTextColor: root.spotlightMode ? ZzzStyle.muted : Appearance.colors.colSubtext
        focus: GlobalStates.overviewOpen
        font.pixelSize: root.spotlightMode ? 23 : Appearance.font.pixelSize.small
        placeholderText: Translation.tr(root.spotlightMode ? "Spotlight search" : "Search, calculate or run")
        implicitWidth: root.spotlightMode ? 480 : root.searchingText == "" ? Appearance.sizes.searchWidthCollapsed : Appearance.sizes.searchWidth

        Behavior on implicitWidth {
            id: searchWidthBehavior
            enabled: root.animateWidth && !root.spotlightMode
            NumberAnimation {
                duration: 300
                easing.type: Appearance.animation.elementMove.type
                easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
            }
        }

        onTextChanged: LauncherSearch.query = text

        onAccepted: root.activateResultRequested()

        Keys.onPressed: event => {
            if (root.missionControlNavigation && text === "" && [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(event.key)) {
                root.workspaceNavigationRequested(event.key === Qt.Key_Left || event.key === Qt.Key_Up ? -1 : 1); event.accepted = true; return
            }
            if (event.key === Qt.Key_Tab) {
                if (LauncherSearch.results.length === 0) return;
                const tabbedText = LauncherSearch.resultDisplayName(LauncherSearch.results[0]);
                LauncherSearch.query = tabbedText;
                searchInput.text = tabbedText;
                event.accepted = true;
            } else if (event.key === Qt.Key_Down) {
                if (root.canFocusResults) {
                    root.focusResultsRequested();
                    event.accepted = true;
                }
            } else if (event.key === Qt.Key_Right) {
                if (root.searchPrefixType === SearchBar.SearchPrefixType.Clipboard
                        && root.canFocusFavorites
                        && searchInput.selectedText === ""
                        && searchInput.cursorPosition >= searchInput.text.length) {
                    root.focusFavoritesRequested();
                    event.accepted = true;
                }
            }
        }
    }

    IconToolbarButton {
        id: wipeClipboardButton
        visible: root.searchPrefixType === SearchBar.SearchPrefixType.Clipboard
        enabled: Cliphist.entries.length > 0
        Layout.topMargin: 4
        Layout.bottomMargin: 4
        onClicked: Cliphist.wipe()
        text: "delete_sweep"
        StyledToolTip {
            text: Translation.tr("Clear clipboard history")
        }
    }

    IconToolbarButton {
        visible: !root.spotlightMode
        Layout.topMargin: 4
        Layout.bottomMargin: 4
        onClicked: {
            GlobalStates.overviewOpen = false;
            Quickshell.execDetached(["qs", "-p", Quickshell.shellPath(""), "ipc", "call", "region", "search"]);
        }
        text: "image_search"
        StyledToolTip {
            text: Translation.tr("Google Lens")
        }
    }

    IconToolbarButton {
        id: songRecButton
        visible: !root.spotlightMode
        Layout.topMargin: 4
        Layout.bottomMargin: 4
        Layout.rightMargin: 4
        toggled: SongRec.running
        onClicked: SongRec.toggleRunning()
        text: "music_cast"

        StyledToolTip {
            text: Translation.tr("Recognize music")
        }

        colText: toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurfaceVariant
        background: MaterialShape {
            RotationAnimation on rotation {
                running: songRecButton.toggled
                duration: 12000
                easing.type: Easing.Linear
                loops: Animation.Infinite
                from: 0
                to: 360
            }
            shape: {
                if (songRecButton.down) {
                    return songRecButton.toggled ? MaterialShape.Shape.Circle : MaterialShape.Shape.Square
                } else {
                    return songRecButton.toggled ? MaterialShape.Shape.SoftBurst : MaterialShape.Shape.Circle
                }
            }
            color: {
                if (songRecButton.toggled) {
                    return songRecButton.hovered ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary
                } else {
                    return songRecButton.hovered ? Appearance.colors.colSurfaceContainerHigh : ColorUtils.transparentize(Appearance.colors.colSurfaceContainerHigh)
                }
            }
            Behavior on color {
                animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
            }
        }
    }

    IconToolbarButton {
        visible: root.spotlightMode
        Layout.rightMargin: 6
        colText: ZzzStyle.muted
        text: "overview_key"
        onClicked: root.spotlightToggleRequested()
        StyledToolTip { text: Translation.tr("Back to overview") }
    }

}
