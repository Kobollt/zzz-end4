import QtQuick
import "../../common/widgets" as Widgets

// One pointer visit must not repeatedly toggle a sidebar. The absolute-corner
// preference refines hover mode; it is inert in click-only mode.
Widgets.FocusedScrollMouseArea {
    id: root

    property bool hoverToTrigger: false
    property bool absoluteCornerOnly: false
    property int verticalOffset: 1
    property bool topEdge: true
    property bool leftEdge: true
    property bool activatedDuringVisit: false

    signal cornerActivated()

    function tryHoverActivation() {
        if (!hoverToTrigger || !containsMouse || pressed || activatedDuringVisit)
            return;
        if (absoluteCornerOnly) {
            const x = mouseX;
            const y = mouseY;
            if (x < 0 || x >= width || y < 0 || y >= height)
                return;
            const edgeX = leftEdge ? x : width - 1 - x;
            const edgeY = topEdge ? y : height - 1 - y;
            if (edgeX > 2 || edgeY > Math.max(0, Math.min(height - 1, verticalOffset)))
                return;
        }
        activatedDuringVisit = true;
        cornerActivated();
    }

    onEntered: {
        activatedDuringVisit = false;
        tryHoverActivation();
    }
    onPositionChanged: tryHoverActivation()
    onExited: activatedDuringVisit = false
    onClicked: {
        if (hoverToTrigger) {
            // A click can open the side panel before reaching the precise
            // corner, but a preceding hover already handled this visit.
            if (activatedDuringVisit)
                return;
            activatedDuringVisit = true;
        }
        cornerActivated();
    }
}
