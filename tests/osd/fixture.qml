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
    property real probeWidth: 306
    property real probeValue: 0.42
    function findMeter(item) {
        if (!item) return null;
        if (item.objectName === "stickerMeter") return item;
        for (const child of item.children ?? []) {
            const found = findMeter(child);
            if (found) return found;
        }
        return null;
    }
    function probeState() {
        const meter = findMeter(meterProbe);
        return {target: meter.targetFraction, painted: meter.paintedFraction,
            width: meter.width, fill: meter.fillExtent, dpr: meterProbe.Screen.devicePixelRatio};
    }
    FloatingWindow {
        visible: true
        width: 400; height: 125
        color: "transparent"
        OSD.OsdStickerIndicator {
            id: meterProbe
            anchors.centerIn: parent
            width: fixture.probeWidth
            value: fixture.probeValue
            fraction: Math.max(0, Math.min(1, value))
            icon: "volume_up"
            name: "Volume"
        }
    }
    Timer {
        id: motionProbe
        interval: 17; repeat: true
        property int tick: 0
        property var history: []
        property bool noJump: true
        function retarget(value) {
            const before = fixture.probeState().painted;
            fixture.probeValue = value;
            noJump = noJump && Math.abs(fixture.probeState().painted - before) < 0.001;
        }
        function resize(width) {
            const before = fixture.probeState().painted;
            fixture.probeWidth = width;
            const after = fixture.probeState();
            noJump = noJump && Math.abs(after.painted - before) < 0.001
                && Math.abs(after.fill - after.width * after.painted) < 0.001;
        }
        onTriggered: {
            const state = fixture.probeState();
            history.push(state);
            if (tick === 0) retarget(0.65);
            if (tick === 2) retarget(0.90);
            if (tick === 4) resize(260);
            if (tick === 10) retarget(0.05);
            if (tick === 12) retarget(0.65);
            if (tick === 14) resize(342);
            if (tick >= 23) {
                stop();
                console.log("QA_METER_MOTION", JSON.stringify({history, noJump}));
            }
            tick++;
        }
    }
    Timer {
        id: lifecycleProbe
        interval: 17; repeat: true
        property int tick: 0
        property var history: []
        property real startedAt: 0
        property real lastRetrigger: 0
        onTriggered: {
            let time = Date.now();
            if (tick === 0) startedAt = time;
            const event = tick === 0 ? "open" : tick === 16 ? "hide" : tick === 20 ? "reopen" : tick === 31 ? "retrigger" : "";
            const before = osd.revealProgress;
            if (event === "hide") GlobalStates.osdVolumeOpen = false;
            else if (event !== "") {
                if (event === "open") Config.options.osd.timeout = 500;
                osd.triggerOsd();
                lastRetrigger = time;
            }
            history.push({time: time - startedAt, event, progress: before, after: osd.revealProgress,
                open: osd.requestedOpen, loaded: osd.surfaceLoaded, elapsed: time-lastRetrigger});
            if (++tick >= 86) {
                stop();
                Config.options.osd.timeout = 3000;
                console.log("QA_LIFECYCLE", JSON.stringify(history));
            }
        }
    }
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
            const meter = fixture.findMeter(item);
            return JSON.stringify({open: GlobalStates.osdVolumeOpen, type: osd.currentIndicator,
                painted: meter?.paintedFraction ?? -1, fill: meter?.fillExtent ?? -1, meterWidth: meter?.width ?? -1,
                style: item?.visualStyle ?? "", value: item?.value ?? -1, fraction: item?.fraction ?? -1,
                icon: item?.icon ?? "", width: item?.width ?? 0, height: item?.height ?? 0,
                screen: osd.focusedScreen?.name ?? "", brightness: Brightness.getMonitorForScreen(Brightness.focusedScreen)?.brightness ?? -1});
        }
        function capture(name: string) {
            osd.indicatorItem?.grabToImage(result => {
                console.log("QA_IMAGE", name, result.saveToFile("/tmp/qa/" + name + ".png"));
            });
        }
        function probeMotion() { motionProbe.start(); }
        function probeLifecycle() { lifecycleProbe.start(); }
        function probeState(): string { return JSON.stringify(fixture.probeState()); }
        function probeResize(width: real, value: real) {
            fixture.probeWidth = width; fixture.probeValue = value;
        }
        function captureProbe(name: string) {
            meterProbe.grabToImage(result =>
                console.log("QA_IMAGE", name, result.saveToFile("/tmp/qa/" + name + ".png")));
        }
        function captureDate() {
            dateSticker.grabToImage(result =>
                console.log("QA_DATE_IMAGE", result.saveToFile("/tmp/qa/date-sticker.png")));
        }
        function quit() { Qt.quit(); }
    }
}
