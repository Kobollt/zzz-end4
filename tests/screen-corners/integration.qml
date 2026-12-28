import QtQuick
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.screenCorners as Corners

// Real shell component and its state routing. Weston has no layer-shell;
// physical pointer dispatch is verified separately by tst_ScreenCorners.qml.
ShellRoot {
    Corners.ScreenCorners { id: corners }

    Timer {
        id: testTimer
        running: true
        repeat: true
        interval: 200
        property int ticks: 0
        function fail(reason) {
            console.log("QA_FAIL", reason);
            Qt.quit();
        }
        onTriggered: {
            if (++ticks > 45) {
                fail("configuration ready timeout");
                return;
            }
            if (!Config.ready) return;
            Config.blockWrites = true;
            const options = Config.options.sidebar.cornerOpen;
            if (!options.enable || options.clickless || !options.clicklessCornerEnd || Config.options.appearance.fakeScreenRounding !== 0) {
                fail("fixture config was not loaded");
                return;
            }
            const left = corners.actionForCorner[RoundCorner.CornerEnum.TopLeft];
            const right = corners.actionForCorner[RoundCorner.CornerEnum.TopRight];
            const overview = GlobalStates.overviewOpen;
            const centered = Config.options.background.centeredWallpaper;
            left();
            if (!GlobalStates.sidebarLeftOpen || GlobalStates.sidebarRightOpen || GlobalStates.overviewOpen !== overview || Config.options.background.centeredWallpaper !== centered) {
                fail("left corner changed the wrong state");
                return;
            }
            left();
            right();
            if (GlobalStates.sidebarLeftOpen || !GlobalStates.sidebarRightOpen || GlobalStates.overviewOpen !== overview || Config.options.background.centeredWallpaper !== centered) {
                fail("right corner changed the wrong state");
                return;
            }
            right();
            if (GlobalStates.sidebarRightOpen) {
                fail("corner action must toggle");
                return;
            }
            console.log("QA_PASS_REAL_SCREEN_CORNERS");
            Qt.quit();
        }
    }
}
