pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.ii.bar as Bar
import qs.services

ShellRoot {
    FloatingWindow {
        visible: true
        width: 540
        height: 250

        Rectangle {
            id: surface
            anchors.fill: parent
            color: "#171b24"

            property var samples: [
                { name: "Horizontal · 40", width: 28, height: 40, vertical: false, material: false },
                { name: "Pill · 32", width: 28, height: 32, vertical: false, material: true },
                { name: "Compact · 24", width: 20, height: 24, vertical: false, material: false },
                { name: "Vertical · 46", width: 46, height: 17, vertical: true, material: false },
                { name: "Vertical · 56", width: 56, height: 17, vertical: true, material: false }
            ]

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 16
                font.pixelSize: 14
                color: "white"
                text: "Actual BatteryIndicator — " + Math.round(Battery.percentage * 100) + "%"
                    + (Battery.isCharging ? " charging" : "")
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 44
                spacing: 8

                Repeater {
                    id: examples
                    model: surface.samples

                    delegate: Item {
                        id: example
                        required property var modelData
                        property alias indicator: indicator
                        width: 96
                        height: 102

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            font.pixelSize: 9
                            color: "#cfd6dd"
                            text: example.modelData.name
                        }

                        Rectangle {
                            anchors.centerIn: parent
                            width: example.modelData.width + 10
                            height: example.modelData.height
                            color: example.modelData.material ? Appearance.colors.colPrimaryContainer : Appearance.colors.colLayer1
                            radius: 5

                            Bar.BatteryIndicator {
                                id: indicator
                                anchors.centerIn: parent
                                vertical: example.modelData.vertical
                                isMaterial: example.modelData.material
                                width: example.modelData.width
                                height: example.modelData.height
                            }
                        }
                    }
                }
            }

            // Same BarGroup + Loader sizing chain that the BarContent uses.
            Item {
                y: 158
                width: parent.width
                height: 40

                RowLayout {
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: parent.height
                    spacing: 6

                    Bar.BarGroup {
                        id: group
                        Layout.fillHeight: true
                        currentIndex: 0
                        totalCount: 1

                        Loader {
                            id: groupLoader
                            Layout.fillHeight: true
                            source: Qt.resolvedUrl("modules/ii/bar/BatteryIndicator.qml")
                        }
                    }

                    Bar.BarGroup {
                        Layout.fillHeight: true
                        currentIndex: 1
                        totalCount: 2
                        Bar.SystemIcons { id: neighbors; Layout.fillHeight: true }
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.bottom; anchors.topMargin: 8
                    text: "Actual bar group + adjacent System Icons"
                    color: "#d8dbd4"; font.pixelSize: 11
                }
            }
        }

        Timer {
            id: tests
            interval: 300
            repeat: true
            running: true
            property int index: -1
            property int steps: 0
            property bool capturePending: false
            property var states: [
                { percentage: 0, charging: false },
                { percentage: 0.03, charging: false },
                { percentage: 0.19, charging: false },
                { percentage: 0.52, charging: false },
                { percentage: 0.995, charging: false },
                { percentage: 1, charging: false },
                { percentage: 0.48, charging: true },
                { percentage: 1, charging: true },
                { percentage: -0.1, charging: false },
                { percentage: 1.1, charging: false },
                { percentage: 0.995, charging: true }
            ]
            function find(item, name) {
                if (item.objectName === name)
                    return item;
                for (const child of item.children ?? []) {
                    const match = find(child, name);
                    if (match)
                        return match;
                }
                return null;
            }
            function check(condition, message) {
                if (!condition)
                    throw new Error(message);
            }
            function assertGeometry(indicator, state) {
                const visual = find(indicator, "batteryVisual");
                const body = find(indicator, "batteryBody");
                const tip = find(indicator, "batteryTip");
                const fill = find(indicator, "batteryFill");
                const bolt = find(indicator, "batteryCharging");
                const label = find(indicator, "batteryLabel");
                const readout = find(indicator, "batteryReadout");
                const expected = Math.max(0, Math.min(1, state.percentage));
                const expectedText = String(Math.round(expected * 100));
                check(visual && body && tip && fill && bolt && label && readout, "missing indicator parts");
                check(indicator.displayText === expectedText && label.text === expectedText, "incorrect percentage");
                check(body.width > body.height && Math.abs(body.x + body.width - tip.x - body.tipOverlap) < 0.001, "battery not horizontal");
                check(visual.width === Math.min(26, Math.max(20, indicator.width)) && visual.height === 14, "battery geometry too large");
                check(body.radius >= 4.5 && body.antialiasing && !body.border.pixelAligned && body.border.width > 1 && body.border.width < 1.6, "rigid border geometry");
                check(tip.antialiasing && tip.radius === tip.width/2 && Math.abs(tip.x + tip.width - visual.width) < 0.001, "tip has seam/overflow");
                check(label.contentWidth <= label.width && label.contentHeight <= label.height + 2, "text clipped");
                check(label.horizontalAlignment === Text.AlignHCenter, "label not centered");
                check(readout.x >= 1 && readout.x + readout.width <= body.width - 1
                    && readout.y >= 1 && readout.y + readout.height <= body.height - 1, "readout outside battery " + JSON.stringify([readout.x, readout.y, readout.width, readout.height, body.width, body.height, label.width]));
                check(Math.abs(readout.x + readout.width / 2 - body.width / 2) <= 0.5
                    && Math.abs(readout.y + readout.height / 2 - body.height / 2) <= 0.5, "readout not centered");
                check(body.y + body.height / 2 === tip.y + tip.height / 2, "tip not centered");
                check(fill.width >= 0 && fill.width <= body.width - 4.4, "fill overflows");
                check(Math.abs(fill.width - (body.width - 4.4) * expected) < 0.001, "fill wrong");
                check(fill.x + fill.width <= body.width - 2 + 0.001 && fill.y >= 2 && fill.y + fill.height <= body.height - 2 + 0.001, "fill outside battery");
                check(fill.antialiasing && fill.radius <= fill.width/2 && fill.radius <= fill.height/2, "fill radius incorrect");
                const charging = state.charging && expected < 1;
                check(bolt.visible === charging, "charging mark state wrong");
                check(fill.visible === (expected > 0), "fill visibility wrong");
                const fillAlpha = expected <= Config.options.battery.low / 100 && !state.charging ? 0.16 : 0.23;
                check(Math.abs(fill.color.a - fillAlpha) <= 1 / 255, "battery fill contrast wrong");
                check(Math.abs(fill.color.r - indicator.foreground.r) <= 1 / 255
                    && Math.abs(fill.color.g - indicator.foreground.g) <= 1 / 255
                    && Math.abs(fill.color.b - indicator.foreground.b) <= 1 / 255, "battery fill theme wrong");
                if (!charging)
                    check(label.x === 0 && label.width === readout.width, "number not centered");
                check(label.color === indicator.foreground && body.border.color === indicator.foreground, "theme mismatch");
                if (expected <= Config.options.battery.low / 100 && !state.charging)
                    check(indicator.foreground === Appearance.m3colors.m3error, "low-battery color wrong");
                const tl = visual.mapToItem(indicator, 0, 0);
                const br = visual.mapToItem(indicator, visual.width, visual.height);
                check(tl.x >= -0.01 && tl.y >= -0.01 && br.x <= indicator.width + 0.01 && br.y <= indicator.height + 0.01,
                    "visual protrudes " + JSON.stringify([tl, br]) + " in " + indicator.width + "x" + indicator.height);
                if (!indicator.vertical)
                    check(indicator.implicitWidth === 28, "horizontal width varies with percentage");
                else
                    check(indicator.implicitHeight === 17, "vertical height varies with percentage");
            }
            function advance() {
                index++;
                if (index >= states.length) {
                    console.log("QA_PASS_BATTERY", states.length * (examples.count + 1));
                    Qt.quit();
                    return;
                }
                // Fake values in an isolated compositor without a battery or DBus;
                // never trigger host notifications/automatic suspend.
                Battery.available = false;
                Battery.percentage = states[index].percentage;
                Battery.isCharging = states[index].charging;
            }
            onTriggered: {
                steps++;
                if (steps > 40) {
                    console.log("QA_FAIL_BATTERY timeout");
                    Qt.quit();
                    return;
                }
                if (capturePending || !Config.ready || !groupLoader.item || examples.count !== surface.samples.length)
                    return;
                try {
                    if (index < 0) {
                        Config.options.bar.cornerStyle = 4;
                        Config.options.bar.indicators.showKeyboardLayout = false;
                        Config.options.bar.indicators.showVolume = true;
                        Config.options.bar.indicators.showMutedMicrophone = true;
                        Config.options.bar.indicators.showNetwork = true;
                        Config.options.bar.indicators.showBluetooth = true;
                        Config.options.bar.indicators.showNotifications = true;
                        BarSystemIcons.microphoneMuted = true;
                        BarSystemIcons.bluetoothAvailable = true;
                        Network.materialSymbol = "wifi";
                        Notifications.silent = true;
                    }
                    if (index >= 0) {
                        const state = states[index];
                        for (let i = 0; i < examples.count; ++i)
                            assertGeometry(examples.itemAt(i).indicator, state);
                        assertGeometry(groupLoader.item, state);
                        check(group.width === 38 && group.height === 40, "bar group sizing");
                        check(neighbors.hasVisibleIcons && find(neighbors,"volumeIcon").visible && find(neighbors,"networkIcon").visible,"neighboring icon fixture missing");
                        console.log("QA_BATTERY_STATE", index, state.percentage, state.charging, group.width, group.height);
                        if (index === 0 || index === 3 || index === 5 || index === 6) {
                            const name = "battery-" + index + ".png";
                            capturePending = true;
                            check(surface.grabToImage(result => {
                                if (!result.saveToFile("/tmp/qa/" + name)) {
                                    console.log("QA_FAIL_BATTERY screenshot failed");
                                    Qt.quit();
                                    return;
                                }
                                capturePending = false;
                                advance();
                            }), "screenshot request failed");
                            return;
                        }
                    }
                    advance();
                } catch (error) {
                    console.log("QA_FAIL_BATTERY", index, error.message);
                    Qt.quit();
                }
            }
        }
    }
}
