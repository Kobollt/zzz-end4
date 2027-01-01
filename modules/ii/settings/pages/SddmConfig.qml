import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.ii.lock
import "../../lock/MediaSelection.js" as MediaSelection
import qs.modules.common
import qs.modules.common.widgets

ContentPage {
    id: page
    forceWidth: true
    bottomContentPadding: 22
    stickyPreviewItem: lockPreviewPane
    ColumnLayout {
        id: lockPreviewPane
        parent: page.stickyPreviewContainer
        anchors { top: parent.top; left: parent.left; right: parent.right }
        spacing: 8
        StyledText {
            visible: !page.stickyCompact; Layout.fillWidth: true
            text: page.lockTab ? Translation.tr("Lock Screen") + " · " + Translation.tr("Preview") : "SDDM · " + Translation.tr("Preview")
            color: ZzzStyle.options.paper; font.family: ZzzStyle.options.body; font.weight: Font.Black; font.italic: true; font.pixelSize: 20
            elide: Text.ElideRight
        }
        Item {
            id: previewSlot
            Layout.fillWidth: true
            implicitHeight: frame.implicitHeight
        }
        GridLayout {
            id: loginWallpaperActions
            visible: !page.stickyCompact && !page.lockTab
            Layout.fillWidth: true; columns: 1; rowSpacing: 8
        }
        GridLayout {
            id: lockWallpaperActions
            visible: !page.stickyCompact && page.lockTab
            Layout.fillWidth: true; columns: 1; rowSpacing: 8
        }
        GridLayout {
            id: loginCommitActions
            visible: !page.stickyCompact && !page.lockTab
            Layout.fillWidth: true; columns: 2; columnSpacing: 8; uniformCellWidths: true
        }
    }
    readonly property string theme: "/usr/share/sddm/themes/zzz-sddm-theme/"
    readonly property string helper: Quickshell.shellPath("scripts/sddm-options.py")
    property string avatarPath: ""
    property string wallPath: ""
    property bool usePhoto: true
    property bool useWall: false
    property string accent: "#ff8457"
    property string message: ""
    property bool ready: false
    property bool installed: false
    property bool greeter: false
    property bool terminal: false
    property bool hasVideo: false

    property bool lockTab: false
    property int loginClockPlate: 2
    property bool loginBlurEnabled: false
    property int loginBlurSamples: 20
    property int loginBlurZoom: 110
    property int loginBlurRadius: 100
    property bool follow: false
    property alias autoAccent: autoSwitch.checked
    readonly property string desktop: Config.options.background.wallpaperPath || Wallpapers.confirmedPath
    readonly property string wall: lockTab ? Config.options.background.lockWall || desktop
        : follow && desktop ? desktop : useWall && !follow ? wallPath || theme + "Backgrounds/login-wall.png" : installed ? theme + "Backgrounds/laying.png" : Quickshell.shellPath("Wallpapers/laying.png")
    readonly property string still: /\.(mp4|mov|webm|mkv|avi)$/i.test(wall) ? Config.options.background.thumbnailPath : wall
    readonly property string photo: (lockTab ? Config.options.lock.avatarPath : avatarPath) || theme + "Assets/icons/avatar.png"
    readonly property bool previewRetained: page.visible || (GlobalStates.screenLocked && GlobalStates.settingsOpen)
    WallpaperPalette { id: palette; path: page.previewRetained ? page.still : "" }
    onLockTabChanged: { contentY = 0; entrance.restart() }
    // Keep this exact draft and its child process alive while Options exits.
    // The animation must release the focus grab before opening any dialog.
    property bool externalJobActive: false
    property string pendingExternalKind: ""
    property bool resumeSettings: false

    function beginExternal(kind) {
        if (externalJobActive || GlobalStates.screenLocked) return
        externalJobActive = true
        pendingExternalKind = kind
        resumeSettings = true
        GlobalStates.settingsOpen = false
        startPendingExternal()
    }
    function startPendingExternal() {
        if (!externalJobActive || pendingExternalKind === "" || GlobalStates.settingsOverlayPresented
                || GlobalStates.settingsOpen || GlobalStates.screenLocked) return
        const kind = pendingExternalKind
        pendingExternalKind = ""
        if (kind === "picker") picker.running = true
        else task.running = true
        Qt.callLater(() => {
            // Recover gracefully if the dialog executable failed to start.
            if (externalJobActive && !picker.running && !task.running) finishExternal()
        })
    }
    function finishExternal() {
        if (!externalJobActive) return
        pendingExternalKind = ""
        // Let stdout collectors and exit handlers apply results to the same
        // live draft before allowing its Loader to release it.
        Qt.callLater(() => {
            if (!externalJobActive) return
            if (resumeSettings && !GlobalStates.screenLocked) GlobalStates.settingsOpen = true
            resumeSettings = false
            externalJobActive = false
        })
    }
    Connections {
        target: GlobalStates
        function onSettingsOverlayPresentedChanged() { page.startPendingExternal() }
        function onSettingsOpenChanged() {
            if (GlobalStates.settingsOpen && page.externalJobActive) {
                page.resumeSettings = false
                if (page.pendingExternalKind !== "") page.finishExternal()
            }
        }
        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked && page.externalJobActive) {
                page.resumeSettings = false
                if (page.pendingExternalKind !== "") page.finishExternal()
            }
        }
    }
    function editImage(avatar) {
        if (externalJobActive) return
        picker.isLock = lockTab
        picker.isPhoto = avatar
        message = ""
        picker.command = ["bash", Quickshell.shellPath("scripts/pick-image.sh"), avatar ? "avatar" : "wall"]
        beginExternal("picker")
    }
    function run(mode) {
        if (externalJobActive || (follow && !desktop)) return
        const data = {photo: Number(usePhoto), background: Number(useWall), video: Number(intro.checked),
                      clockPlate: loginClockPlate, blurEnabled: Number(loginBlurEnabled), blurSamples: loginBlurSamples, blurZoom: loginBlurZoom, blurRadius: loginBlurRadius, spin: rotationTime.value, autoAccent: Number(autoAccent), follow: Number(follow), desktopPath: desktop, idle: timeout.value, accent: accent,
                      avatarPath: avatarPath, wallPath: wallPath, sampled: String(palette.accent), language: Translation.languageCode}
        task.action = mode
        task.command = ["python3", helper, mode, JSON.stringify(data)]
        message = ""
        beginExternal("task")
    }

    Process {
        id: readSettings
        running: true
        command: ["python3", page.helper, "read"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text.trim()) { page.message = Translation.tr("Could not read login settings. Install python-pillow."); return }
                const data = JSON.parse(text)
                page.usePhoto = !!data.photo
                page.useWall = !!data.background
                page.accent = data.accent
                page.installed = data.installed
                page.greeter = data.greeter
                page.terminal = data.terminal
                page.hasVideo = data.hasVideo
                intro.checked = data.hasVideo && !!data.video
                rotationTime.value = data.spin
                page.loginClockPlate = data.clockPlate
                page.loginBlurEnabled = !!data.blurEnabled
                page.loginBlurSamples = data.blurSamples
                page.loginBlurZoom = data.blurZoom
                page.loginBlurRadius = data.blurRadius
                page.follow = !!data.follow
                page.autoAccent = !!data.autoAccent
                timeout.value = data.idle
                page.ready = true
            }
        }
    }
    Process {
        id: picker
        property bool isPhoto
        property bool isLock
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim()
                if (!path) return
                if (picker.isLock) {
                    Config.options.lock.avatarPath = path
                    Config.options.lock.showPhoto = true
                } else if (picker.isPhoto) {
                    page.avatarPath = path
                    page.usePhoto = true
                } else {
                    page.follow = false
                    page.wallPath = path
                    page.useWall = true
                }
                page.message = ""
            }
        }
        onExited: code => {
            if (code === 127) page.message = Translation.tr("No compatible image picker is available.")
            else if (code > 1) page.message = Translation.tr("Could not open image picker")
            page.finishExternal()
        }
    }
    Process {
        id: task
        property string action
        onExited: (code, status) => {
            if (action === "apply") {
                if (code === 0) page.installed = true
                page.message = code === 0 ? Translation.tr("Login settings saved") : Translation.tr("Settings not saved. Check sudo confirmation.")
                page.finishExternal()
            } else {
                page.message = code === 0 ? "" : Translation.tr("Could not open preview")
                page.finishExternal()
            }
        }
    }


    component Action: Button {
        id: key
        property string materialIcon
        property string mainText
        property color colBackground: ZzzStyle.options.menuCard
        property bool selected: false
        // Keep background choices distinct from selected navigation tabs.
        property bool shadeSelection: false
        property bool primaryAction: false
        readonly property color selectedBackground: shadeSelection ? Qt.darker(colBackground, 1.65) : primaryAction ? ZzzStyle.options.accent : ZzzStyle.options.menuSelection
        readonly property color labelColor: selected && !shadeSelection ? (primaryAction ? ZzzStyle.options.ink : ZzzStyle.options.accent) : ZzzStyle.options.paper
        Accessible.role: shadeSelection ? Accessible.RadioButton : Accessible.Button
        Accessible.name: mainText
        Accessible.checkable: shadeSelection
        Accessible.checked: shadeSelection && selected
        Layout.minimumWidth: 0
        implicitHeight: Math.max(40,contentItem.implicitHeight+12)
        implicitWidth: label.implicitWidth + 24
        leftPadding: 12; rightPadding: 12; topPadding: 6; bottomPadding: 6
        hoverEnabled: true
        HoverHandler { enabled: key.enabled; cursorShape: Qt.PointingHandCursor }
        scale: down ? .98 : 1
        opacity: enabled ? 1 : .72
        Behavior on scale { NumberAnimation { duration: 135; easing.type: Easing.OutCubic } }
        background: Rectangle {
            radius: height/2
            color: key.selected ? key.selectedBackground : key.down ? ZzzStyle.options.controlPressed : key.hovered ? ZzzStyle.options.controlHover : key.colBackground
            border.color: key.visualFocus ? ZzzStyle.options.paper : ZzzStyle.options.menuEdge
            border.width: 1
            Behavior on color { ColorAnimation { duration: 150 } }
        }
        contentItem: RowLayout {
            id: label
            spacing: 7
            MaterialSymbol { Layout.alignment: Qt.AlignVCenter; text: key.materialIcon; iconSize: 19; color: caption.color }
            Text {
                id: caption
                Layout.alignment: Qt.AlignVCenter; Layout.fillWidth: true; Layout.minimumWidth: 0
                wrapMode: Text.Wrap
                text: key.mainText
                color: key.labelColor
                font { family: ZzzStyle.options.body; pixelSize: 15; weight: Font.Black; italic: true }
            }
        }
    }

    ColumnLayout {
        id: body
        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: ZzzStyle.options.accent
            visible: text !== ""
            text: page.message || (page.lockTab || !page.ready ? ""
                : !page.greeter ? Translation.tr("Run bash install.sh in the zzz-end4 folder to install SDDM.")
                : !page.terminal ? Translation.tr("Install kitty for sudo confirmation.")
                : !page.installed ? Translation.tr("Apply will install and select the ZZZ login theme using sudo.") : "")
            onTextChanged: if (text) page.contentY = 0
        }
        Layout.fillWidth: true
        spacing: 12
        RowLayout {
            spacing: 9
            Action { materialIcon: "login"; mainText: "SDDM"; selected: !page.lockTab; onClicked: page.lockTab = false }
            Action { materialIcon: "lock"; mainText: Translation.tr("Lock Screen"); selected: page.lockTab; onClicked: page.lockTab = true }
            Item { Layout.fillWidth: true }
        }
        ContentSection {
            icon: "schedule"
            title: Translation.tr("Clock panel")
            Timer {
                id: clockSamples
                property date now: new Date()
                interval: 60000
                running: page.visible
                repeat: true
                onTriggered: now = new Date()
            }
            GridLayout {
                Layout.fillWidth: true
                columns: body.width >= 520 ? 3 : body.width >= 340 ? 2 : 1
                rowSpacing: 9; columnSpacing: 9
                uniformCellWidths: true
                Repeater {
                    model: [Translation.tr("Week"), Translation.tr("Stickers"), Translation.tr("Time of day")]
                    delegate: RippleButton {
                        id: choice
                        required property int index
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: Math.max(126, Math.min(182, body.width / 5))
                        enabled: page.lockTab || page.ready
                        toggled: index === (page.lockTab ? Config.options.lock.clockPlate : page.loginClockPlate)
                        buttonRadius: ZzzStyle.options.menuRadius
                        padding: 0
                        Accessible.name: modelData
                        colBackground: ZzzStyle.options.menuCard
                        colBackgroundHover: ZzzStyle.options.controlHover
                        colBackgroundToggled: ZzzStyle.options.menuHighlight
                        colBackgroundToggledHover: ZzzStyle.options.controlHover
                        onClicked: {
                            if (page.lockTab) Config.options.lock.clockPlate = index
                            else page.loginClockPlate = index
                        }
                        contentItem: Item {
                            Image {
                                anchors.fill: parent
                                anchors.margins: 7
                                anchors.bottomMargin: 44
                                source: page.still || ""
                                sourceSize: Qt.size(22, 12)
                                smooth: true
                                asynchronous: true
                                opacity: 0.32
                            }
                            Item {
                                anchors.fill: parent
                                anchors.margins: 7
                                anchors.bottomMargin: 44
                                ClockPlate {
                                    now: clockSamples.now
                                    style: choice.index
                                    languageCode: Translation.languageCode
                                    unit: Math.max(0, Math.min((parent.width - 12) / [524,326,456][style], (parent.height - 8) / 137) / 1.34)
                                    y: (parent.height - height) / 2
                                }
                            }
                            Rectangle {
                                anchors.fill: parent
                                color: "transparent"
                                radius: ZzzStyle.options.menuRadius
                                border.width: choice.toggled ? 2 : 1
                                border.color: choice.toggled ? ZzzStyle.options.accent : "#19ffffff"
                            }
                            RowLayout {
                                anchors { bottom: parent.bottom; left: parent.left; right: parent.right; margins: 12 }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: choice.modelData
                                    elide: Text.ElideRight
                                    color: choice.toggled ? ZzzStyle.options.accent : ZzzStyle.options.paper
                                    font { family: ZzzStyle.options.body; pixelSize: 15; weight: Font.Black; italic: true }
                                }
                                MaterialSymbol {
                                    text: choice.toggled ? "check_circle" : "radio_button_unchecked"
                                    color: choice.toggled ? ZzzStyle.options.accent : ZzzStyle.options.muted
                                    iconSize: 19
                                }
                            }
                        }
                    }
                }
            }
        }
    ColumnLayout {
        visible: !page.lockTab
        Layout.fillWidth: true
        spacing: 12
        GridLayout {
            id: loginControlsGrid
            columns: body.width >= 420 ? 2 : 1
            Layout.fillWidth: true
            rowSpacing: 6; columnSpacing: 6
            uniformCellWidths: true
            uniformCellHeights: true
            Action {
                Layout.fillWidth: true
                materialIcon: "account_circle"
                mainText: Translation.tr("Avatar")
                onClicked: page.editImage(true)
            }
            Action {
                Layout.fillWidth: true
                materialIcon: "restart_alt"
                mainText: Translation.tr("Reset avatar")
                onClicked: { page.usePhoto = false; page.avatarPath = "" }
            }
            Action {
                Layout.fillWidth: true
                objectName: "sddmCustomWallpaper"
                parent: page.stickyCompact ? loginControlsGrid : loginWallpaperActions
                Layout.row: page.stickyCompact ? -1 : 0
                shadeSelection: true
                materialIcon: "image"
                mainText: Translation.tr("Change wallpaper")
                selected: page.useWall && !page.follow
                onClicked: page.editImage(false)
            }
            Action {
                Layout.fillWidth: true
                objectName: "sddmDefaultWallpaper"
                parent: page.stickyCompact ? loginControlsGrid : loginWallpaperActions
                Layout.row: page.stickyCompact ? -1 : 1
                shadeSelection: true
                materialIcon: "wallpaper"
                mainText: Translation.tr("Default wallpaper")
                selected: !page.useWall && !page.follow
                enabled: page.ready
                onClicked: { page.follow = false; page.useWall = false; page.wallPath = "" }
            }
            Action {
                objectName: "sddmCurrentWallpaper"
                parent: page.stickyCompact ? loginControlsGrid : loginWallpaperActions
                Layout.row: page.stickyCompact ? -1 : 2
                shadeSelection: true
                Layout.columnSpan: parent.columns ?? 1
                Layout.fillWidth: true
                materialIcon: "sync"
                mainText: Translation.tr("Current desktop wallpaper")
                enabled: page.ready && !!page.desktop
                selected: page.follow
                onClicked: { page.follow = true; page.useWall = false; page.wallPath = "" }
            }
        }
        StyledText {
            Layout.fillWidth: true
            visible: page.follow || !page.desktop
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            text: !page.desktop ? Translation.tr("Choose a desktop wallpaper first.")
                : Translation.tr("After Apply, SDDM follows the desktop wallpaper, including future changes.")
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: controls.implicitHeight + 20
            radius: ZzzStyle.options.menuRadius
            color: ZzzStyle.options.menuCard
            ColumnLayout {
                id: controls
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6
                ConfigSwitch {
                    optionsStyle: true
                    text: Translation.tr("Accent from wallpaper")
                    buttonIcon: "palette"
                    id: autoSwitch
                    checked: true
                }
                ManualAccentPicker {
                    visible: !page.autoAccent
                    Layout.fillWidth: true
                    Layout.leftMargin: 38
                    Layout.bottomMargin: 4
                    selected: page.accent
                    label: Translation.tr("Manual accent")
                    labelColor: Appearance.colors.colSubtext
                    onChosen: value => page.accent = value
                }
                ConfigSwitch {
                    optionsStyle: true
                    id: intro
                    visible: page.hasVideo
                    text: Translation.tr("Intro video")
                    buttonIcon: "movie"
                }
                ConfigSpinBox {
                    optionsStyle: true
                    id: rotationTime
                    text: Translation.tr("Gear rotation (ms)")
                    icon: "rotate_right"
                    Layout.fillWidth: true
                    from: 80; to: 450; stepSize: 10; value: 285
                }
                ConfigSpinBox {
                    optionsStyle: true
                    id: timeout
                    text: Translation.tr("Return to intro (s)")
                    icon: "timer"
                    Layout.fillWidth: true
                    from: 15; to: 300; stepSize: 5; value: 30
                }
            }
        }
        ContentSubsection {
            title: Translation.tr("Style: Blurred")
            GroupedList {
                optionsStyle: true
                ConfigSwitch {
                    optionsStyle: true
                    buttonIcon: "blur_on"
                    text: Translation.tr("Enable blur")
                    checked: page.loginBlurEnabled
                    onCheckedChanged: page.loginBlurEnabled = checked
                }
                ConfigSpinBox {
                    optionsStyle: true
                    icon: "deblur"
                    text: Translation.tr("Samples")
                    value: page.loginBlurSamples
                    from: 1; to: 200; stepSize: 1
                    onValueChanged: page.loginBlurSamples = value
                }
                ConfigSpinBox {
                    optionsStyle: true
                    icon: "loupe"
                    text: Translation.tr("Extra wallpaper zoom (%)")
                    value: page.loginBlurZoom
                    from: 1; to: 150; stepSize: 2
                    onValueChanged: page.loginBlurZoom = value
                }
            }
        }
        RowLayout {
            id: loginButtonsRow
            visible: page.stickyCompact
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            Action {
                parent: page.stickyCompact ? loginButtonsRow : loginCommitActions
                Layout.fillWidth: true
                Layout.column: page.stickyCompact ? -1 : 0
                materialIcon: "play_arrow"
                mainText: Translation.tr("Preview")
                enabled: page.ready && page.greeter && (!page.follow || !!page.desktop) && !page.externalJobActive
                onClicked: page.run("preview")
            }
            Action {
                parent: page.stickyCompact ? loginButtonsRow : loginCommitActions
                Layout.fillWidth: true
                Layout.column: page.stickyCompact ? -1 : 1
                primaryAction: true
                materialIcon: "save"
                mainText: Translation.tr("Apply")
                enabled: page.ready && page.greeter && page.terminal && (!page.follow || !!page.desktop) && !page.externalJobActive
                selected: true
                onClicked: page.run("apply")
            }
        }

    }

        ColumnLayout {
            visible: page.lockTab
            Layout.fillWidth: true
            spacing: 12
            GridLayout {
                Layout.fillWidth: true
                columns: body.width >= 680 ? 2 : 1
                uniformCellWidths: true
                columnSpacing: 12
                rowSpacing: 12
                ContentSection {
                    Layout.alignment: Qt.AlignTop
                    icon: "lock"
                    title: Translation.tr("Lock screen")
                    shape: MaterialShape.Shape.Pentagon

                    GroupedList {
                        optionsStyle: true
                        ConfigSelectionArray {
                            optionsStyle: true
                            compactLabels: true
                            icon: "lock"
                            text: Translation.tr("Lock provider")
                            currentValue: Config.options.lock.useHyprlock
                            options: [{ displayName: "Shell Zenless", icon: "lock", value: false },
                                      { displayName: "Hyprlock", icon: "water_drop", value: true }]
                            onSelected: enabled => Config.options.lock.useHyprlock = enabled
                        }
                        ConfigSwitch {
                            optionsStyle: true
                            buttonIcon: "account_circle"
                            text: Translation.tr("Launch on startup")
                            checked: Config.options.lock.launchOnStartup
                            onCheckedChanged: { Config.options.lock.launchOnStartup = checked }
                        }
                        ConfigSwitch {
                            optionsStyle: true
                            buttonIcon: "widgets"
                            enabled: WM.compositor !== "niri"
                            text: Translation.tr("Show Widgets")
                            checked: Config.options.lock.showWidgets
                            onCheckedChanged: { Config.options.lock.showWidgets = checked }
                        }
                        ConfigSwitch {
                            optionsStyle: true
                            buttonIcon: "tools_installation_kit"
                            text: Translation.tr("Show Toolbars")
                            checked: Config.options.lock.showToolbars
                            onCheckedChanged: { Config.options.lock.showToolbars = checked }
                        }
                        ConfigSwitch {
                            optionsStyle: true
                            buttonIcon: "music_note"
                            enabled: Config.options.lock.showToolbars
                            text: Translation.tr("Show media player info")
                            checked: Config.options.lock.showMedia
                            onCheckedChanged: { Config.options.lock.showMedia = checked }
                        }
                        ConfigSwitch {
                            optionsStyle: true
                            text: Translation.tr("Show media player")
                            buttonIcon: "music_note"
                            checked: Config.options.lock.showMpv
                            onCheckedChanged: Config.options.lock.showMpv = checked
                        }
                    }

                }
                ContentSection {
                    Layout.alignment: Qt.AlignTop
                    icon: "palette"
                    title: Translation.tr("Appearance")
                    GroupedList {
                        optionsStyle: true

                        ConfigSpinBox {
                            optionsStyle: true
                            text: Translation.tr("Gear rotation (ms)"); icon: "rotate_right"
                            from: 80; to: 450; stepSize: 10
                            value: Config.options.lock.gearTime
                            onValueChanged: Config.options.lock.gearTime = value
                        }
                        ConfigSwitch {
                            optionsStyle: true
                            text: Translation.tr("Show avatar"); buttonIcon: "person"
                            checked: Config.options.lock.showPhoto
                            onCheckedChanged: Config.options.lock.showPhoto = checked
                        }
                        ConfigSwitch {
                            optionsStyle: true
                            visible: page.hasVideo
                            text: Translation.tr("Lock intro video"); buttonIcon: "movie"
                            checked: Config.options.lock.videoIntro
                            onCheckedChanged: Config.options.lock.videoIntro = checked
                        }
                        ConfigSwitch {
                            optionsStyle: true
                            text: Translation.tr("Animate video and GIF wallpaper"); buttonIcon: "play_circle"
                            checked: Config.options.lock.animateWallpaper
                            onCheckedChanged: Config.options.lock.animateWallpaper = checked
                        }
                        ConfigSwitch {
                            optionsStyle: true
                            visible: Config.options.lock.useHyprlock && Config.options.background.centeredWallpaper
                            text: Translation.tr("Centered wallpaper on lock"); buttonIcon: "image"
                            checked: Config.options.background.centeredWallpaperOnlyWhenLocked
                            onCheckedChanged: Config.options.background.centeredWallpaperOnlyWhenLocked = checked
                        }

                    }
                }
            }
            ContentSection {
                icon: "security"
                title: Translation.tr("Security")
                GroupedList {
                    optionsStyle: true
                    ConfigRow {
                        uniform: true
                        ConfigSwitch {
                            optionsStyle: true
                            buttonIcon: "settings_power"
                            text: Translation.tr("Require password to power off/restart")
                            checked: Config.options.lock.security.requirePasswordToPower
                            onCheckedChanged: { Config.options.lock.security.requirePasswordToPower = checked }
                        }
                        ConfigSwitch {
                            optionsStyle: true
                            buttonIcon: "key_vertical"
                            text: Translation.tr("Also unlock keyring")
                            checked: Config.options.lock.security.unlockKeyring
                            onCheckedChanged: { Config.options.lock.security.unlockKeyring = checked }
                        }
                    }
                }
            }

            GridLayout {
                id: lockImageGrid
                columns: body.width >= 420 ? 2 : 1
                Layout.fillWidth: true
                rowSpacing: 6; columnSpacing: 6
                uniformCellWidths: true
                uniformCellHeights: true
                Action { Layout.fillWidth: true; materialIcon: "account_circle"; mainText: Translation.tr("Avatar"); onClicked: page.editImage(true) }
                Action { Layout.fillWidth: true; materialIcon: "restart_alt"; mainText: Translation.tr("Use login avatar"); onClicked: { Config.options.lock.avatarPath = ""; Config.options.lock.showPhoto = true } }
                Action { parent: page.stickyCompact ? lockImageGrid : lockWallpaperActions; Layout.fillWidth: true; Layout.row: page.stickyCompact ? -1 : 0; materialIcon: "wallpaper"; mainText: Translation.tr("Change wallpaper"); onClicked: { GlobalStates.wallpaperSelectorTarget = "lockWall"; GlobalStates.wallpaperSelectorOpen = true } }
                Action { parent: page.stickyCompact ? lockImageGrid : lockWallpaperActions; Layout.fillWidth: true; Layout.row: page.stickyCompact ? -1 : 1; materialIcon: "sync"; mainText: Translation.tr("Use desktop wallpaper"); enabled: !!Config.options.background.lockWall; onClicked: Config.options.background.lockWall = "" }
            }
            ContentSubsection {
                title: Translation.tr("Style: General")
                GroupedList {
                    optionsStyle: true
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "shapes"
                        text: Translation.tr("Use varying shapes for password characters")
                        checked: Config.options.lock.materialShapeChars
                        onCheckedChanged: { Config.options.lock.materialShapeChars = checked }
                    }
                }
            }

            ContentSubsection {
                title: Translation.tr("Style: Blurred")
                GroupedList {
                    optionsStyle: true
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "blur_on"
                        text: Translation.tr("Enable blur")
                        checked: Config.options.lock.blur.enable
                        onCheckedChanged: { Config.options.lock.blur.enable = checked }
                    }
                    ConfigSpinBox {
                        optionsStyle: true
                        icon: "deblur"
                        text: Translation.tr("Samples")
                        value: Config.options.lock.blur.size
                        from: 1; to: 200; stepSize: 1
                        onValueChanged: { Config.options.lock.blur.size = value }
                    }
                    ConfigSpinBox {
                        optionsStyle: true
                        icon: "loupe"
                        text: Translation.tr("Extra wallpaper zoom (%)")
                        value: Config.options.lock.blur.extraZoom * 100
                        from: 1; to: 150; stepSize: 2
                        onValueChanged: { Config.options.lock.blur.extraZoom = value / 100 }
                    }
                }
            }
        }
        Rectangle {
            id: frame
            parent: previewSlot
            objectName: "accessPreviewFrame"
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: page.stickyCompact ? Math.min(parent.width, Math.max(100, (page.stickyPreviewHeight-10)*16/9)) : parent.width
            height: implicitHeight
            radius: 12
            // A slim, opaque bezel encloses the live preview without wrapping
            // its wallpaper blur/animated gear in another RHI layer or mask.
            // Every rectangular viewport corner lies inside the rounded bezel.
            readonly property int inset: Math.ceil(radius * (1 - Math.SQRT1_2)) + 1
            readonly property real previewWidth: Math.max(1, width - 2 * inset)
            implicitHeight: Math.round(previewWidth * 9/16) + 2 * inset
            color: "#08080a"
            border.width: 1
            border.color: "#414145"
            clip: true
            NumberAnimation { id: entrance; target: frame; property: "opacity"; from: 0.25; to: 1; duration: 310; easing.type: Easing.OutQuart }
            Item {
                id: previewStage
                objectName: "accessPreviewStage"
                x: frame.inset; y: frame.inset
                width: 1920; height: 1080; scale: frame.previewWidth/1920; transformOrigin: Item.TopLeft
                // The wallpaper may zoom. Keep its scissored pixels inside
                // the inset without even a temporary offscreen render target.
                clip: true
                Keys.onPressed: event => {
                    // Preview has no password field: only synthetic amounts.
                    if (event.key === Qt.Key_Backspace) sample.count = Math.max(0,sample.count-1)
                    else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Escape) sample.count = 0
                    else if (event.key >= 0x20 && event.key < 0x01000000
                            && !(event.modifiers & (Qt.ControlModifier|Qt.AltModifier|Qt.MetaModifier)))
                        sample.count = Math.min(64,sample.count+1)
                    else return
                    sampleReset.restart()
                    event.accepted = true
                }
                Image {
                    id: previewWallpaper
                    objectName: "accessPreviewWallpaper"
                    anchors.fill: parent; fillMode: Image.PreserveAspectCrop
                    source: page.previewRetained && page.still ? Qt.resolvedUrl(page.still) : ""
                    asynchronous: true; sourceSize.width: 1300
                    readonly property bool blurEnabled: page.lockTab ? Config.options.lock.blur.enable : page.loginBlurEnabled
                    readonly property real blurZoom: page.lockTab ? Config.options.lock.blur.extraZoom : page.loginBlurZoom / 100
                    readonly property real blurRadius: Math.min(42, (page.lockTab ? Config.options.lock.blur.radius : page.loginBlurRadius) * .18)
                    readonly property int blurSamples: Math.max(1, Math.min(200, page.lockTab ? Config.options.lock.blur.size : page.loginBlurSamples))
                    scale: blurEnabled ? blurZoom : 1
                    layer.enabled: blurEnabled && blurSamples > 1 && GraphicsInfo.api !== GraphicsInfo.Software
                    layer.effect: GaussianBlur { radius: previewWallpaper.blurRadius; samples: Math.max(2, previewWallpaper.blurSamples) }
                }
                AccessFace {
                    id: sample
                    anchors.fill: parent
                    accent: page.lockTab || page.autoAccent ? palette.accent : page.accent
                    avatarPath: Qt.resolvedUrl(page.photo)
                    equipmentPath: Qt.resolvedUrl(Quickshell.shellPath("assets/icons/equipment.png"))
                    usePhoto: page.lockTab ? Config.options.lock.showPhoto : page.usePhoto
                    heading: page.lockTab ? "" : "‹   ESC"
                    languageCode: Translation.languageCode
                    reservePlayerSpace: previewPlayer.visible
                    clockPlate: page.lockTab ? Config.options.lock.clockPlate : page.loginClockPlate
                    spinTime: page.lockTab ? Config.options.lock.gearTime : rotationTime.value
                    shapes: !page.lockTab || Config.options.lock.materialShapeChars
                    username: SystemInfo.username
                    Timer { running: page.visible; interval: 10000; repeat: true; onTriggered: sample.currentTime = new Date() }
                }
                LockMediaCard {
                    id: previewPlayer
                    visible: page.lockTab && Config.options.lock.showMpv
                        && !!MediaSelection.chooseLocalPlayer(MprisController.activePlayer, MprisController.players, true)
                    opacity: Math.min(1, sample.splitProgress * 2)
                    languageCode: Translation.languageCode
                    accent: sample.accent
                    width: implicitWidth; height: implicitHeight
                    x: parent.width*.725-width/2; y: (parent.height-height)/2
                    identity: Translation.tr("Preview")
                    title: "Night Drive"
                    artist: "Midnight Radio"
                    playing: true
                    timelineKnown: true
                    position: 72
                    duration: 192
                    canSeek: true
                    artUrl: Qt.resolvedUrl("../../lock/media-preview-cover.svg").toString()
                    canPrevious: true; canToggle: true; canNext: true
                }
                SessionBar { showSession: !page.lockTab; sessionName: Translation.tr("Session"); wallpaperSource: page.previewRetained && page.still ? Qt.resolvedUrl(page.still) : ""; accent: sample.accent; languageCode: Translation.languageCode; layoutCode: ((WM.compositor === "niri" ? NiriXkb.currentLayoutCode : HyprlandXkb.currentLayoutCode) || "US").toUpperCase() }
                MouseArea { anchors.fill: parent; onClicked: mouse => {
                        previewStage.forceActiveFocus()
                        if (sample.containsAvatar(mouse.x, mouse.y)) return
                        sample.count = Math.min(64,sample.count+1); sampleReset.restart()
                    }
                    Timer { id: sampleReset; interval: 4500; onTriggered: sample.count = 0 } }
            }
        }
    }
}
