import qs
import qs.services
import qs.modules.common
import qs.modules.ii.onScreenDisplay as OSD
import qs.modules.ii.lock as Lock
import QtQuick
import Quickshell
import Quickshell.Io
ShellRoot {
    id: fixture
    OSD.OnScreenDisplay { id: osd }
    property bool usePalette: Quickshell.env("ZZZ_OSD_TEST_PALETTE") === "1"
    property bool paletteReady: !usePalette
    FileView {
        id: paletteFile
        path: fixture.usePalette ? "/tmp/qa/palette.json" : ""
        onLoadedChanged: {
            if (!fixture.usePalette || !loaded) return;
            MaterialThemeLoader.applyColors(text());
            fixture.paletteReady = true;
            console.log("QA_PALETTE", Appearance.m3colors.m3primaryFixedDim,
                Appearance.m3colors.m3onPrimaryFixed, Appearance.m3colors.m3primaryFixed);
        }
    }
    FloatingWindow {
        visible: fixture.usePalette
        width: 350; height: 180
        color: "transparent"
        Item {
            anchors.fill: parent
            Lock.ClockPlate {
                id: dateSticker
                now: new Date(2026, 11, 29, 13, 42)
                languageCode: "en_US"
                unit: 0.7
                style: 1
            }
        }
    }
    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            const mon = Brightness.getMonitorForScreen(Brightness.focusedScreen);
            if (!Config.ready || !mon?.ready || !fixture.paletteReady) return;
            stop();
            Config.options.osd.timeout = 3000;
            console.log("QA_READY", mon.brightness, Config.options.osd.style, GlobalStates.osdVolumeOpen);
        }
    }
    IpcHandler {
        target: "qaOsd"
        function style(value: string) { Config.options.osd.style = value; }
        function volume(value: real) { Audio.sink.audio.volume = value; }
        function mute(value: bool) { Audio.sink.audio.muted = value; }
        function state(): string {
            const item = osd.indicatorItem;
            return JSON.stringify({open: GlobalStates.osdVolumeOpen, type: osd.currentIndicator,
                style: item?.visualStyle ?? "", value: item?.value ?? -1, fraction: item?.fraction ?? -1,
                icon: item?.icon ?? "", width: item?.width ?? 0, height: item?.height ?? 0,
                screen: osd.focusedScreen?.name ?? "", brightness: Brightness.getMonitorForScreen(Brightness.focusedScreen)?.brightness ?? -1});
        }
        function capture(name: string) {
            osd.indicatorItem?.grabToImage(result => {
                console.log("QA_IMAGE", name, result.saveToFile("/tmp/qa/" + name + ".png"));
            });
        }
        function captureDate() {
            dateSticker.grabToImage(result =>
                console.log("QA_DATE_IMAGE", result.saveToFile("/tmp/qa/date-sticker.png")));
        }
        function quit() { Qt.quit(); }
    }
}
