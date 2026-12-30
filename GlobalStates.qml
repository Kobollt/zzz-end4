import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

Singleton {
    id: root
    property bool barOpen: true
    // Preview only the bar's Qt item. Never capture the desktop or duplicate widgets.
    property var previewBars: []
    function registerBar(item, monitor, vertical) {
        previewBars = previewBars.concat([{item, monitor, vertical}])
    }
    function unregisterBar(item) {
        previewBars = previewBars.filter(entry => entry.item && entry.item !== item)
    }
    // A dock can be open on one output and hidden on another.
    property var frameDocks: []
    function registerFrameDock(dock) {
        frameDocks = frameDocks.concat([dock])
    }
    function unregisterFrameDock(dock) {
        frameDocks = frameDocks.filter(item => item && item !== dock)
    }
    property bool crosshairOpen: false
    property bool sidebarLeftOpen: false
    property bool sidebarRightOpen: false
    property var mediaControlsScreen: null
    property bool mediaControlsOpen: false
    onMediaControlsOpenChanged: if (!mediaControlsOpen) mediaControlsScreen = null
    property bool osdBrightnessOpen: false
    property bool settingsOpen: false
    // Transient Options presentation survives the visual exit. This is not
    // saved to Config and never writes the user's requested barOpen state.
    property bool settingsOverlayPresented: false
    // Keep an existing LayerShell bar and its reservation alive across
    // overlays. "Open" is solely the user's intent (or lock suppression).
    readonly property bool effectiveBarOpen: barOpen && !screenLocked
    property var settingsOverlayMotion: null
    property var settingsOverlayScreen: null
    property var launchpadOverlayMotions: []
    property var wallpaperOverlayMotion: null
    property var wallpaperOverlayScreen: null
    readonly property bool launchpadPresented: launchpadOpen || launchpadOverlayMotions.some(entry => entry.motion?.mounted)
    readonly property bool wallpaperPresented: wallpaperSelectorOpen || (wallpaperOverlayMotion?.mounted ?? false)

    function registerLaunchpadOverlay(screen, motion) {
        launchpadOverlayMotions = launchpadOverlayMotions.filter(entry => entry.motion !== motion).concat([{screen: screen, motion: motion}])
    }
    function unregisterLaunchpadOverlay(motion) {
        launchpadOverlayMotions = launchpadOverlayMotions.filter(entry => entry.motion !== motion)
    }
    function barOverlayMounted(screen) {
        if (!screen) return false
        if (settingsOverlayScreen?.name === screen.name && settingsOverlayMotion?.mounted) return true
        if (wallpaperOverlayScreen?.name === screen.name && wallpaperOverlayMotion?.mounted) return true
        return launchpadOverlayMotions.some(entry => entry.screen?.name === screen.name && entry.motion?.mounted)
    }
    function barOverlayCovered(screen) {
        if (!screen) return false
        // Surface/backdrop switches only while the shutter fully covers the
        // display. Bar follows that same midpoint; no separate fade/reload.
        if (settingsOverlayScreen?.name === screen.name && settingsOverlayMotion?.mounted && settingsOverlayMotion.progress >= .5) return true
        if (wallpaperOverlayScreen?.name === screen.name && wallpaperOverlayMotion?.mounted && wallpaperOverlayMotion.progress >= .5) return true
        return launchpadOverlayMotions.some(entry => entry.screen?.name === screen.name && entry.motion?.mounted && entry.motion.progress >= .5)
    }
    property bool osdVolumeOpen: false
    property bool oskOpen: false
    property bool overlayOpen: false
    property bool overviewOpen: false
    property bool regionSelectorOpen: false
    property bool searchOpen: false
    property bool screenLocked: false
    property bool screenLockContainsCharacters: false
    property bool screenUnlockFailed: false
    property bool screenTranslatorOpen: false
    property bool sessionOpen: false
    property bool superDown: false
    property bool superReleaseMightTrigger: true
    property bool wallpaperSelectorOpen: false
    property bool launchpadStorage: false
    property bool launchpadOpen: false
    property var launchpadScreen: null
    property bool workspaceShowNumbers: false
    property string settingsPage: ""
    property Item currentPageInstance: null
    property list<real> visualizerPoints: []
    property bool desktopWidgetKeyboardFocus: false
    property bool desktopMenuOpen: false
    property var desktopMenuScreen: null
    property real desktopMenuX: 0
    property real desktopMenuY: 0
    property string wallpaperSelectorTarget: "wallpaper"
    property bool dropShelfOpen: false
    property real dropShelfX: 0
    property real dropShelfY: 0
    
    onSidebarRightOpenChanged: {
        if (GlobalStates.sidebarRightOpen) {
            Notifications.timeoutAll();
            Notifications.markAllRead();
        }
    }

    CompositorGlobalShortcut {
        name: "workspaceNumber"
        description: "Hold to show workspace numbers, release to show icons"
        onPressed: { root.superDown = true }
        onReleased: { root.superDown = false }
    }

    IpcHandler {
        target: "background"
        function toggleCenteredWallpaper(): void {
            Config.options.background.centeredWallpaper = !Config.options.background.centeredWallpaper
        }
    }

     CompositorGlobalShortcut {
        name: "centeredWallpaperToggle"
        description: "Toggles centered wallpaper"
        onPressed: {
            Config.options.background.centeredWallpaper = !Config.options.background.centeredWallpaper
        }
    }
}