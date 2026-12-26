pragma Singleton
import QtQuick
import Quickshell

Singleton {
    property string preview: ""
    WallpaperPalette { id: palette; path: preview || Config.options.background.wallpaperPath }
    readonly property color accent: palette.accent
    readonly property color ink: "#0b0b0c"
    readonly property color panel: "#1d1d20"
    readonly property color tile: "#313135"
    // Options controls sit above the neutral tile rather than receding into
    // a black hole. Accent still means selected, not ordinary hover.
    readonly property color controlSurface: "#494a50"
    readonly property color controlHover: "#5c5d64"
    readonly property color controlPressed: "#676971"
    readonly property color controlThumb: "#d2d3d9"
    readonly property color controlAccentThumb: Qt.darker(accent, 2.7)
    readonly property color line: "#48484b"
    readonly property color paper: "#f6f5ee"
    readonly property color muted: "#bcbcbf"
    readonly property color gold: "#ffad30"
    readonly property string display: "Blast"
    readonly property string body: "Inter Display"
}
