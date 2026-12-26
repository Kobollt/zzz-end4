import QtQuick
import QtQuick.Window
import QtTest
import "../../modules/ii/dock" as Dock

Item {
    id: scene
    width: 400; height: 260
    Rectangle { anchors.fill: parent; color: "#ff00ff" }
    Dock.DockOverlayMotion {
        id: motion
        variant: "more"
        reducedMotion: true
        ready: backdrop.artReady && panelPrint.artReady
    }
    Dock.DockOverlayBackdrop {
        id: backdrop
        anchors.fill: parent
        motion: motion
        darken: "transparent"
        artworkSource: Qt.resolvedUrl("fixture-backdrop.svg")
    }
    Rectangle {
        id: panel
        visible: motion.mounted
        x: 50; y: 40; width: 300; height: 180
        color: "#101010"; radius: 24
        border.color: "#101010"; border.width: 1
        opacity: motion.surfaceOpacity
        Dock.RoundedMenuPrint {
            id: panelPrint
            anchors.fill: parent
            artworkSource: Qt.resolvedUrl("fixture-print.svg")
            cornerRadius: panel.radius
            borderInset: panel.border.width
        }
    }

    TestCase {
        name: "DockOverlayArtwork"
        when: windowShown
        function colorAt(x, y) {
            let image = grabImage(scene)
            // QtTest's offscreen software grab keeps a logical-size crop of
            // the device-pixel buffer at high DPR. Sample the common logical
            // region and map to its real device-pixel coordinates.
            const dpr = scene.Screen.devicePixelRatio
            return image.pixel(Math.round(x * dpr), Math.round(y * dpr))
        }
        function init() {
            motion.requested = false
            panel.width = 300; panel.height = 180
            backdrop.active = true
            backdrop.artworkSource = Qt.resolvedUrl("fixture-backdrop.svg")
            tryCompare(motion, "mounted", false)
        }
        function openArtwork() {
            motion.requested = true
            tryCompare(motion, "progress", 1, 2000)
            tryVerify(() => colorAt(130, 70) === Qt.rgba(1, 128/255, 0, 1), 2000)
        }
        function test_opaqueBackdropAndRealRoundedPrint() {
            openArtwork()
            compare(colorAt(10, 10), Qt.rgba(0, 64/255, 1, 1))
            compare(colorAt(190, 10), Qt.rgba(0, 64/255, 1, 1))
            compare(colorAt(51, 41), Qt.rgba(0, 64/255, 1, 1))
            compare(colorAt(130, 42), Qt.rgba(1, 128/255, 0, 1))
            compare(colorAt(52, 100), Qt.rgba(1, 128/255, 0, 1))
            motion.requested = false
            tryCompare(motion, "mounted", false)
            tryVerify(() => colorAt(10, 10) === Qt.rgba(1, 0, 1, 1), 2000)
        }
        function test_resizeMaintainsCornerAndEdge() {
            openArtwork()
            panel.width = 120
            panel.height = 160
            tryVerify(() => colorAt(100, 42) === Qt.rgba(1, 128/255, 0, 1), 2000)
            compare(colorAt(51, 41), Qt.rgba(0, 64/255, 1, 1))
            compare(colorAt(52, 110), Qt.rgba(1, 128/255, 0, 1))
            compare(colorAt(171, 110), Qt.rgba(0, 64/255, 1, 1))
        }
        function test_inactiveBackdropDoesNotBlockOtherMode() {
            backdrop.active = false
            motion.requested = true
            tryCompare(motion, "progress", 1)
            compare(backdrop.artReady, true)
            tryVerify(() => colorAt(10, 10) === Qt.rgba(1, 0, 1, 1), 2000)
        }
    }
}
