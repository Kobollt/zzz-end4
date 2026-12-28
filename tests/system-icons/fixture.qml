import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.ii.bar as Bar
import qs.modules.ii.verticalBar as VBar
import qs.modules.ii.settings as Settings
import qs.services

ShellRoot {
    FloatingWindow {
        visible: true
        width: 1200
        height: 900
        Item {
            anchors.fill: parent
            Item {
                width: 800
                height: 45
                Bar.BarContent { id: horizontal; anchors.fill: parent }
            }
            Item {
                x: 810; width: 56; height: 620
                VBar.VerticalBarContent { id: vertical; anchors.fill: parent }
            }
            Settings.SettingsContent {
                id: options
                x: 0; y: 58; width: 800; height: 820
                presented: true; pageActivated: true
            }
        }
        Timer {
            id: qa
            interval: 450
            repeat: true; running: true
            property int tick: 0
            property int stage: -1
            property int cases: 0
            property var field: null
            property var keys: ["showVolume", "showMutedMicrophone", "showKeyboardLayout", "showNetwork", "showBluetooth", "showNotifications"]
            property var labels: ["Volume", "Muted microphone", "Keyboard Layout", "Network", "Bluetooth", "Notifications"]
            property var names: ["volumeIcon", "mutedMicrophoneIcon", "keyboardLayoutIcon", "networkIcon", "bluetoothIcon", "notificationsIcon"]
            function check(value, msg) { if (!value) throw new Error(msg) }
            function find(item, predicate) {
                if (predicate(item)) return item
                for (const c of item.children ?? []) {
                    const result = find(c, predicate)
                    if (result) return result
                }
                return null
            }
            function expect(bar, expected, isVertical) {
                check(bar.effectiveRightLayout.includes("systemIcons") === (expected.length > 0), "bar filter failed")
                const grid = find(bar, i => i.objectName === "systemIconsGrid" && i.visible)
                if (!expected.length) { check(!grid, "empty icon grid"); return }
                check(grid, "visible grid missing")
                check(grid.parent.vertical === isVertical, "wrong orientation")
                const children = grid.children.filter(i => names.includes(i.objectName) && i.visible)
                check(children.map(i=>i.objectName).join(",") === expected.join(","), "wrong icons: " + children.map(i=>i.objectName).join(","))
                let edge = -1
                for (const child of children) {
                    const start = isVertical ? child.y : child.x
                    const extent = isVertical ? child.height : child.width
                    check(extent > 0, "empty icon " + child.objectName)
                    if (edge >= 0) check(Math.abs(start - edge - grid.spacing) <= 1, "icon gap " + child.objectName + " " + start + " " + edge)
                    edge = start + extent
                }
                check(grid.parent.enabled, "hitbox disabled")
                const target = find(grid.parent, i => i.objectName === "systemIconsClickTarget")
                check(target && target.enabled, "missing sidebar click target")
            }
            function expectAll(expected) {
                expect(horizontal, expected, false)
                expect(vertical, expected, true)
                cases += 2
            }
            function setAll(value) { for (const key of keys) Config.options.bar.indicators[key] = value }
            onTriggered: {
                tick++
                if (tick > 85) { console.log("QA_FAIL_SYSTEM_ICONS timeout", stage); Qt.quit(); return }
                if (!Config.ready || !options.activePageLoader?.item) return
                try {
                    const indicators = Config.options.bar.indicators
                    if (stage === -1) {
                        for (const key of keys) check(indicators[key] === true, "default false " + key)
                        Config.options.bar.layouts.leftLayout = []
                        Config.options.bar.layouts.middleLayout = []
                        Config.options.bar.layouts.rightLayout = ["systemIcons"]
                        Config.options.bar.cornerStyle = 0
                        BarSystemIcons.microphoneMuted = true
                        BarSystemIcons.bluetoothAvailable = true
                        Notifications.unread = 3
                        Notifications.silent = false
                        field = find(options, i => typeof i.clearSearch === "function" && i.matches !== undefined)
                        check(field, "settings search missing")
                    } else if (stage === 0) {
                        expectAll(names)
                        field.text = "system icons " + labels[0]
                    } else if (stage >= 1 && stage <= 6) {
                        if (options.pendingPage !== -1) return
                        const i = stage - 1
                        expectAll(names.slice(i))
                        const match = field.currentMatch
                        check(match?.page === 2 && match?.group === "System Icons" && match?.name === labels[i], "search did not locate " + labels[i] + " " + JSON.stringify(match))
                        const item = options.activePageLoader.item
                        const control = find(item, c => c.text === labels[i] && c.buttonIcon !== undefined && c.visible && c.checked === true)
                        check(control, "real option not visible " + labels[i])
                        control.clicked()
                        check(!indicators[keys[i]], "toggle did not save " + keys[i])
                        if (stage < 6) field.text = "system icons " + labels[stage]
                    } else if (stage === 7) {
                        expectAll([])
                        check(Config.options.bar.layouts.rightLayout.join(",") === "systemIcons", "layout mutated")
                        field.clearSearch()
                        setAll(true)
                        Config.options.bar.cornerStyle = 3
                    } else if (stage === 8) {
                        expectAll(names)
                        BarSystemIcons.microphoneMuted = false
                        BarSystemIcons.bluetoothAvailable = false
                        Notifications.unread = 0
                    } else if (stage === 9) {
                        expectAll([names[0], names[2], names[3]])
                        Notifications.silent = true
                    } else if (stage === 10) {
                        expectAll([names[0], names[2], names[3], names[5]])
                        setAll(false)
                    } else if (stage === 11) {
                        expectAll([])
                        setAll(true)
                        BarSystemIcons.microphoneMuted = true
                        BarSystemIcons.bluetoothAvailable = true
                        Notifications.silent = false
                        Notifications.unread = 3
                    } else if (stage === 12) {
                        expectAll(names)
                        field.text = "system icons volume"
                    } else if (stage === 13) {
                        if (options.pendingPage !== -1) return
                        const control = find(options.activePageLoader.item, c => c.text === "Volume" && c.buttonIcon === "volume_up" && c.visible && c.checked === true)
                        check(control, "restored option not shown as enabled")
                        console.log("QA_PASS_SYSTEM_ICONS", cases, "bar layouts and six controls/search")
                        Qt.quit()
                    }
                    stage++
                } catch (e) { console.log("QA_FAIL_SYSTEM_ICONS", stage, e.message); Qt.quit() }
            }
        }
    }
}
