import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets as W
import qs.modules.ii.settings.pages as Pages

ShellRoot {
    FloatingWindow {
        visible: true; width: 900; height: 720
        Pages.BarConfig { id: bar; anchors.fill: parent }
        Pages.SddmConfig { id: lock; anchors.fill: parent; visible: false }
        Timer {
            running: true; interval: 250; repeat: true
            property int ticks: 0
            function check(pass, message) { if (!pass) throw Error(message) }
            function find(item, matcher) {
                if (matcher(item)) return item
                for (const child of item.children ?? []) { const match = find(child, matcher); if (match) return match }
                return null
            }
            onTriggered: {
                if (!Config.ready && ++ticks < 24) return
                try {
                    check(Config.ready, "Config not ready")
                    Config.options.bar.vertical = false
                    Config.options.bar.layouts.leftLayout = ["workspaces", "media"]
                    Config.options.bar.layouts.middleLayout = ["clockWidget"]
                    Config.options.bar.layouts.rightLayout = ["systemIcons"]
                    const left = find(bar, i => i.sectionTitle === "Left" && i.tryCrossLaneDrop !== undefined)
                    const center = find(bar, i => i.sectionTitle === "Center" && i.tryCrossLaneDrop !== undefined)
                    const right = find(bar, i => i.sectionTitle === "Right" && i.tryCrossLaneDrop !== undefined)
                    check(left && center && right, "three editable lanes not found")
                    const p = center.mapToItem(null, center.width/2, center.height/2)
                    check(left.tryCrossLaneDrop(1,p.x,p.y), "cross-lane drop rejected")
                    check(Config.options.bar.layouts.leftLayout.join(',') === "workspaces", "source lane not persisted")
                    check(Config.options.bar.layouts.middleLayout.join(',') === "clockWidget,media", "destination lane not persisted")
                    check(!center.tryCrossLaneDrop(1,-999,-999), "out-of-bounds drop must not mutate")
                    check(Config.options.bar.layouts.middleLayout.join(',') === "clockWidget,media", "invalid drop modified lanes")
                    lock.visible = true; bar.visible = false; lock.lockTab = true
                    const choice = find(lock,i => i.text === "Lock provider" && i.selected !== undefined)
                    check(choice, "provider selector missing")
                    const former = Config.options.lock.useHyprlock
                    choice.selected(!former)
                    check(Config.options.lock.useHyprlock === !former, "provider selector did not persist existing config")
                    choice.selected(former)
                    const gear = find(lock,i => i.text === "Gear rotation (ms)" && i.value !== undefined && i.visible)
                    check(gear && gear.stepSize === 10, "numeric stepper missing")
                    const spin = find(gear, i => i.increase !== undefined && i.decrease !== undefined)
                    check(spin, "numeric input missing")
                    spin.value = 285; spin.increase(); check(gear.value === 295, "increment failed")
                    spin.decrease(); check(gear.value === 285, "decrement failed")
                    const input = find(spin,i => i.validator !== undefined && i.editingFinished !== undefined && i.text !== undefined)
                    check(input, "editable numeric field not found")
                    input.text = "310"; input.editingFinished(); check(spin.value === 310, "editable value not applied")
                    spin.increase(); check(spin.value === 320 && input.text === "320", "stepper lost live text binding")
                    console.log("QA_PASS_APPROVED_LAYOUT", "lanes provider stepper")
                } catch (e) { console.log("QA_FAIL_APPROVED_LAYOUT",e.message) }
                Qt.quit()
            }
        }
    }
}
