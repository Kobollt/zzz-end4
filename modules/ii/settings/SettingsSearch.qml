import QtQuick
import QtQuick.Controls
import Quickshell.Io
import "SettingsIndex.js" as Index
import qs.services
import qs.modules.common
import qs.modules.common.widgets

TextField {
    id: field
    required property var pages
    signal chosen(int pageIndex, string term, bool lockTab, string section)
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

    // Cache translated names when Options opens, before the first keystroke.
    property int revision: 0
    onTextChanged: results.currentIndex = 0
    Repeater {
        id: sources
        model: field.pages
        onItemAdded: field.revision++
        delegate: Item {
            id: source
            required property var modelData
            readonly property var labels: Index.read(file.text(), modelData.key)
            FileView {
                id: file
                path: decodeURIComponent(source.modelData.component.toString().replace(/^file:\/\//, ""))
                blockLoading: true
            }
        }
    }

    readonly property var catalog: {
        const rev = revision
        const rows = []
        const seen = new Set()
        for (let i = 0; i < pages.length; ++i) {
            const page = pages[i]
            const source = sources.itemAt(i)
            const entries = [{name: "", group: "", keys: [], target: "", lock: false}].concat(source ? source.labels : [])
            for (const entry of entries) {
                const group = Translation.tr(entry.group)
                const title = entry.name ? Translation.tr(entry.name) : page.name
                const tab = entry.lock ? Translation.tr("Lock Screen") : page.key === "lock" ? "SDDM" : page.name
                const context = group ? tab + "  /  " + group : tab
                const id = i + ":" + context + ":" + title
                if (seen.has(id)) continue
                seen.add(id)
                const terms = [title, context, page.name, page.key, entry.name, entry.group]
                const visibleTerms = Index.normalize(terms.join(" "))
                rows.push({page: i, term: Translation.tr(entry.target), group, lock: entry.lock,
                    name: title, context, label: Index.normalize(title), english: Index.normalize(entry.name),
                    visibleTerms, search: visibleTerms + " " + Index.normalize(entry.keys.join(" "))})
            }
        }
        return rows
    }
    function choose(i) {
        const item = results.model[i]
        if (!item) return
        text = ""
        focus = false
        chosen(item.page, item.term, item.lock, item.group)
    }
    Keys.onEscapePressed: text = ""
    Keys.onDownPressed: results.incrementCurrentIndex()
    Keys.onUpPressed: results.decrementCurrentIndex()
    onAccepted: choose(Math.max(0, results.currentIndex))

    Rectangle {
        y: field.height + 4
        anchors.right: parent.right
        width: Math.min(field.parent.width - 40, 440)
        height: Math.max(48, Math.min(312, field.parent.height - 60, results.contentHeight))
        visible: field.text.trim().length > 0 && field.activeFocus
        color: "#17171b"
        radius: 12
        ListView {
            id: results
            anchors.fill: parent
            clip: true
            TouchpadScroll { view: results }
            model: Index.search(field.catalog, field.text)
            onModelChanged: { currentIndex = count ? 0 : -1; positionViewAtBeginning() }
            delegate: ItemDelegate {
                required property var modelData
                required property int index
                width: results.width
                height: 52
                focusPolicy: Qt.NoFocus
                contentItem: Column {
                    spacing: 2
                    Text { width: parent.width; text: modelData.name; color: ZzzStyle.paper; font.bold: true; font.pixelSize: 15; elide: Text.ElideRight }
                    Text { width: parent.width; text: modelData.context; color: "#bcbcc2"; font.pixelSize: 12; elide: Text.ElideRight }
                }
                background: Rectangle { radius: 10; color: parent.hovered || parent.ListView.isCurrentItem ? "#37373e" : "transparent" }
                onClicked: field.choose(index)
            }
        }
        Text { anchors.centerIn: parent; visible: !results.count; color: ZzzStyle.paper; text: Translation.tr("No results") }
    }
}
