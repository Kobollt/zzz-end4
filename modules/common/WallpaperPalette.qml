import QtQuick
import Quickshell

QtObject {
    id: palette
    property string path
    property ColorQuantizer sample: ColorQuantizer {
        id: sampler
        source: {
            const path = palette.path
            if (!path) return ""
            return Qt.resolvedUrl(/\.(mp4|webm|mkv|avi)$/i.test(path) ? Config.options.background.thumbnailPath : path)
        }
        depth: 4
        rescaleSize: 64
    }
    readonly property color accent: {
        let best = Appearance.colors.colPrimary
        let strength = 0
        for (const c of sampler.colors) {
            const score = c.hslSaturation * (1 - 1.8 * Math.abs(c.hslLightness - 0.5))
            if (score > strength) { best = c; strength = score }
        }
        const light = best.hslHue > 0.58 && best.hslHue < 0.82 ? 0.73 : 0.64
        return Qt.hsla(Math.max(0, best.hslHue), Math.min(0.95, Math.max(0.66, best.hslSaturation * 1.2)), light, 1)
    }
}
