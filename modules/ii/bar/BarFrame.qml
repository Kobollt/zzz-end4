pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.modules.common
import qs.modules.common.widgets

Scope {
    id: frame
    required property ShellScreen monitor
    required property real extent
    required property real panelSpan
    required property bool covered
    required property int panelLayer
    readonly property bool vertical: Config.options.bar.vertical
    readonly property bool opposite: Config.options.bar.bottom
    readonly property int thickness: Math.max(1, Math.min(32, Config.options.bar.frameThickness))

    // One uninterrupted contour in screen coordinates, with no input region.
    PanelWindow {
        id: frameWindow
        screen: frame.monitor
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell:barFrame"
        // A single contour covers the rectangular dock. Both windows keep
        // their original input regions. Restore normal stacking when it hides.
        readonly property bool dockVisible: GlobalStates.frameDocks.some(dock =>
            dock?.screen?.name === frame.monitor?.name && dock.visible)
        // Never promote the contour over a closing overlay while its top
        // bar is still being revealed. Keep both pieces under the shutter.
        readonly property bool overlayMounted: GlobalStates.barOverlayMounted(frame.monitor)
        WlrLayershell.layer: dockVisible && !overlayMounted ? WlrLayer.Overlay : frame.panelLayer
        mask: Region {}
        color: "transparent"

        // Depending on layer creation order the compositor can shorten the
        // panel by the side reservations. Fill only the missing ends.
        Repeater {
            model: 2
            Rectangle {
                required property int index
                readonly property real gap: Math.max(0, ((frame.vertical ? parent.height : parent.width) - frame.panelSpan) / 2)
                visible: !frame.covered && gap > 0
                color: contour.tint
                width: frame.vertical ? contour.barExtent : gap
                height: frame.vertical ? gap : contour.barExtent
                x: (frame.vertical ? frame.opposite : index === 1) ? parent.width - width : 0
                y: (frame.vertical ? index === 1 : frame.opposite) ? parent.height - height : 0
            }
        }

        BarFrameSurface {
            id: contour
            anchors.fill: parent
            visible: !frame.covered
            tint: Appearance.colors.colLayer0
            vertical: frame.vertical
            opposite: frame.opposite
            thickness: frame.thickness
            rounding: Math.min(64, Config.options.bar.frameRadius)
            barExtent: Math.max(0, Math.round(frame.extent))
            paintedExtent: barExtent
            overDock: frameWindow.dockVisible
        }
    }

    // Layer shell accepts one exclusive edge per surface. The bar already
    // reserves its own edge, so only three thin surfaces are needed here.
    Variants {
        model: [Qt.TopEdge, Qt.BottomEdge, Qt.LeftEdge, Qt.RightEdge].filter(edge =>
            edge !== (frame.vertical ? (frame.opposite ? Qt.RightEdge : Qt.LeftEdge)
                                    : (frame.opposite ? Qt.BottomEdge : Qt.TopEdge)))
        PanelWindow {
            required property int modelData
            screen: frame.monitor
            WlrLayershell.namespace: "quickshell:barFrameMargin"
            WlrLayershell.layer: WlrLayer.Top
            color: "transparent"
            mask: Region {}
            anchors {
                top: modelData !== Qt.BottomEdge
                bottom: modelData !== Qt.TopEdge
                left: modelData !== Qt.RightEdge
                right: modelData !== Qt.LeftEdge
            }
            implicitWidth: frame.thickness
            implicitHeight: frame.thickness
            exclusiveZone: frame.thickness
        }
    }
}
