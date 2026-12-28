import QtQuick
import QtQuick.Controls
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

TextField {
    id: field
    required property var pages
    signal chosen(int pageIndex, string term, bool lockTab)
    placeholderText: Translation.tr("Search settings") + "   Ctrl+F"
    color: ZzzStyle.paper
    placeholderTextColor: "#ababaf"
    leftPadding: 16
    font.family: ZzzStyle.body
    background: Rectangle {
        radius: 18
        color: "#18181b"
        border.color: field.activeFocus ? ZzzStyle.accent : "#38383c"
    }
    Shortcut {
        sequence: "Ctrl+F"
        enabled: field.visible
        onActivated: { field.forceActiveFocus(); field.selectAll() }
    }

    // Read labels only on first search. Instantiating every page would start
    // external jobs, timers and device queries just to construct an index.
    property bool started: false
    property int revision: 0
    onTextChanged: {
        if (text.trim()) started = true
        results.currentIndex = 0
    }
    Repeater {
        id: sources
        model: field.started ? field.pages : []
        delegate: Item {
            required property var modelData
            property var labels: []
            FileView {
                path: modelData.component.toString().replace(/^file:\/\//, "")
                onLoaded: {
                    const lines = text().split("\n")
                    let lock = false
                    const entries = []
                    for (const line of lines) {
                        if (line.includes("visible: page.lockTab") && !line.includes("&&")) lock = true
                        const match = /\b(?:title|text|mainText|displayName|label|sectionTitle):\s*Translation\.tr\(["']([^"']+)["']\)/.exec(line)
                        if (match && match[1].length < 75 && !/%[0-9]/.test(match[1]))
                            entries.push({name: match[1], lock: lock})
                    }
                    labels = entries
                    field.revision++
                }
            }
        }
    }
    function choose(i) {
        const item = results.model[i]
        if (!item) return
        text = ""
        focus = false
        chosen(item.page, item.term, item.lock)
    }
    Keys.onEscapePressed: text = ""
    Keys.onDownPressed: results.incrementCurrentIndex()
    Keys.onUpPressed: results.decrementCurrentIndex()
    onAccepted: choose(Math.max(0, results.currentIndex))

    Rectangle {
        y: field.height + 4
        width: field.width
        height: Math.max(42, Math.min(252, results.contentHeight))
        visible: field.text.trim().length > 0 && field.activeFocus
        color: "#17171b"
        radius: 12
        ListView {
            id: results
            anchors.fill: parent
            clip: true
            TouchpadScroll { view: results }
            model: {
                const rev = field.revision
                const query = field.text.trim().toLowerCase()
                if (!query) return []
                const hits = []
                for (let i = 0; i < field.pages.length; ++i) {
                    const page = field.pages[i]
                    const seen = new Set()
                    const source = sources.itemAt(i)
                    const entries = [{name: "", lock: false}].concat(source ? source.labels : [])
                    for (const entry of entries) {
                        const term = entry.name ? Translation.tr(entry.name) : ""
                        const name = (entry.lock ? Translation.tr("Lock Screen") : page.name) + (term ? "   /   " + term : "")
                        if (seen.has(name) || !(name + " " + entry.name + " " + page.key + (page.key === "lock" && !entry.lock ? " sddm" : "")).toLowerCase().includes(query)) continue
                        seen.add(name)
                        hits.push({page: i, term: term, name: name, lock: entry.lock})
                    }
                }
                return hits
            }
            delegate: ItemDelegate {
                required property var modelData
                required property int index
                width: results.width
                height: 42
                focusPolicy: Qt.NoFocus
                contentItem: Text { text: modelData.name; color: ZzzStyle.paper; elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter }
                background: Rectangle { radius: 10; color: parent.hovered || parent.ListView.isCurrentItem ? "#37373e" : "transparent" }
                onClicked: field.choose(index)
            }
        }
        Text { anchors.centerIn: parent; visible: !results.count; color: ZzzStyle.paper; text: Translation.tr("No results") }
    }
}
