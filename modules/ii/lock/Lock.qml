pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.panels.lock
import QtQuick
import Quickshell
import Quickshell.Io

LockScreen {
    id: root

    readonly property string sessionWall: Config.ready ? Config.options.background.wallpaperPath : ""
    WallpaperPalette { id: sessionPalette; path: root.sessionWall }
    onSessionWallChanged: if (sessionWall) saveWallpaper.restart()
    Component.onCompleted: { if (sessionWall) saveWallpaper.restart(); if (sessionLocale) saveLocale.restart() }
    Timer {
        id: saveWallpaper
        interval: 320
        onTriggered: if (root.sessionWall)
            Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/sddm-options.py"), "sync", root.sessionWall, String(sessionPalette.accent)])
    }
    readonly property string sessionLocale: Config.ready ? Translation.languageCode : ""
    onSessionLocaleChanged: if (sessionLocale) saveLocale.restart()
    Timer {
        id: saveLocale
        interval: 180
        onTriggered: if (root.sessionLocale)
            Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/sddm-options.py"), "locale", root.sessionLocale])
    }
    property string lastProcessedLockWall: ""
    property bool lastProcessedDarkmode: Appearance.m3colors.darkmode

    lockSurface: LockSurface {
        context: root.context
    }

    Process {
        id: lockThemeProc
        command: [Directories.wallpaperSwitchScriptPath, "--mode", Appearance.m3colors.darkmode ? "dark" : "light",
                  "--colors_lock", "--image", Config.options.background.lockWall]
    }

    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            var wallChanged = Config.options.background.lockWall !== root.lastProcessedLockWall
            var modeChanged = Appearance.m3colors.darkmode !== root.lastProcessedDarkmode

            if (GlobalStates.screenLocked) {
                if (Config.options.background.lockWall !== "" && (wallChanged || modeChanged)) {
                    lockThemeProc.running = true
                } else if (Config.options.background.lockWall !== "") {
                    MaterialThemeLoader.useLockTheme()
                }

            } else {
                if (Config.options.background.lockWall !== "") {
                    MaterialThemeLoader.useLiveTheme()
                }
            }
        }
    }

}
