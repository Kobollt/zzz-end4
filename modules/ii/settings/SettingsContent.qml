import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.settings.pages
import qs.modules.ii.dock
import qs.modules.common.widgets
import qs.modules.common.functions as CF

Item {
    id: root
    property real contentPadding: 8
    property real surfaceRadius: 24
    property real surfaceBorder: 3
    property bool presented: true
    property int currentPage: 0
    property bool showingProfile: false
    property bool firstPageReady: false
    property bool pageActivated: false
    // Incubate only the selected default page once the desktop is idle; do
    // not create every settings page or render an extra full-screen window.
    Timer {
        interval: 850
        repeat: false
        running: Config.ready && !root.pageActivated && !root.presented && !GlobalStates.screenLocked
        onTriggered: root.pageActivated = true
    }
    property bool entryReady: false
    readonly property bool selectedPageReady: activePageLoader?.status === Loader.Ready || activePageLoader?.status === Loader.Error
    onSelectedPageReadyChanged: if (presented && selectedPageReady) entryReady = true
    Timer {
        id: entryFallback
        interval: 650
        repeat: false
        onTriggered: if (root.presented) root.entryReady = true
    }
    property int pendingPage: -1
    property int loaderRevision: 0
    readonly property var activePageLoader: {
        const revision = loaderRevision // Repeater.itemAt itself has no change signal.
        return showingProfile ? profileLoader : pagesRepeater.itemAt(currentPage)
    }
    property string pendingTerm: ""
    property string pendingSection: ""
    property bool pendingLockTab: false
    readonly property bool artReady: menuPrint.artReady && firstPageReady
    readonly property string sectionTitle: showingProfile ? Translation.tr("Profile") : (pages[currentPage]?.name ?? "")
    onPresentedChanged: {
        if (presented) {
            entryReady = selectedPageReady
            if (!entryReady) entryFallback.restart()
            pageActivated = true
            // Retain only the selected real page across exits. Reopening does
            // not re-create all of General's controls or the static previews.
            Qt.callLater(() => {
                if (!root.presented) return
                const loader = root.showingProfile ? profileLoader : pagesRepeater.itemAt(root.currentPage)
                if (loader?.item) {
                    GlobalStates.currentPageInstance = loader.item
                    root.firstPageReady = true
                    if (!root.showingProfile) root.applyPending(loader)
                }
            })
        } else {
            entryFallback.stop()
            entryReady = false
            GlobalStates.currentPageInstance = null
        }
    }

    function applyPending(loader) {
        if (!loader || !loader.item || loader.index !== root.pendingPage) return
        if (loader.index === 6 && loader.item.lockTab !== undefined)
            loader.item.lockTab = root.pendingLockTab
        const term = root.pendingTerm
        const section = root.pendingSection
        root.pendingSection = ""
        root.pendingPage = -1
        root.pendingTerm = ""
        if (term !== "") Qt.callLater(() => {
            if (!loader.item || !loader.isActive) return
            if (loader.item.revealSetting?.(term, section)) return
            loader.item.goTo?.(term)
        })
    }

    Connections {
        target: GlobalStates
        function onSettingsPageChanged() {
            if (GlobalStates.settingsPage === "") return
            const parts = GlobalStates.settingsPage.split(":")
            const pageName = parts[0]
            const searchTerm = parts.length > 1 ? parts[1] : ""
            const lockTarget = ["lock", "lockscreen"].includes(pageName.toLowerCase())
                || (/^(interface|desktop)$/i.test(pageName) && /^(lock screen|security)$/i.test(searchTerm))
            const idx = lockTarget || pageName.toLowerCase() === "sddm" ? 6
                : root.pages.findIndex(p => p.name.toLowerCase() === pageName.toLowerCase() || p.key === pageName.toLowerCase())
            if (idx >= 0) {
                root.pendingPage = idx
                root.pendingTerm = searchTerm
                root.pendingLockTab = lockTarget
                root.showingProfile = false
                root.currentPage = idx
                root.applyPending(pagesRepeater.itemAt(idx))
            }
            GlobalStates.settingsPage = ""
        }
    }
    onCurrentPageChanged: {
        if (root.pages[currentPage]?.key === "about") {
            if (SystemInfo.cpu === "") SystemInfo.refresh()
            Updates.refresh()
        }
    }

    property var pages: {
        let list = [
            { key: "quick", name: Translation.tr("Quick"),      icon: "instant_mix",    component: Qt.resolvedUrl("pages/QuickConfig.qml") },
            { key: "general", name: Translation.tr("General"),    icon: "browse",         component: Qt.resolvedUrl("pages/GeneralConfig.qml") },
            { key: "bar", name: Translation.tr("Bar"),        icon: "toast",          iconRotation: 180, component: Qt.resolvedUrl("pages/BarConfig.qml") },
            { key: "background", name: Translation.tr("Desktop"),    icon: "texture",        component: Qt.resolvedUrl("pages/BackgroundConfig.qml") },
            { key: "interface", name: Translation.tr("Interface"),  icon: "bottom_app_bar", component: Qt.resolvedUrl("pages/InterfaceConfig.qml") },
            { key: "services", name: Translation.tr("Services"),   icon: "settings",       component: Qt.resolvedUrl("pages/ServicesConfig.qml") },
            { key: "lock", name: Translation.tr("Login and lock"), icon: "lock_person", component: Qt.resolvedUrl("pages/SddmConfig.qml") },
        ]
        if (WM.compositor === "hyprland") {
                    list.push({ key: "hyprland", name: Translation.tr("Hyprland"), icon: "select_window_2", component: Qt.resolvedUrl("pages/HyprlandConfig.qml") })
                }
        if (WM.compositor === "niri") {
                    list.push({ key: "niri", name: Translation.tr("Niri"), icon: "select_window_2", component: Qt.resolvedUrl("pages/NiriConfig.qml") })
                }
        list.push({ key: "about", name: Translation.tr("About"), icon: "info", component: Qt.resolvedUrl("pages/About.qml") })
        return list
    }

    readonly property bool wide: width > 905
    readonly property bool motionEnabled: WM.compositor === "niri"
        ? NiriConfig.options.animations.enable : Config.options.hyprland.animations.enable

    // A separate restrained instrument-panel texture under actual settings,
    // with an exact rounded edge but no whole-panel shader texture.
    RoundedMenuPrint {
        id: menuPrint
        anchors.fill: parent
        artworkSource: Qt.resolvedUrl("OptionsPanelBackdrop.svg")
        artworkAspect: 1180 / 780
        cornerRadius: root.surfaceRadius
        borderInset: root.surfaceBorder
        scrimEnabled: false
    }
    RowLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10

        // The small header and account are separate objects above the menu.
        // A shared gutter keeps all interactive rows on a single visual axis.
        ColumnLayout {
            id: sideColumn
            Layout.fillHeight: true
            Layout.preferredWidth: root.wide ? 255 : 74
            Layout.minimumWidth: Layout.preferredWidth
            Layout.maximumWidth: Layout.preferredWidth
            readonly property real sidePad: root.wide ? 10 : 9
            readonly property real gutter: 12
            spacing: 8

            Item {
                id: optionsHeading
                Layout.fillWidth: true
                Layout.leftMargin: sideColumn.sidePad
                Layout.rightMargin: sideColumn.sidePad + sideColumn.gutter
                Layout.preferredHeight: root.wide ? 48 : 34
                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 0
                    visible: root.wide
                    text: "OPTIONS"
                    color: ZzzStyle.paper
                    font { family: ZzzStyle.display; pixelSize: 36; italic: true; weight: Font.Black }
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 0
                    visible: !root.wide
                    text: "instant_mix"
                    color: ZzzStyle.paper
                    iconSize: 23
                }
            }

            StorageActionButton {
                id: profileTile
                Layout.fillWidth: true
                Layout.leftMargin: sideColumn.sidePad
                Layout.rightMargin: sideColumn.sidePad + sideColumn.gutter
                Layout.preferredHeight: root.wide ? 64 : 50
                compact: !root.wide
                refined: true
                visualStyle: "profile"
                showChevron: root.wide
                selected: root.showingProfile
                text: Config.options.profile.displayName || SystemInfo.username
                subtitle: Config.options.profile.descriptionText === "::uptime::" ? Translation.tr("Up • %1").arg(DateTime.uptime) : SystemInfo.distroName
                motionEnabled: root.motionEnabled
                leadingArt: Component {
                    Item {
                        Rectangle {
                            anchors.centerIn: parent
                            width: profileTile.compact ? 32 : 40
                            height: width
                            radius: profileTile.compact ? 9 : 11
                            color: "#22242a"
                        }
                        RoundedMenuPrint {
                            id: avatarImage
                            anchors.centerIn: parent
                            width: profileTile.compact ? 28 : 36; height: width
                            artworkSource: Config.options.profile.avatarPath !== "" ? "file://" + Config.options.profile.avatarPicture : "file:///home/" + Quickshell.env("USER") + "/.face"
                            artworkAspect: 1
                            autoArtworkAspect: true
                            rasterWidth: 96
                            cornerRadius: profileTile.compact ? 7 : 9
                            borderInset: 0
                        }
                        MaterialSymbol {
                            anchors.centerIn: avatarImage
                            visible: !avatarImage.imageLoaded
                            text: "person"
                            color: ZzzStyle.paper
                            iconSize: 23
                        }
                    }
                }
                onClicked: root.showingProfile = !root.showingProfile
            }

            // Natural button stack on the existing printed panel, without
            // a separate dark navigation slab or decorative dividing lines.
            Item {
                id: navigationRail
                Layout.fillWidth: true
                Layout.fillHeight: true
                readonly property real navRowHeight: Math.max(42, Math.min(56,
                    (navScroll.height - Math.max(0, root.pages.length - 1) * navColumn.spacing) / Math.max(1, root.pages.length)))
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: sideColumn.sidePad
                    spacing: 6
                    Flickable {
                        id: navScroll
                        TouchpadScroll { view: navScroll }
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        contentHeight: navColumn.implicitHeight
                        contentWidth: width
                        boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        ColumnLayout {
                            id: navColumn
                            width: Math.max(1, navScroll.width - sideColumn.gutter)
                            spacing: 5
                            Repeater {
                                model: root.pages
                                StorageActionButton {
                                    id: nav
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: navigationRail.navRowHeight
                                    compact: !root.wide
                                    refined: true
                                    visualStyle: "navigation"
                                    showChevron: false
                                    selected: root.currentPage === index && !root.showingProfile
                                    text: modelData.name
                                    iconName: modelData.icon
                                    iconRotation: modelData.iconRotation || 0
                                    motionEnabled: root.motionEnabled
                                    onClicked: { root.currentPage = index; root.showingProfile = false }
                                }
                            }
                        }
                    }
                    StorageActionButton {
                        id: configTile
                        Layout.fillWidth: true
                        Layout.rightMargin: sideColumn.gutter
                        Layout.preferredHeight: navigationRail.navRowHeight
                        compact: !root.wide
                        refined: true
                        visualStyle: "utility"
                        showChevron: false
                        iconPixelSize: 20
                        iconName: copied.running ? "check" : "description"
                        text: Translation.tr("Config file")
                        toolTipText: Translation.tr("Open the shell config file\nAlternatively right-click to copy path")
                        motionEnabled: root.motionEnabled
                        readonly property string configPath: Directories.config + "/illogical-impulse/config.json"
                        Timer { id: copied; interval: 1500 }
                        onClicked: SettingsExternalHandoff.openUrl(configPath)
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: {
                                Quickshell.clipboardText = CF.FileUtils.trimFileProtocol(configTile.configPath)
                                copied.restart()
                            }
                        }
                    }
                }
            }
        }

        // One matte navigation rail; the actual settings sit directly on the
        // existing printed panel, not a second translucent boxed-in surface.
        Item {
            id: controlsPane
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            SettingsSearch {
                z: 10
                anchors.right: parent.right
                anchors.rightMargin: 28
                y: 6
                width: Math.min(300, parent.width - 40)
                height: 36
                pages: root.pages.concat([{key: "profile", name: Translation.tr("Profile"), component: Qt.resolvedUrl("pages/Profile.qml")}])
                onChosen: (pageIndex, term, lockTab, section) => {
                    root.pendingSection = section
                    if (pageIndex === root.pages.length) {
                        root.showingProfile = true
                        root.pendingPage = -1
                        root.pendingTerm = term
                        if (profileLoader.item) profileLoader.reveal()
                        return
                    }
                    root.pendingPage = pageIndex
                    root.pendingTerm = term
                    root.pendingLockTab = lockTab
                    root.showingProfile = false
                    root.currentPage = pageIndex
                    root.applyPending(pagesRepeater.itemAt(pageIndex))
                }
            }
            Item {
                anchors.fill: parent
                anchors.margins: 12
                anchors.topMargin: 50
                clip: true
                Repeater {
                    id: pagesRepeater
                    onItemAdded: root.loaderRevision++
                    onItemRemoved: root.loaderRevision++
                    model: root.pages
                    Loader {
                        id: pageLoader
                        required property var modelData
                        required property int index
                        readonly property bool isActive: root.currentPage === index && !root.showingProfile
                        // A foreground picker/preview/apply owns a child
                        // process and draft page state. Do not unload it
                        // during the transition (which would terminate both).
                        property bool retainedExternalJob: false
                        active: retainedExternalJob || (root.pageActivated && Config.ready && isActive && (root.presented || ["quick", "general", "bar"].includes(modelData.key)))
                        Connections {
                            target: pageLoader.item
                            ignoreUnknownSignals: true
                            function onExternalJobActiveChanged() {
                                pageLoader.retainedExternalJob = pageLoader.item?.externalJobActive === true
                            }
                        }
                        asynchronous: true
                        source: modelData.component
                        anchors.fill: parent
                        enabled: isActive
                        visible: root.presented && isActive && status === Loader.Ready
                        onLoaded: {
                            if (isActive && root.presented) {
                                GlobalStates.currentPageInstance = item
                                root.firstPageReady = true
                                root.applyPending(pageLoader)
                            }
                        }
                        onStatusChanged: {
                            // A bad page must not leave the overlay permanently
                            // blocked. Surface the error, not an empty window.
                            if (isActive && (status === Loader.Ready || status === Loader.Error))
                                root.firstPageReady = true
                        }
                    }
                }
                Loader {
                    id: profileLoader
                    function reveal() {
                        const term = root.pendingTerm
                        const section = root.pendingSection
                        root.pendingSection = ""
                        root.pendingTerm = ""
                        if (term) Qt.callLater(() => { if (item) item.revealSetting(term, section) })
                    }
                    active: root.presented && Config.ready && root.showingProfile
                    asynchronous: true
                    anchors.fill: parent
                    source: Qt.resolvedUrl("pages/Profile.qml")
                    enabled: root.showingProfile
                    visible: root.presented && root.showingProfile && status === Loader.Ready
                    onLoaded: {
                        if (root.presented) GlobalStates.currentPageInstance = item
                        reveal()
                        root.firstPageReady = true
                    }
                    onStatusChanged: if (root.showingProfile && (status === Loader.Ready || status === Loader.Error)) root.firstPageReady = true
                }
                SettingsPageSkeleton {
                    anchors.fill: parent
                    readonly property var targetLoader: root.activePageLoader
                    visible: root.presented && targetLoader?.status !== Loader.Ready && targetLoader?.status !== Loader.Error
                    isQuick: !root.showingProfile && root.pages[root.currentPage]?.key === "quick"
                    motionEnabled: root.motionEnabled && Quickshell.env("ZZZ_REDUCE_MOTION") !== "1"
                }
                Text {
                    anchors.centerIn: parent
                    width: parent.width - 32
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    readonly property var pageLoader: root.activePageLoader
                    visible: root.presented && pageLoader?.status === Loader.Error
                    text: Translation.tr("Could not load settings")
                    color: ZzzStyle.muted
                    font { family: ZzzStyle.body; pixelSize: 16 }
                }
            }
        }
    }
}
