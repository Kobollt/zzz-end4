pragma Singleton
import QtQuick
import Quickshell

Singleton {
    // Translucent graphite uses the existing backdrop, no extra render pass.
    readonly property color menuGlass: "#d70e1014"
    readonly property color menuCard: "#df28292e"
    readonly property color menuProfile: "#eb111317"
    readonly property color menuEdge: "#20ffffff"
    readonly property color menuHover: "#e53a3c42"
    readonly property color menuSelection: Qt.tint("#171a1d", Qt.rgba(accent.r, accent.g, accent.b, 0.14))
    readonly property color menuHighlight: Qt.tint("#171a1d", Qt.rgba(accent.r, accent.g, accent.b, 0.29))
    readonly property int menuRadius: 19
    readonly property int menuTitleSize: 38
    property string preview: ""
    WallpaperPalette { id: palette; path: preview || Config.options.background.wallpaperPath }
    // Use the very same generated Matugen roles as the shell after a wallpaper
    // is committed. A pending wallpaper preview still previews its own sample.
    readonly property color accent: preview ? palette.accent : Appearance.m3colors.darkmode ? Appearance.m3colors.m3primary : Appearance.m3colors.m3primaryFixedDim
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
