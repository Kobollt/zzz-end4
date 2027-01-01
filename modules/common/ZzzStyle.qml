pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common.functions

Singleton {
    id: root
    readonly property string style: Appearance.surfaceStyle
    readonly property bool legacy: style === "legacy"
    readonly property bool arcade: style === "zzz-native"
    readonly property bool liquid: style === "liquid"
    readonly property bool dark: Appearance.effectiveDark
    // Branded launchpad/storage art stays readable graphite in either mode.
    readonly property color menuGlass: legacy ? "#d70e1014" : arcade ? "#ff101012" : liquid ? "#ad11152b" : Qt.rgba(21/255,21/255,25/255,Appearance.material.windowAlpha)
    readonly property color menuCard: legacy ? "#df28292e" : arcade ? "#ff303033" : liquid ? "#ab384060" : "#df28292e"
    readonly property color menuProfile: legacy ? "#eb111317" : arcade ? "#ff19191c" : liquid ? "#e6262d4c" : "#eb111317"
    readonly property color menuEdge: legacy ? "#20ffffff" : arcade ? "#26ffffff" : liquid ? "#70b5eaff" : "#20ffffff"
    readonly property color windowEdge: legacy || liquid ? menuEdge : "transparent"
    readonly property color menuHover: legacy ? "#e53a3c42" : arcade ? "#e53a3a3e" : liquid ? "#e54a5578" : "#e53a3c42"
    readonly property color menuSelection: Qt.tint(legacy ? "#171a1d" : panel, Qt.rgba(accent.r, accent.g, accent.b, legacy ? .14 : .24))
    readonly property color menuHighlight: Qt.tint(legacy ? "#171a1d" : panel, Qt.rgba(accent.r, accent.g, accent.b, 0.29))
    readonly property int menuRadius: Appearance.material.cardRadius
    readonly property int windowRadius: Appearance.material.windowRadius
    readonly property int menuTitleSize: 38
    property string preview: ""
    WallpaperPalette { id: palette; path: preview || Config.options.background.wallpaperPath }
    readonly property color accent: arcade ? "#ffcf32" : liquid ? "#b5eaff"
        : preview ? palette.accent : !legacy && !Config.options.appearance.wallpaperTheming.enableAppsAndShell ? "#eeebe6"
        : dark ? Appearance.m3colors.m3primary : Appearance.m3colors.m3primaryFixedDim
    readonly property color ink: arcade ? "#17130a" : liquid ? "#0b1c2a" : "#0b0b0c"
    readonly property color panel: arcade ? "#222225" : liquid ? "#262d4c" : "#1d1d20"
    readonly property color tile: arcade ? "#313135" : liquid ? "#384060" : "#313135"
    readonly property color controlSurface: legacy ? "#494a50" : liquid ? "#485270" : "#494a50"
    readonly property color controlHover: legacy ? "#5c5d64" : liquid ? "#606d92" : "#5c5d64"
    readonly property color controlPressed: legacy ? "#676971" : liquid ? "#7181aa" : "#676971"
    readonly property color controlThumb: "#d2d3d9"
    readonly property color controlAccentThumb: Qt.darker(accent, 2.7)
    readonly property color line: "#48484b"
    readonly property color paper: "#f6f5ee"
    readonly property color muted: "#bcbcbf"
    readonly property color gold: "#ffad30"
    readonly property string display: legacy || arcade ? "Blast" : Appearance.font.family.title
    readonly property string body: legacy || arcade ? "Inter Display" : Appearance.font.family.main

    // Options has a real, independent Light material. Never change the menu
    // roles above to dark ink over the authored dark More/Storage artwork.
    readonly property var options: {
        const m = Appearance.material
        const bg = m.background, fg = m.paper, ac = m.accent
        return { menuGlass: legacy ? menuGlass : Qt.rgba(bg.r,bg.g,bg.b,m.windowAlpha),
            menuCard: legacy ? menuCard : m.panel,
            menuProfile: legacy ? menuProfile : m.panel,
            menuEdge: legacy ? menuEdge : Qt.rgba(ac.r,ac.g,ac.b,liquid ? .45 : .16),
            windowEdge: legacy ? menuEdge : liquid ? Qt.rgba(ac.r,ac.g,ac.b,.45) : "transparent",
            menuHover: legacy ? menuHover : ColorUtils.mix(m.tile,fg,.90),
            menuSelection: legacy ? menuSelection : ColorUtils.mix(m.panel,ac,.83),
            menuHighlight: legacy ? menuHighlight : ColorUtils.mix(m.tile,ac,.75),
            menuRadius: menuRadius, windowRadius: windowRadius,
            accent: legacy ? accent : ac, ink: legacy ? ink : m.onAccent,
            panel: legacy ? panel : m.panel, tile: legacy ? tile : m.tile,
            controlSurface: legacy ? controlSurface : m.tile,
            controlHover: legacy ? controlHover : ColorUtils.mix(m.tile,fg,.86),
            controlPressed: legacy ? controlPressed : ColorUtils.mix(m.tile,fg,.75),
            controlThumb: legacy ? controlThumb : m.muted,
            controlAccentThumb: legacy ? controlAccentThumb : m.onAccent,
            line: legacy ? line : m.high,
            paper: legacy ? paper : fg, muted: legacy ? muted : m.muted,
            body: body, display: display, gold: gold, menuTitleSize: menuTitleSize }
    }
}
