pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import QtMultimedia

import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Services.Mpris
import Quickshell.Services.SystemTray
import Quickshell.Hyprland

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.panels.lock
import qs.modules.ii.bar as Bar
import "AccessStrings.js" as AccessStrings
import "MediaSelection.js" as MediaSelection

MouseArea {
    id: root

    required property LockContext context

    property bool active: false
    property bool ctrlHeld: false

    readonly property bool requirePasswordToPower: Config.options.lock.security.requirePasswordToPower
    readonly property bool showInputField: root.context.currentText.length > 0
    readonly property string equipmentPath: "../../../assets/icons/equipment.png"
    readonly property string lockWallpaperPath: {
        const lockWall = Config?.options?.background?.lockWall ?? ""

        if (lockWall.length > 0) return lockWall

        // Mirror Background.effectiveWallpaperPath so an animated/video
        // wallpaper set via the selector is actually found here too.
        return Wallpapers?.confirmedPath
            || Config?.options?.background?.wallpaperPath
            || Config?.options?.background?.path
            || Config?.options?.background?.image
            || Wallpapers?.current
            || Wallpapers?.currentPath
            || Wallpapers?.wallpaperPath
            || Wallpapers?.actualCurrent
            || ""
    }

    // Normalize a wallpaper path to a file:// URL (handles both plain
    // absolute paths and already-prefixed URLs).
    function wallpaperUrl(p) {
        if (!p) return ""
        return p.startsWith("file://") ? p : ("file://" + p)
    }

    readonly property bool lockIsGif: {
        const p = root.lockWallpaperPath || ""
        const ext = p.split('.').pop().toLowerCase()
        return ext === "gif"
    }

    readonly property bool lockIsVideo: {
        const p = root.lockWallpaperPath || ""
        const ext = p.split('.').pop().toLowerCase()
        return ["mp4", "webm", "mkv", "mov", "avi"].includes(ext)
    }

    readonly property MprisPlayer activePlayer: {
        const preferred = Config.options.bar.media.preferredPlayer.trim().toLowerCase()

        if (preferred.length === 0) return MprisController.activePlayer

        for (const player of MprisController.players) {
            if ((player.identity ?? "").toLowerCase().includes(preferred)
                || (player.desktopEntry ?? "").toLowerCase().includes(preferred)) {
                return player
            }
        }

        return MprisController.activePlayer
    }

    readonly property string artUrl: activePlayer?.trackArtUrl ?? ""

    property date currentTime: new Date()
    property real toolbarScale: 1
    property real toolbarOpacity: 1

    // ------------------------------------------------------------
    // BACKGROUND
    // ------------------------------------------------------------

    Rectangle {
        anchors.fill: parent
        color: "black"
        z: -101
    }

    // ------------------------------------------------------------
    // KEYBOARD (SYSTEM RESET WITHOUT BREAKING SECONDARY LAYOUTS)
    // ------------------------------------------------------------

    Process {
        id: keyboardLayoutProcess
        command: [ "bash", "-c", "hyprctl switchxkblayout all 0 >/dev/null 2>&1" ]
    }

    function resetLayoutIndex() {
        keyboardLayoutProcess.running = true
    }

    Process {
        id: keyboardCycleProcess
        command: [ "bash", "-c", "" ]
    }

    function cycleLayout() {
        keyboardCycleProcess.command = [ "bash", "-c", WM.compositor === "niri"
            ? "niri msg action switch-layout >/dev/null 2>&1"
            : "hyprctl switchxkblayout all next >/dev/null 2>&1" ]
        keyboardCycleProcess.running = true
    }

    // ------------------------------------------------------------
    // FOCUS
    // ------------------------------------------------------------

    function forceFieldFocus() {
        passwordBox.forceActiveFocus()
    }

    // ------------------------------------------------------------
    // POWER ACTION
    // ------------------------------------------------------------

    function guardedPowerAction(action) {
        if (!root.requirePasswordToPower) {
            root.context.unlocked(action)
            return
        }
        if (root.context.targetAction === action) root.context.resetTargetAction()
        else root.context.targetAction = action
        forceFieldFocus()
    }

    // ------------------------------------------------------------
    // CONTEXT CONNECTION
    // ------------------------------------------------------------

    Connections {
        target: context
        function onShouldReFocus() {
            root.forceFieldFocus()
        }
    }

    // ------------------------------------------------------------
    // ROOT MOUSE AREA
    // ------------------------------------------------------------

    hoverEnabled: true
    cursorShape: root.intro ? Qt.PointingHandCursor : Qt.ArrowCursor
    acceptedButtons: Qt.LeftButton
    focus: true
    Keys.forwardTo: [passwordBox]

    onClicked: {
        intro = false
        root.forceFieldFocus()
        Qt.inputMethod.hide()
        root.context.resetClearTimer()
    }

    // ------------------------------------------------------------
    // CLOCK
    // ------------------------------------------------------------

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            root.currentTime = new Date()
        }
    }

    // ------------------------------------------------------------
    // INITIALIZATION
    // ------------------------------------------------------------

    Component.onCompleted: {
        if (typeof usersProcess !== "undefined") usersProcess.running = true
        if (typeof wmListProcess !== "undefined") wmListProcess.running = true

        root.forceActiveFocus()
        root.forceFieldFocus()
        resetLayoutIndex()
        Qt.inputMethod.hide()
    }

    // ------------------------------------------------------------
    // KEYBOARD EVENTS (ROOT)
    // ------------------------------------------------------------

    Keys.onPressed: (event) => {
        root.context.resetClearTimer()

        if (event.key === Qt.Key_Control) {
            root.ctrlHeld = true
        }

        if (event.key === Qt.Key_Escape) {
            if (root.context.currentText.length > 0) {
                root.context.currentText = ""
                passwordBox.text = ""
            } else {
                root.context.resetTargetAction()
            }
            event.accepted = true
            return
        }

        if (!passwordBox.activeFocus) {
            passwordBox.forceActiveFocus()
            Qt.inputMethod.hide()
        }
    }

    Keys.onReleased: (event) => {
        if (event.key === Qt.Key_Control) {
            root.ctrlHeld = false
        }
    }

    // ============================================================

    property bool intro: Config.options.lock.videoIntro
    readonly property string sessionTheme: "file:///usr/share/sddm/themes/zzz-sddm-theme/"
    readonly property string still: lockIsVideo ? Config.options.background.thumbnailPath : lockWallpaperPath
    readonly property color accent: palette.accent
    WallpaperPalette {
        id: palette
        path: root.still
    }
    readonly property string languageCode: Translation.languageCode
    readonly property var accessLabels: AccessStrings.labels(languageCode)
    readonly property real accessUnit: Math.min(width/1920,height/1080)
    // SyncSound embeds mpv but publishes its own MPRIS service. Prefer the
    // currently playing direct SyncSound/mpv registration; never use its
    // playerctld copy or open media files. Keep the saved showMpv preference.
    // SyncSound can be different from the desktop's currently selected player.
    LyricsSession {
        id: independentLyrics
        player: root.lockMediaPlayer
        requested: mediaCard.visible && mediaCard.showLyrics
    }
    readonly property var lyricSource: independentLyrics
    readonly property MprisPlayer lockMediaPlayer: MediaSelection.chooseLocalPlayer(activePlayer,MprisController.players,Config.options.lock.showMpv)
    readonly property bool showPlayer: MediaSelection.hasTitle(activePlayer) && !MediaSelection.hasMpvIdentity(activePlayer)
        && (!lockMediaPlayer || !MediaSelection.hasSyncSoundIdentity(activePlayer))
        && Config.options.lock.showToolbars && Config.options.lock.showMedia

    Image {
        anchors.fill: parent
        source: root.wallpaperUrl(root.still)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        scale: Config.options.lock.blur.enable ? Config.options.lock.blur.extraZoom : 1
        layer.enabled: Config.options.lock.blur.enable && Config.options.lock.blur.size > 1 && !root.intro
        layer.effect: GaussianBlur {
            radius: Math.min(42, Config.options.lock.blur.radius * 0.18)
            samples: Math.max(2, Math.min(200, Config.options.lock.blur.size))
        }
    }
    AnimatedImage {
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        source: root.lockIsGif && Config.options.lock.animateWallpaper ? root.wallpaperUrl(root.lockWallpaperPath) : ""
        playing: visible
        visible: root.lockIsGif && Config.options.lock.animateWallpaper
    }
    Loader {
        anchors.fill: parent
        active: root.intro || (root.lockIsVideo && Config.options.lock.animateWallpaper)
        sourceComponent: VideoOutput {
            id: output
            fillMode: VideoOutput.PreserveAspectCrop
            MediaPlayer {
                source: root.intro ? root.sessionTheme + "Assets/videos/Lock Screen ZZZ.mp4" : root.wallpaperUrl(root.lockWallpaperPath)
                loops: MediaPlayer.Infinite
                videoOutput: output
                autoPlay: true
                onErrorOccurred: root.intro = false
            }
        }
    }
    Text {
        visible: root.intro
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: parent.height * 0.18
        text: root.accessLabels.tap
        color: "white"; style: Text.Outline; styleColor: "black"
        font { family: ZzzStyle.display; pixelSize: 32; weight: Font.Black; italic: true }
    }
    AccessFace {
        id: face
        anchors.fill: parent
        opacity: root.intro ? 0 : 1
        enabled: !root.intro
        Behavior on opacity { NumberAnimation { duration: 210 } }
        property bool entered: false
        Component.onCompleted: entered = true
        settle: !entered || root.intro ? 0 : 1
        Behavior on settle { NumberAnimation { duration: 370; easing.type: Easing.OutCubic } }
        count: root.context.currentText.length
        currentTime: root.currentTime
        accent: root.accent
        spinTime: Config.options.lock.gearTime
        shapes: Config.options.lock.materialShapeChars
        heading: ""
        languageCode: root.languageCode
        reservePlayerSpace: mediaCard.visible
        clockPlate: Config.options.lock.clockPlate
        failed: root.context.showFailure && GlobalStates.screenUnlockFailed
        username: Config.options.profile.displayName || SystemInfo.username
        equipmentPath: Qt.resolvedUrl(root.equipmentPath)
        avatarPath: Config.options.lock.avatarPath ? root.wallpaperUrl(Config.options.lock.avatarPath)
                                                   : root.sessionTheme + "Assets/icons/avatar.png"
        usePhoto: Config.options.lock.showPhoto
        prompt: root.context.targetAction === LockContext.ActionEnum.Poweroff ? root.accessLabels.confirmShutdown
            : root.context.targetAction === LockContext.ActionEnum.Reboot ? root.accessLabels.confirmRestart
            : root.context.scanningFinger && !root.showInputField ? Translation.tr("Fingerprint or password") : ""
        onBack: {
            root.context.resetTargetAction()
            root.forceFieldFocus()
        }
        onSubmit: {
            root.forceFieldFocus()
            if (passwordBox.length && !root.context.unlockInProgress) root.context.tryUnlock(root.ctrlHeld)
        }
    }

    LockMediaCard {
        id: mediaCard
        lyricStatus: root.lyricSource?.status ?? "not_found"
        lyricLines: root.lyricSource?.lines ?? []
        lyricIndex: root.lyricSource?.index ?? -1
        plainLyrics: root.lyricSource?.plainText ?? ""
        onLyricsToggled: {
            root.context.resetClearTimer(); root.forceFieldFocus()
        }
        visible: !root.intro && !!root.lockMediaPlayer
        opacity: Math.min(1, face.splitProgress * 2)
        languageCode: root.languageCode
        accent: root.accent
        unit: root.accessUnit
        width: Math.min(implicitWidth,root.width*.42)
        height: implicitHeight
        x: Math.round(root.width*.725-width/2)
        y: Math.round((root.height-height)/2)
        identity: root.lockMediaPlayer?.identity || (MediaSelection.isSyncSound(root.lockMediaPlayer) ? "SyncSound" : "mpv")
        title: root.lockMediaPlayer?.trackTitle || ""
        artist: root.lockMediaPlayer?.trackArtist || ""
        playing: root.lockMediaPlayer?.isPlaying ?? false
        canPrevious: !!root.lockMediaPlayer?.canControl && !!root.lockMediaPlayer?.canGoPrevious
        canToggle: !!root.lockMediaPlayer?.canControl && !!root.lockMediaPlayer?.canTogglePlaying
        canNext: !!root.lockMediaPlayer?.canControl && !!root.lockMediaPlayer?.canGoNext
        timelineKnown: !!root.lockMediaPlayer?.lengthSupported && !!root.lockMediaPlayer?.positionSupported
            && Number.isFinite(root.lockMediaPlayer.length) && root.lockMediaPlayer.length > 0
            && Number.isFinite(root.lockMediaPlayer.position) && root.lockMediaPlayer.position >= 0
        position: timelineKnown ? root.lockMediaPlayer.position : 0
        duration: timelineKnown ? root.lockMediaPlayer.length : 0
        canSeek: timelineKnown && !!root.lockMediaPlayer?.canControl && !!root.lockMediaPlayer?.canSeek
        artUrl: root.lockMediaPlayer?.trackArtUrl || ""
        Connections {
            target: root.lockMediaPlayer
            function onTrackChanged() { mediaCard.invalidateSeek() }
        }
        Connections {
            target: root
            function onLockMediaPlayerChanged() { mediaCard.invalidateSeek() }
        }
        Timer {
            running: mediaCard.visible && mediaCard.timelineKnown && mediaCard.playing
            interval: 500
            repeat: true
            onTriggered: root.lockMediaPlayer?.positionChanged()
        }
        onSeekRequested: seconds => {
            const player = root.lockMediaPlayer
            if (player && mediaCard.canSeek && player.canControl && player.canSeek && Number.isFinite(seconds))
                player.position = Math.max(0, Math.min(seconds, player.length))
            root.context.resetClearTimer(); root.forceFieldFocus()
        }

        onPrevious: {
            if (root.lockMediaPlayer?.canControl && root.lockMediaPlayer?.canGoPrevious) root.lockMediaPlayer.previous()
            root.context.resetClearTimer(); root.forceFieldFocus()
        }
        onToggle: {
            if (root.lockMediaPlayer?.canControl && root.lockMediaPlayer?.canTogglePlaying) root.lockMediaPlayer.togglePlaying()
            root.context.resetClearTimer(); root.forceFieldFocus()
        }
        onNext: {
            if (root.lockMediaPlayer?.canControl && root.lockMediaPlayer?.canGoNext) root.lockMediaPlayer.next()
            root.context.resetClearTimer(); root.forceFieldFocus()
        }
    }
    Rectangle {
        anchors.right: parent.right; anchors.rightMargin: 30
        anchors.bottom: footer.top; anchors.bottomMargin: 22
        visible: !root.intro && (root.showPlayer || Config.options.lock.showWidgets)
        width: Math.min(450, parent.width * 0.4); height: statusLine.implicitHeight + 28
        color: "#ec101013"; radius: 19; border.color: "#505050"
        Column {
            id: statusLine
            width: parent.width - 36; anchors.centerIn: parent; spacing: 5
            Text {
                visible: Config.options.lock.showWidgets
                text: root.currentTime.toLocaleDateString(Qt.locale(root.languageCode), /^(en[_-]US|C)$/.test(root.languageCode) ? "dddd, MMMM d" : "dddd, d MMMM") + (Battery.available ? "   •   " + Math.round(Battery.percentage * 100) + "%" : "")
                color: "#f6f5ee"; font { family: ZzzStyle.body; pixelSize: 17; weight: Font.Black }
            }
            Text {
                visible: root.showPlayer
                width: parent.width; elide: Text.ElideRight
                text: (root.activePlayer?.identity || "") + "   /   " + (root.activePlayer?.trackTitle || "")
                textFormat: Text.PlainText
                color: root.accent; font { family: ZzzStyle.body; pixelSize: 18; weight: Font.Black; italic: true }
            }
        }
    }
    SessionBar {
        id: footer
        wallpaperSource: root.wallpaperUrl(root.still)
        accent: root.accent
        languageCode: root.languageCode
        intro: root.intro
        layoutCode: ((WM.compositor === "niri" ? NiriXkb.currentLayoutCode : HyprlandXkb.currentLayoutCode) || "US").toUpperCase()
        onChangeLayout: { root.context.resetClearTimer(); root.cycleLayout(); root.forceFieldFocus() }
        onShutdown: { root.intro = false; root.guardedPowerAction(LockContext.ActionEnum.Poweroff) }
        onRestart: { root.intro = false; root.guardedPowerAction(LockContext.ActionEnum.Reboot) }
    }
        ToolbarTextField {
            id: passwordBox

            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: 1
            opacity: 0

            color: "transparent"
            selectedTextColor: "transparent"
            selectionColor: "transparent"
            background: Item {}
            cursorVisible: false

            enabled: !root.context.unlockInProgress
            echoMode: TextInput.Password

            inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
            focus: true

            onTextChanged: {
                if (text.length) root.intro = false
                if (root.context.currentText !== text) {
                    root.context.currentText = text
                }
            }

            onAccepted: {
                if (root.intro) { root.intro = false; return }
                root.context.tryUnlock(root.ctrlHeld)
            }

            onActiveFocusChanged: {
                if (activeFocus) Qt.inputMethod.hide()
            }

            Connections {
                target: root.context
                function onCurrentTextChanged() {
                    if (passwordBox.text !== root.context.currentText) {
                        passwordBox.text = root.context.currentText
                    }
                }
            }

            Keys.onPressed: (event) => {
                root.context.resetClearTimer()
                if (root.intro) {
                    root.intro = false
                    if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
                        event.accepted = true
                        return
                    }
                }
                
                if (event.key === Qt.Key_Escape) {
                    if (passwordBox.text.length > 0) {
                        passwordBox.text = ""
                        root.context.currentText = ""
                    } else {
                        root.context.resetTargetAction()
                    }
                    event.accepted = true
                }
            }

        }
}
