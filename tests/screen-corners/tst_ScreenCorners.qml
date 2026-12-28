import QtQuick
import QtTest
import "../../modules/ii/screenCorners" as Corners

Item {
    id: surface
    width: 420
    height: 240

    Corners.ScreenCornerTrigger {
        id: corner
        x: 10
        y: 10
        width: 250
        height: 20
    }

    SignalSpy {
        id: activation
        target: corner
        signalName: "cornerActivated"
    }

    SignalSpy {
        id: scrollUp
        target: corner
        signalName: "scrollUp"
    }

    TestCase {
        name: "ScreenCornerTrigger"
        when: windowShown

        function outside() { mouseMove(surface, 400, 180); wait(5) }
        function move(x, y) { mouseMove(corner, x, y); wait(5) }
        function init() {
            outside();
            corner.height = 20;
            corner.hoverToTrigger = false;
            corner.absoluteCornerOnly = true;
            corner.verticalOffset = 1;
            corner.topEdge = true;
            corner.leftEdge = true;
            activation.clear();
            scrollUp.clear();
        }

        function test_clickModeDoesNotHover() {
            // Regression: the persisted absolute-corner flag must be inert
            // while Hover to trigger is switched off.
            move(100, 8);
            move(0, 0);
            move(1, 4);
            move(2, 8);
            compare(activation.count, 0);
            mouseClick(corner, 1, 0, Qt.LeftButton);
            compare(activation.count, 1);
            mouseClick(corner, 1, 0, Qt.LeftButton);
            compare(activation.count, 2);
            mouseClick(corner, 1, 0, Qt.RightButton);
            compare(activation.count, 2);
        }

        function test_forceAbsoluteCorner() {
            corner.hoverToTrigger = true;
            move(100, 0);
            move(0, 8);
            compare(activation.count, 0);
            move(0, 0);
            compare(activation.count, 1);
            move(1, 1);
            move(0, 0);
            move(40, 8);
            move(0, 0);
            compare(activation.count, 1);
            mouseClick(corner, 0, 0, Qt.LeftButton);
            compare(activation.count, 1);
            outside();
            move(0, 0);
            compare(activation.count, 2);
        }

        function test_hoverAnywhereOnce() {
            corner.hoverToTrigger = true;
            corner.absoluteCornerOnly = false;
            move(100, 8);
            compare(activation.count, 1);
            move(0, 0);
            move(0, 8);
            compare(activation.count, 1);
            outside();
            move(160, 4);
            compare(activation.count, 2);
        }

        function test_bottomRightSymmetry() {
            corner.hoverToTrigger = true;
            corner.topEdge = false;
            corner.leftEdge = false;
            move(249, 4);
            move(0, 19);
            compare(activation.count, 0);
            move(249, 19);
            compare(activation.count, 1);
            move(248, 18);
            compare(activation.count, 1);
        }

        function test_liveDefaultRegionIsClickOnly() {
            corner.height = 5;
            move(180, 2);
            move(0, 4);
            move(0, 0);
            compare(activation.count, 0);
            mouseWheel(corner, 2, 1, 0, 120);
            compare(scrollUp.count, 1);
            compare(activation.count, 0);
            mouseClick(corner, 1, 1, Qt.LeftButton);
            compare(activation.count, 1);
        }

        function test_clickFallbackInAbsoluteMode() {
            corner.hoverToTrigger = true;
            move(120, 8);
            compare(activation.count, 0);
            mouseClick(corner, 120, 8, Qt.LeftButton);
            compare(activation.count, 1);
            move(0, 0);
            compare(activation.count, 1);
        }
    }
}
