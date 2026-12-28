// Config created by Keyitdev https://github.com/Keyitdev/sddm-astronaut-theme
// Copyright (C) 2022-2025 Keyitdev
// Distributed under the GPLv3+ License
// Modified by 3d3f for the "ii-sddm-theme" project (2025)

import QtQml.Models
import QtQuick
import QtQuick.Controls
import QtCore as Core
import QtQuick.Effects
import QtQuick.Layouts
import QtMultimedia
import Qt5Compat.GraphicalEffects
import "Components"
import "Components/Commons"
import SddmComponents
import "AccessStrings.js" as AccessStrings

Item {
    id: root
    width: 1920
    height: 1080
    focus: true
    // Scale by the greeter's actual logical viewport, not by an assumed
    // 1920x1080 framebuffer. Qt takes care of the device-pixel ratio.
    readonly property real controlScale: Math.min(1.8, Math.max(0.85, Math.min(width / 1920, height / 1080)))
    function dp(value) { return Math.max(1, Math.round(value * controlScale)) }

    Core.Settings {
        id: loginOptions
        location: Qt.resolvedUrl("Login.ini")
        property int photo: 0
        property int background: 0
        property int video: 1
        property int spin: 285
        property int clockPlate: 2
        property int follow: 0
        property int autoAccent: 1
        property int idle: 30
        property int blurEnabled: 0
        property int blurSamples: 20
        property int blurZoom: 110
        property int blurRadius: 100
        property string accent: "#ff8457"
        property string language: ""
    }
    // Shell-selected UI language, independent of OS/PAM and keyboard layout.
    Core.Settings {
        id: localeOptions
        location: "file:///var/lib/zzz-end4/ui-locale-1001/locale.ini"
        property string language: ""
    }
    readonly property string languageCode: localeOptions.language || loginOptions.language || Qt.locale().name
    readonly property var accessLabels: AccessStrings.labels(languageCode)
    readonly property bool playIntro: loginOptions.video === 1
    readonly property bool usePhoto: loginOptions.photo === 1
    readonly property bool customBackground: loginOptions.background === 1
    readonly property int spinTime: loginOptions.spin
    readonly property bool follow: loginOptions.follow === 1
    Core.Settings {
        id: last
        location: "file:///var/lib/zzz-end4/1001/session.ini"
        property string accent: "#ff8457"
    }
    readonly property int idleTime: loginOptions.idle
    readonly property bool wallpaperBlurEnabled: loginOptions.blurEnabled === 1
    readonly property int wallpaperBlurSamples: Math.max(1, Math.min(200, loginOptions.blurSamples))
    readonly property real wallpaperBlurZoom: Math.max(1, Math.min(150, loginOptions.blurZoom)) / 100
    readonly property real wallpaperBlurRadius: Math.max(0, Math.min(42, loginOptions.blurRadius * 0.18))
    property bool introScreen: true
    property bool tvTransition: false
    property bool userMenuOpen: false
    property bool wmMenuOpen: false

    readonly property string introVideoPath: "Assets/videos/Lock Screen ZZZ.mp4"
    readonly property string equipmentPath: "Assets/icons/equipment.png"
    readonly property string lockWallpaperPath: follow ? "file:///var/lib/zzz-end4/1001/wall.png" : customBackground ? "Backgrounds/login-wall.png" : config.Background || config.background || "Backgrounds/background.png"

    property int currentUserIndex: (typeof userModel !== "undefined" && userModel.lastIndex >= 0) ? userModel.lastIndex : 0
    property int currentSessionIndex: (typeof sessionModel !== "undefined" && sessionModel.lastIndex >= 0) ? sessionModel.lastIndex : 0
    property int sessionRevision: 0

    function sessionCount() {
        // Reading the revision keeps bindings fresh when SDDM resets its
        // QAbstractListModel after a .desktop file changes.
        const revision = root.sessionRevision
        return typeof sessionModel !== "undefined" ? sessionModel.rowCount() : 0
    }

    function refreshSessions() {
        root.sessionRevision += 1
        const count = root.sessionCount()
        if (count === 0) root.currentSessionIndex = 0
        else if (root.currentSessionIndex >= count || root.currentSessionIndex < 0)
            root.currentSessionIndex = Math.max(0, Math.min(count - 1, sessionModel.lastIndex))
    }
    property date currentTime: new Date()
    property alias password: passwordBox

    Connections {
        target: userModel
        ignoreUnknownSignals: true
        function onLastIndexChanged() {
            if (userModel.lastIndex >= 0)
                root.currentUserIndex = userModel.lastIndex
        }
    }
    Connections {
        target: sessionModel
        ignoreUnknownSignals: true
        function onLastIndexChanged() {
            if (sessionModel.lastIndex >= 0)
                root.currentSessionIndex = sessionModel.lastIndex
        }
        function onModelReset() { root.refreshSessions() }
        function onDataChanged() { root.refreshSessions() }
        function onRowsInserted() { root.refreshSessions() }
        function onRowsRemoved() { root.refreshSessions() }
    }

    function getCurrentUserName() {
        if (typeof userModel !== "undefined" && userModel.rowCount() > 0
            && root.currentUserIndex >= 0 && root.currentUserIndex < userModel.rowCount()) {
            var idx = userModel.index(root.currentUserIndex, 0)
            var name = userModel.data(idx, Qt.DisplayRole)
            if (!name || name === "")
                name = userModel.data(idx, Qt.UserRole + 1)
            if (name && name !== "")
                return name
        }
        if (typeof userModel !== "undefined" && userModel.lastUser)
            return userModel.lastUser
        return root.accessLabels.user
    }

    function getCurrentSessionName() {
        if (root.currentSessionIndex >= 0 && root.currentSessionIndex < root.sessionCount()) {
            const idx = sessionModel.index(root.currentSessionIndex, 0)
            // SDDM SessionModel::DirectoryRole is UserRole+1. NameRole
            // (the localized .desktop display name) is UserRole+4.
            const name = sessionModel.data(idx, Qt.UserRole + 4)
            if (typeof name === "string" && name.trim() !== "")
                return name
        }
        return root.accessLabels.session
    }

    function getLoginUsername() {
        if (typeof userModel !== "undefined" && userModel.rowCount() > 0
            && root.currentUserIndex >= 0 && root.currentUserIndex < userModel.rowCount()) {
            var idx = userModel.index(root.currentUserIndex, 0)
            var name = userModel.data(idx, Qt.UserRole + 1)
            if (name && name !== "")
                return name
            name = userModel.data(idx, Qt.DisplayRole)
            if (name && name !== "")
                return name
        }
        if (typeof userModel !== "undefined" && userModel.lastUser)
            return userModel.lastUser
        return ""
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.currentTime = new Date()
    }

    Timer {
        id: inactivityTimer
        interval: root.idleTime * 1000
        running: !root.introScreen && !root.tvTransition
        repeat: false
        onTriggered: root.exitTvScreen()
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            passwordBox.text = ""
            root.failed = true

            inactivityTimer.restart()
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        onClicked: {
            inactivityTimer.restart()
            if (root.introScreen) {
                if (root.wmMenuOpen || root.userMenuOpen) {
                    root.wmMenuOpen = false
                    root.userMenuOpen = false
                    return
                }
                root.startTvScreen()
            } else {
                if (root.wmMenuOpen) { root.wmMenuOpen = false; return }
                passwordBox.forceActiveFocus()
                Qt.inputMethod.hide()
            }
        }
    }

    Component.onCompleted: {
        root.forceActiveFocus()
        if (typeof userModel !== "undefined" && userModel.lastIndex >= 0)
            root.currentUserIndex = userModel.lastIndex
        if (typeof sessionModel !== "undefined" && sessionModel.lastIndex >= 0)
            root.currentSessionIndex = sessionModel.lastIndex
    }

    Keys.onPressed: function (event) {
        inactivityTimer.restart()
        if (root.wmMenuOpen) {
            if (event.key === Qt.Key_Escape) {
                root.wmMenuOpen = false
                event.accepted = true
                return
            }
        }
        if (root.userMenuOpen) {
            if (event.key === Qt.Key_Escape) {
                root.userMenuOpen = false
                event.accepted = true
                return
            }
        }
        if (root.introScreen) {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                root.startTvScreen()
                event.accepted = true
            }
            return
        }
        if (event.key === Qt.Key_Escape) {
            if (passwordBox.length > 0)
                passwordBox.text = ""
            else
                root.exitTvScreen()
            event.accepted = true
            return
        }
        if (!passwordBox.activeFocus) {
            passwordBox.forceActiveFocus()
            Qt.inputMethod.hide()
        }
    }

    function startTvScreen() {
        if (!root.introScreen || root.tvTransition)
            return
        root.userMenuOpen = false
        root.wmMenuOpen = false
        root.tvTransition = true
        root.failed = false
        root.introScreen = false
        passwordBox.forceActiveFocus()
        inactivityTimer.restart()
        tvEnterAnimation.start()
    }

    function exitTvScreen() {
        if (root.introScreen || root.tvTransition)
            return
        root.userMenuOpen = false
        root.wmMenuOpen = false
        root.tvTransition = true
        passwordBox.text = ""
        root.leaving = true
        root.forceActiveFocus()
        inactivityTimer.stop()
        tvExitAnimation.start()
    }

    // =========================================================
    // SYSTEM BUTTONS (модуль SystemButtons — слева снизу, intro)
    // =========================================================
    SessionBar {
        id: sessionBar
        objectName: "sddmSessionBar"
        z: 100
        wallpaperSource: Qt.resolvedUrl(root.lockWallpaperPath)
        accent: root.accent
        languageCode: root.languageCode
        intro: root.showIntro
        uiScale: root.controlScale
        showLanguage: !intro
        showSession: true
        sessionName: root.getCurrentSessionName()
        sessionOpen: root.wmMenuOpen
        sessionEnabled: !root.tvTransition && root.sessionCount() > 0
        onChooseSession: {
            inactivityTimer.restart()
            root.wmMenuOpen = !root.wmMenuOpen
            root.userMenuOpen = false
        }
        powerVisible: config.HideSystemButtons != "true"
        canShutdown: sddm.canPowerOff
        canRestart: sddm.canReboot
        onShutdown: sddm.powerOff()
        onRestart: sddm.reboot()
        layoutCode: {
            if (typeof keyboard === "undefined" || !keyboard.layouts?.length) return "US"
            const layout = keyboard.layouts[keyboard.currentLayout]
            return (layout?.shortName || layout?.name || "US").toUpperCase().slice(0, 3)
        }
        onChangeLayout: {
            inactivityTimer.restart()
            if (typeof keyboard !== "undefined" && keyboard.layouts?.length)
                keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
            passwordBox.forceActiveFocus()
        }
    }

    Item {
        id: lockVideoBackground
        anchors.fill: parent
        z: -100
        visible: opacity > 0
        opacity: root.showIntro ? 1 : 0


        Rectangle { anchors.fill: parent; color: "#0c0c0d" }
        Image {
            anchors.fill: parent
            source: Qt.resolvedUrl(root.lockWallpaperPath)
            onStatusChanged: if (status === Image.Error && root.follow) source = Qt.resolvedUrl("Backgrounds/laying.png")
            fillMode: Image.PreserveAspectCrop
            opacity: 0.75
        }
        // Software scene graphs cannot present Qt Multimedia video textures.
        AnimatedImage {
            id: softwareIntro
            anchors.fill: parent
            visible: root.playIntro && root.showIntro && (!lockVideoPlayer.supported || lockVideoPlayer.error !== MediaPlayer.NoError)
            source: visible ? Qt.resolvedUrl("zzz-intro.webp") : ""
            playing: visible
            cache: false
            fillMode: Image.PreserveAspectCrop
        }
        MediaPlayer {
            id: lockVideoPlayer
            readonly property bool supported: root.GraphicsInfo.api !== GraphicsInfo.Software && root.GraphicsInfo.api !== GraphicsInfo.Unknown
            source: supported && root.playIntro ? Qt.resolvedUrl(root.introVideoPath) : ""
            videoOutput: lockVideoOutput
            loops: MediaPlayer.Infinite
            readonly property bool requested: supported && root.playIntro && root.showIntro
            onRequestedChanged: {
                if (requested) play()
                else pause()
            }
            onMediaStatusChanged: {
                if (requested && mediaStatus === MediaPlayer.LoadedMedia) play()
            }
        }
        VideoOutput {
            id: lockVideoOutput
            visible: lockVideoPlayer.supported && root.playIntro && lockVideoPlayer.hasVideo && lockVideoPlayer.error === MediaPlayer.NoError
            anchors.fill: parent
            fillMode: VideoOutput.PreserveAspectCrop
        }
    }

    // =========================================================
    // INTRO UI
    // =========================================================
    Item {
        id: introScreenLayer
        anchors.fill: parent
        z: 20
        visible: opacity > 0
        opacity: root.showIntro ? 1 : 0


        Text {
            objectName: "sddmTapToPlay"
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: usernameContainer.top
                bottomMargin: root.dp(34)
            }
            width: Math.min(implicitWidth, Math.max(0, parent.width - root.dp(24)))
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            visible: !root.userMenuOpen
            text: root.accessLabels.tap
            color: "#EEEEEE"
            font { family: "Sans"; pixelSize: root.dp(34); weight: Font.Black; italic: true }
            style: Text.Outline
            styleColor: "#B0000000"
            SequentialAnimation on opacity {
                loops: Animation.Infinite
                NumberAnimation { to: 0.25; duration: 700; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
            }
        }

        Item {
            id: usernameContainer
            objectName: "sddmUserSelector"
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: sessionBar.height + root.dp(22)
            }
            width: Math.min(parent.width - root.dp(24), Math.max(root.dp(144), usernameLabel.implicitWidth + root.dp(96)))
            height: Math.max(root.dp(48), usernameRow.implicitHeight + root.dp(20))

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    inactivityTimer.restart()
                    root.userMenuOpen = !root.userMenuOpen
                    root.wmMenuOpen = false
                }
            }
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: "#18000000"
                border { width: 1; color: "#35FFFFFF" }
            }
            Row {
                id: usernameRow
                anchors.centerIn: parent
                spacing: root.dp(10)
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "account_circle"
                    font { family: "Material Symbols Rounded"; pixelSize: root.dp(24) }
                    color: "#E8E8E8"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    id: usernameLabel
                    text: root.getCurrentUserName()
                    width: Math.min(implicitWidth, Math.max(root.dp(20), usernameContainer.width - root.dp(96)))
                    elide: Text.ElideRight
                    color: "#E8E8E8"
                    font { family: "Sans"; pixelSize: root.dp(20); weight: Font.Medium }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.userMenuOpen ? "▲" : "▼"
                    font.pixelSize: root.dp(13)
                    color: "#BFC4C8"
                }
            }
        }

        Item {
            id: userMenu
            objectName: "sddmUserMenu"
            visible: root.userMenuOpen
            width: Math.min(root.dp(300), parent.width - root.dp(24))
            height: Math.max(0, Math.min(root.dp(300), root.dp(50) * userModel.rowCount() + root.dp(16), usernameContainer.y - root.dp(22)))
            anchors {
                horizontalCenter: usernameContainer.horizontalCenter
                bottom: usernameContainer.top
                bottomMargin: root.dp(10)
            }
            z: 50
            opacity: root.userMenuOpen ? 1 : 0
            scale: root.userMenuOpen ? 1 : 0.94
            Behavior on opacity { NumberAnimation { duration: 150 } }
            Behavior on scale {
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }
            Rectangle {
                anchors.fill: parent
                radius: root.dp(14)
                color: "#E61A1C20"
                border { width: 1; color: "#45FFFFFF" }
                ListView {
                    id: userList
                    anchors.fill: parent
                    anchors.margins: root.dp(8)
                    clip: true
                    spacing: root.dp(2)
                    model: userModel
                    currentIndex: root.currentUserIndex
                    delegate: Item {
                            objectName: "sddmUserChoice" + index
                            width: userList.width
                            height: root.dp(48)
                            Rectangle {
                                anchors.fill: parent
                                radius: root.dp(9)
                                color: userMa.containsMouse ? "#30FFFFFF" : index === root.currentUserIndex ? "#16ffffff" : "transparent"
                                MouseArea {
                                    id: userMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.currentUserIndex = index
                                        root.userMenuOpen = false
                                        inactivityTimer.restart()
                                    }
                                }
                                Row {
                                    anchors {
                                        left: parent.left
                                        leftMargin: root.dp(12)
                                        verticalCenter: parent.verticalCenter
                                    }
                                    spacing: root.dp(10)
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "account_circle"
                                        font { family: "Material Symbols Rounded"; pixelSize: root.dp(20) }
                                        color: "#E8E8E8"
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: (model.realName && model.realName !== "")
                                            ? model.realName
                                            : model.name
                                        color: "#E5E5E5"
                                        font.pixelSize: root.dp(15)
                                        width: Math.max(root.dp(20), userList.width - root.dp(56))
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                }
            }
        }
    }

    Item {
        id: wmMenu
        objectName: "sddmSessionMenu"
        visible: root.wmMenuOpen && !root.tvTransition
        anchors.right: parent.right
        anchors.rightMargin: sessionBar.edgeMargin
        anchors.bottom: sessionBar.top
        anchors.bottomMargin: root.dp(10)
        width: Math.min(root.dp(350), parent.width - 2 * sessionBar.edgeMargin)
        height: Math.max(0, Math.min(root.dp(280), root.dp(46) * root.sessionCount() + root.dp(16), sessionBar.y - root.dp(22)))
        z: 110
        Rectangle {
            anchors.fill: parent
            radius: root.dp(14)
            color: "#f21a1c20"
            border { width: 1; color: "#45ffffff" }
        }
        ListView {
            id: sessionList
            anchors.fill: parent
            anchors.margins: root.dp(8)
            clip: true
            spacing: root.dp(2)
            model: sessionModel
            currentIndex: root.currentSessionIndex
            delegate: Item {
                objectName: "sddmSessionChoice" + index
                width: sessionList.width
                height: root.dp(44)
                Rectangle {
                    anchors.fill: parent
                    radius: root.dp(9)
                    color: sessionMa.containsMouse ? "#30ffffff" : index === root.currentSessionIndex ? "#16ffffff" : "transparent"
                }
                MouseArea {
                    id: sessionMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.currentSessionIndex = index
                        root.wmMenuOpen = false
                        inactivityTimer.restart()
                        if (!root.introScreen) passwordBox.forceActiveFocus()
                    }
                }
                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: root.dp(12)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: root.dp(10)
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: index === root.currentSessionIndex ? "●" : "○"
                        font.pixelSize: root.dp(15)
                        color: index === root.currentSessionIndex ? root.accent : "#e5e5e5"
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        id: sessionNameLabel
                        objectName: "sddmSessionChoiceLabel" + index
                        text: model.name
                        color: "#e5e5e5"
                        font.pixelSize: root.dp(15)
                        width: Math.max(root.dp(20), sessionList.width - root.dp(48))
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        ToolTip.visible: sessionMa.containsMouse && truncated
                        ToolTip.text: text
                        ToolTip.delay: 450
                    }
                }
            }
        }
    }

    // =========================================================
    // The six sockets are positioned relative to the original 852 × 780 artwork.
    readonly property color accent: follow && loginOptions.autoAccent ? last.accent : loginOptions.accent
    property real reveal: 0
    property bool leaving: false
    property bool failed: false
    readonly property bool showIntro: introScreen || (tvTransition && reveal < 0.5)

    Item {
        id: tvScreen
        anchors.fill: parent
        z: 30
        visible: !root.showIntro
        readonly property real unit: Math.min(width / 1920, height / 1080)
        readonly property real settle: Math.min(1, Math.max(0, (root.reveal - 0.46) / 0.54))

        Rectangle { anchors.fill: parent; color: "#101012" }
        Image {
            objectName: "sddmLoginWallpaper"
            anchors.fill: parent
            source: Qt.resolvedUrl(root.lockWallpaperPath)
            onStatusChanged: if (status === Image.Error && root.follow) source = Qt.resolvedUrl("Backgrounds/laying.png")
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            scale: (1 + (1 - tvScreen.settle) * 0.065) * (root.wallpaperBlurEnabled ? root.wallpaperBlurZoom : 1)
            // Same wallpaper-only blur as Lock Screen. Intro video and login
            // controls are never blurred. A software-only backend keeps the
            // still image visible instead of attempting an unsupported shader.
            layer.enabled: root.wallpaperBlurEnabled && root.wallpaperBlurSamples > 1 && !root.showIntro && GraphicsInfo.api !== GraphicsInfo.Software
            layer.effect: GaussianBlur {
                radius: root.wallpaperBlurRadius
                samples: Math.max(2, root.wallpaperBlurSamples)
            }
        }
        TextInput {
            id: passwordBox
            anchors.fill: parent
            readOnly: root.leaving
            selectByMouse: false
            opacity: 0
            color: "transparent"
            selectionColor: "transparent"
            cursorVisible: false
            echoMode: TextInput.Password
            focus: true
            enabled: !root.leaving && !root.introScreen
            inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoAutoUppercase
                              | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
            TapHandler {
                onTapped: if (root.wmMenuOpen) root.wmMenuOpen = false
            }
            onActiveFocusChanged: {
                if (activeFocus)
                    Qt.inputMethod.hide()
            }
            onTextChanged: {
                root.failed = false
                inactivityTimer.restart()

            }
            onAccepted: {
                if (root.leaving || root.introScreen) return
                var user = root.getLoginUsername()
                sddm.login(user, passwordBox.text, root.currentSessionIndex)
            }
        }


        AccessFace {
            anchors.fill: parent
            anchors.bottomMargin: Math.max(0, sessionBar.height - parent.height * .08)
            count: passwordBox.length
            accent: root.accent
            spinTime: root.spinTime
            clockPlate: loginOptions.clockPlate
            settle: tvScreen.settle
            leaving: root.leaving
            failed: root.failed
            usePhoto: root.usePhoto
            username: root.getCurrentUserName()
            currentTime: root.currentTime
            languageCode: root.languageCode
            avatarPath: root.usePhoto ? Qt.resolvedUrl("Assets/icons/avatar.png") : ""
            equipmentPath: Qt.resolvedUrl(root.equipmentPath)
            onBack: root.exitTvScreen()
            onSubmit: {
                passwordBox.forceActiveFocus()
                if (passwordBox.length > 0) passwordBox.accepted()
            }
        }
    }

    // Skewed shutter masks the swap at 50% in both directions.
    Item {
        anchors.fill: parent
        visible: root.tvTransition
        clip: true
        z: 200
        Rectangle {
            width: parent.width + parent.height * 0.55
            height: parent.height * 2
            y: -parent.height / 2
            x: (parent.width - width) / 2 + (root.reveal - 0.5) * (parent.width + width + parent.height * 0.45)
            rotation: -15
            color: "#101012"
            Rectangle { width: 24; height: parent.height; color: root.accent }
            Rectangle { x: 35; width: 5; height: parent.height; color: root.accent }
            Rectangle { anchors.right: parent.right; width: 12; height: parent.height; color: root.accent }
        }
    }
    NumberAnimation {
        id: tvEnterAnimation
        target: root; property: "reveal"
        from: 0; to: 1; duration: 610; easing.type: Easing.InOutCubic
        onFinished: {
            root.tvTransition = false
            passwordBox.forceActiveFocus()
            Qt.inputMethod.hide()
        }
    }
    NumberAnimation {
        id: tvExitAnimation
        target: root; property: "reveal"
        from: 1; to: 0; duration: 440; easing.type: Easing.InOutCubic
        onFinished: {
            root.introScreen = true
            root.tvTransition = false
            root.leaving = false
            root.forceActiveFocus()
        }
    }
}
