import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.bar as Bar
import qs.modules.ii.verticalBar as VBar

ShellRoot {
    LazyLoader {
        active: Config.ready && !Config.options.bar.vertical
        component: Bar.Bar {}
    }
    LazyLoader {
        active: Config.ready && Config.options.bar.vertical
        component: VBar.VerticalBar {}
    }
    Timer {
        id: qa
        interval: 600
        repeat: true; running: true
        property int stage: -1
        property int ticks: 0
        function check(value, msg) { if (!value) throw new Error(msg) }
        onTriggered: {
            if (++ticks > 25) { console.log("QA_FAIL_FRAME_BAR timeout", stage); Qt.quit(); return }
            if (!Config.ready) return
            try {
                if (stage === -1) {
                    Config.options.bar.cornerStyle = 4
                    Config.options.bar.frameThickness = 10
                    Config.options.bar.layouts.leftLayout = []
                    Config.options.bar.layouts.middleLayout = []
                    Config.options.bar.layouts.rightLayout = []
                    Config.options.bar.vertical = false
                    Config.options.bar.bottom = false
                } else {
                    if (GlobalStates.previewBars.length !== 1) return
                    const entry = GlobalStates.previewBars[0]
                    const content = entry.item
                    const window = content.QsWindow.window
                    if (!window) return
                    check(entry.vertical === (stage % 2 === 1), "wrong bar orientation")
                    const framed = stage < 4
                    const startMargin = entry.vertical ? window.margins.top : window.margins.left
                    const endMargin = entry.vertical ? window.margins.bottom : window.margins.right
                    check(startMargin === (framed ? -10 : 0) && endMargin === startMargin,
                        "actual layer margins " + startMargin + " " + endMargin)
                    const span = entry.vertical ? window.height : window.width
                    const screenSpan = entry.vertical ? entry.monitor.height : entry.monitor.width
                    const expected = framed ? Math.max(0, (span-screenSpan)/2 + 10) : 0
                    check(Math.abs(content.frameEndInset - expected) < .001, "actual content inset")
                    check(content.frameEndInset >= 0, "negative content inset")
                    console.log("QA_FRAME_BAR", stage, entry.vertical, startMargin, endMargin, span, screenSpan, content.frameEndInset)
                    if (stage === 5) { console.log("QA_PASS_FRAME_BAR"); Qt.quit();return }
                    Config.options.bar.vertical = !entry.vertical
                    if (stage === 1) Config.options.bar.bottom = true
                    if (stage === 3) Config.options.bar.cornerStyle = 0
                }
                stage++
            } catch (e) { console.log("QA_FAIL_FRAME_BAR", stage, e.message); Qt.quit() }
        }
    }
}
