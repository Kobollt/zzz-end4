pragma Singleton
import QtQuick
QtObject {
    readonly property bool legacy: true
    readonly property bool arcade: false
    readonly property bool liquid: false
    readonly property int windowRadius: 24
    property color accent: "#8fd88a"
    property color ink: "#0b0b0c"
    property color tile: "#313135"
    property color paper: "#f6f5ee"
    property color muted: "#bcbcbf"
    property string body: "Inter Display"
    property string display: "Blast"
    // Translucent graphite uses the existing backdrop, no extra render pass.
    readonly property color menuGlass: "#d70e1014"
    readonly property color menuCard: "#df28292e"
    readonly property color menuProfile: "#9c15181c"
    readonly property color menuEdge: "#20ffffff"
    readonly property color windowEdge: menuEdge
    readonly property color menuHover: "#e53a3c42"
    readonly property color menuSelection: Qt.tint("#171a1d", Qt.rgba(accent.r, accent.g, accent.b, 0.19))
    readonly property color menuHighlight: Qt.tint("#171a1d", Qt.rgba(accent.r, accent.g, accent.b, 0.29))
    readonly property int menuRadius: 19
    readonly property int menuTitleSize: 38
}
