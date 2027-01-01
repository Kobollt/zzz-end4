import QtQuick
import qs.modules.common

// RoundedMenuPrint itself clips the artwork and all interactive content is
// inset. Do not wrap the entire transient Options scene in an RHI texture
// layer: nested effects during open/close can crash the Qt Quick renderer.
Rectangle {
    id: surface
    radius: ZzzStyle.windowRadius
    clip: true
    readonly property int cornerInset: Math.ceil(surface.radius * (1 - Math.SQRT1_2)) + 1
}
