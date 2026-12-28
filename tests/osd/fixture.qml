import qs
import qs.services
import qs.modules.common
import qs.modules.ii.onScreenDisplay as OSD
import QtQuick
import Quickshell
import Quickshell.Io
ShellRoot {
    id: fixture
    OSD.OnScreenDisplay { id: osd }
    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            const mon = Brightness.getMonitorForScreen(Brightness.focusedScreen);
            if (!Config.ready || !mon?.ready) return;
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
        function quit() { Qt.quit(); }
    }
}
