pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * A service that provides access to Hyprland keybinds.
 * Uses the `get_keybinds.py` script to parse comments in config files in a certain format and convert to JSON.
 */
Singleton {
    id: root
    property string keybindParserPath: FileUtils.trimFileProtocol(`${Directories.scriptPath}/hyprland/get_keybinds.py`)
    property string defaultKeybindConfigPath: FileUtils.trimFileProtocol(`${Directories.config}/hypr/hyprland/keybinds.lua`)
    property string userKeybindConfigPath: FileUtils.trimFileProtocol(`${Directories.config}/hypr/custom/keybinds.lua`)
    property var defaultKeybinds: {"children": []}
    property var userKeybinds: {"children": []}
    property bool defaultLoaded: false
    property bool userLoaded: false
    readonly property bool loaded: defaultLoaded && userLoaded
    readonly property bool loading: getDefaultKeybinds.running || getUserKeybinds.running
    property bool defaultPending: false
    property bool userPending: false
    property string defaultSignature: ""
    property string userSignature: ""
    property var keybinds: ({
        keybinds: [...(defaultKeybinds.keybinds ?? []), ...(userKeybinds.keybinds ?? [])],
        children: [
            ...(defaultKeybinds.children ?? []),
            ...(userKeybinds.children ?? []),
        ]
    })

    function refreshDefault() {
        if (getDefaultKeybinds.running) {
            defaultPending = true
            return
        }
        defaultPending = false
        getDefaultKeybinds.running = true
    }
    function refreshUser() {
        if (getUserKeybinds.running) {
            userPending = true
            return
        }
        userPending = false
        getUserKeybinds.running = true
    }
    function refresh() {
        refreshDefault()
        refreshUser()
    }
    function flatten(section, path) {
        return (section.keybinds ?? []).map(b => Object.assign({}, b, {path: path}))
            .concat((section.children ?? []).reduce((all, c) => all.concat(flatten(c, path)), []))
    }
    readonly property var rows: flatten(defaultKeybinds, defaultKeybindConfigPath)
        .concat(flatten(userKeybinds, userKeybindConfigPath))

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name == "configreloaded") root.refresh()
        }
    }

    Process {
        id: getDefaultKeybinds
        running: true
        command: [root.keybindParserPath, "--path", root.defaultKeybindConfigPath]
        onExited: {
            root.defaultLoaded = true
            if (root.defaultPending) Qt.callLater(root.refreshDefault)
        }
        stdout: SplitParser {
            onRead: data => {
                try {
                    if (data !== root.defaultSignature) {
                        root.defaultKeybinds = JSON.parse(data)
                        root.defaultSignature = data
                    }
                } catch (e) {
                    console.error("[CheatsheetKeybinds] Error parsing keybinds:", e)
                }
            }
        }
    }

    Process {
        id: getUserKeybinds
        running: true
        command: [root.keybindParserPath, "--path", root.userKeybindConfigPath]
        onExited: {
            root.userLoaded = true
            if (root.userPending) Qt.callLater(root.refreshUser)
        }
        stdout: SplitParser {
            onRead: data => {
                try {
                    if (data !== root.userSignature) {
                        root.userKeybinds = JSON.parse(data)
                        root.userSignature = data
                    }
                } catch (e) {
                    console.error("[CheatsheetKeybinds] Error parsing keybinds:", e)
                }
            }
        }
    }
}

