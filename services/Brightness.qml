pragma Singleton
pragma ComponentBehavior: Bound

// From https://github.com/caelestia-dots/shell with modifications.
// License: GPLv3

import qs.modules.common
import qs.modules.common.functions
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

/**
 * For managing brightness of monitors. Supports both brightnessctl and ddcutil.
 */
Singleton {
    id: root
    signal brightnessChanged(var screen)

    property var ddcMonitors: []
    readonly property list<BrightnessMonitor> monitors: Quickshell.screens.map(screen => monitorComp.createObject(root, {
        screen
    }))

    function getMonitorForScreen(screen: ShellScreen): var {
        return monitors.find(m => m.screen === screen);
    }

    readonly property var focusedScreen: {
        const name = WM.compositor === "hyprland" ? Hyprland.focusedMonitor?.name : WM.focusedMonitor?.name;
        return Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0] ?? null;
    }

    function refreshBacklight(): void {
        // A hardware hotkey may adjust the notebook panel even when an external
        // display is focused. Refresh only the actual backlight, not DDC monitors.
        const monitor = monitors.find(m => !m.isDdc && /^(eDP|LVDS|DSI)/i.test(m.screen.name))
            ?? monitors.find(m => !m.isDdc && m.screen === focusedScreen)
            ?? monitors.find(m => !m.isDdc);
        monitor?.refreshFromHardware();
    }

    function increaseBrightness(): void {
        // if gamma is not yet 100, first increase gamma
        if (WM.compositor === "hyprland" && Hyprsunset.gamma !== 100) {
            Hyprsunset.setGamma(Hyprsunset.gamma + 5);
            return;
        }

        const monitor = getMonitorForScreen(focusedScreen);
        if (monitor?.ready)
            monitor.setBrightness(monitor.brightness + 0.05);
    }

    function decreaseBrightness(): void {
        const monitor = getMonitorForScreen(focusedScreen);
        if (monitor?.ready && monitor.brightness > 0)
            monitor.setBrightness(monitor.brightness - 0.05);
        // if brightness is 0, then decrease gamma
        else if (WM.compositor === "hyprland") {
            Hyprsunset.setGamma(Hyprsunset.gamma - 5);
        } else if (monitor?.ready) {
            root.brightnessChanged(monitor.screen);
        }
    }

    reloadableId: "brightness"

    onMonitorsChanged: {
        ddcMonitors = [];
        ddcProc.running = true;
    }

    function initializeMonitor(i: int): void {
        if (i >= monitors.length)
            return;
        monitors[i].initialize();
    }

    function ddcDetectFinished(): void {
        initializeMonitor(0);
    }

    Process {
        id: ddcProc

        command: ["ddcutil", "detect", "--brief"]
        stdout: SplitParser {
            splitMarker: "\n\n"
            onRead: data => {
                if (data.startsWith("Display ")) {
                    const lines = data.split("\n").map(l => l.trim());
                    const connector = lines.find(l => l.startsWith("DRM connector:"));
                    const bus = lines.find(l => l.startsWith("I2C bus:"));
                    if (connector && bus) root.ddcMonitors.push({
                        name: connector.split("-").slice(1).join('-'),
                        busNum: bus.split("/dev/i2c-")[1]
                    });
                }
            }
        }
        onExited: root.ddcDetectFinished()
    }

    Process {
        id: setProc
    }

    component BrightnessMonitor: QtObject {
        id: monitor

        required property ShellScreen screen
        property bool isDdc
        property string busNum
        property int rawMaxBrightness: 100
        property real brightness
        property real brightnessMultiplier: 1.0
        property real multipliedBrightness: Math.max(0, Math.min(1, brightness * (Config.options.light.antiFlashbang.enable ? brightnessMultiplier : 1)))
        property bool ready: false
        property bool animateChanges: !monitor.isDdc
        property bool readingHardware: false
        property bool refreshPending: false

        onBrightnessChanged: {
            if (!monitor.ready || monitor.readingHardware) return;
            root.brightnessChanged(monitor.screen);
        }

        Behavior on multipliedBrightness {
            enabled: monitor.ready && monitor.animateChanges && !monitor.readingHardware
            NumberAnimation {
                duration: 200
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveEffects
            }
        }
        onMultipliedBrightnessChanged: {
            // Reading actual brightness is never a request to write it back.
            if (monitor.ready && !monitor.readingHardware) setTimer.restart();
        }

        function initialize() {
            monitor.ready = false;
            const match = root.ddcMonitors.find(m => m.name === screen.name && !root.monitors.slice(0, root.monitors.indexOf(this)).some(mon => mon.busNum === m.busNum));
            isDdc = !!match;
            busNum = match?.busNum ?? "";
            initProc.command = isDdc ? ["ddcutil", "-b", busNum, "getvcp", "10", "--brief"] : monitor.backlightReadCommand();
            initProc.running = true;
        }

        function backlightReadCommand(): var {
            return ["sh", "-c", 'current=$(brightnessctl --class backlight get) && maximum=$(brightnessctl --class backlight max) && printf "a b c %s %s\n" "$current" "$maximum"'];
        }

        function applyHardware(data: string, showOsd: bool): void {
            const [, , , current, max] = data.trim().split(/\s+/);
            const rawCurrent = Number(current);
            const rawMax = Number(max);
            if (!Number.isFinite(rawCurrent) || !Number.isFinite(rawMax) || rawMax <= 0 || rawCurrent < 0) return;
            monitor.readingHardware = true;
            setTimer.stop();
            monitor.rawMaxBrightness = rawMax;
            monitor.brightness = Math.max(0, Math.min(1, rawCurrent / rawMax));
            monitor.ready = true;
            monitor.readingHardware = false;
            if (showOsd) root.brightnessChanged(monitor.screen);
        }

        readonly property Process initProc: Process {
            stdout: SplitParser { onRead: data => { if (!monitor.ready) monitor.applyHardware(data, false); } }
            onExited: (exitCode, exitStatus) => {
                root.initializeMonitor(root.monitors.indexOf(monitor) + 1);
            }
        }

        function refreshFromHardware(): void {
            if (refreshProc.running) {
                monitor.refreshPending = true;
                return;
            }
            refreshProc.running = true;
        }

        readonly property Process refreshProc: Process {
            command: monitor.backlightReadCommand()
            stdout: SplitParser { onRead: data => monitor.applyHardware(data, true) }
            onExited: {
                if (monitor.refreshPending) {
                    monitor.refreshPending = false;
                    Qt.callLater(() => monitor.refreshFromHardware());
                }
            }
        }

        // We need a delay for DDC monitors because they can be quite slow and might act weird with rapid changes
        property var setTimer: Timer {
            id: setTimer
            interval: monitor.isDdc ? 300 : 0
            onTriggered: {
                if (monitor.ready && !monitor.readingHardware) syncBrightness();
            }
        }

        function syncBrightness() {
            const brightnessValue = Math.max(monitor.multipliedBrightness, 0);
            if (isDdc) {
                const rawValueRounded = Math.max(Math.floor(brightnessValue * monitor.rawMaxBrightness), 1);
                setProc.exec(["ddcutil", "-b", busNum, "setvcp", "10", rawValueRounded]);
            } else {
                const valuePercentNumber = Math.floor(brightnessValue * 100);
                let valuePercent = `${valuePercentNumber}%`;
                if (valuePercentNumber == 0) valuePercent = "1"; // Prevent fully black
                setProc.exec(["brightnessctl", "--class", "backlight", "s", valuePercent, "--quiet"])
            }
        }

        function setBrightness(value: real): void {
            value = Math.max(0, Math.min(1, value));
            if (monitor.brightness === value && monitor.ready) root.brightnessChanged(monitor.screen);
            else monitor.brightness = value;
        }

        function setBrightnessMultiplier(value: real): void {
            monitor.brightnessMultiplier = value;
        }
    }

    Component {
        id: monitorComp

        BrightnessMonitor {}
    }

    // Anti-flashbang
    property int workspaceAnimationDelay: 500
    property int contentSwitchDelay: 30
    property string screenshotDir: "/tmp/quickshell/brightness/antiflashbang"
    function brightnessMultiplierForLightness(x: real): real {
        // I hand picked some values and fitted an exponential curve for this
        // 6.600135 + 216.360356 * e^(-0.0811129189x)
        // Division by 100 is to normalize to [0, 1]
        return (6.600135 + 216.360356 * Math.pow(Math.E, -0.0811129189 * x)) / 100.0;
    }
    Variants {
        model: Quickshell.screens
        Scope {
            id: screenScope
            required property var modelData
            property string screenName: modelData.name
            property string screenshotPath: `${root.screenshotDir}/screenshot-${screenName}.png`
            Connections {
                enabled: Config.options.light.antiFlashbang.enable && Appearance.m3colors.darkmode
                target: Hyprland
                function onRawEvent(event) {
                    if (["activewindowv2", "windowtitlev2"].includes(event.name)) {
                        screenshotTimer.interval = root.contentSwitchDelay;
                        screenshotTimer.restart();
                    } else if (["workspacev2"].includes(event.name)) {
                        screenshotTimer.interval = root.workspaceAnimationDelay;
                        screenshotTimer.restart();
                    }
                }
            }

            Timer {
                id: screenshotTimer
                interval: 700 // This is what I have for a Hyprland ws anim
                onTriggered: {
                    screenshotProc.running = false;
                    screenshotProc.running = true;
                }
            }

            Process {
                id: screenshotProc
                command: ["bash", "-c",
                    `mkdir -p '${StringUtils.shellSingleQuoteEscape(root.screenshotDir)}'`
                    + ` && grim -o '${StringUtils.shellSingleQuoteEscape(screenScope.screenName)}' -`
                    + ` | magick png:- -colorspace Gray -format "%[fx:mean*100]" info:`
                ]
                stdout: StdioCollector {
                    id: lightnessCollector
                    onStreamFinished: {
                        Quickshell.execDetached(["rm", screenScope.screenshotPath]); // Cleanup
                        const lightness = lightnessCollector.text
                        const newMultiplier = root.brightnessMultiplierForLightness(parseFloat(lightness))
                        Brightness.getMonitorForScreen(screenScope.modelData).setBrightnessMultiplier(newMultiplier)
                    }
                }
            }
        }
    }

    // External trigger points

    IpcHandler {
        target: "brightness"

        function increment() { root.increaseBrightness(); }
        function decrement() { root.decreaseBrightness(); }
        function refresh() { root.refreshBacklight(); }
    }

    CompositorGlobalShortcut {
        name: "brightnessIncrease"
        description: "Increase brightness"
        onPressed: root.increaseBrightness()
    }

    CompositorGlobalShortcut {
        name: "brightnessDecrease"
        description: "Decrease brightness"
        onPressed: root.decreaseBrightness()
    }
}
