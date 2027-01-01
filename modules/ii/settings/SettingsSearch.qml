import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "SettingsIndex.js" as Index
import qs.services
import qs.modules.common
import qs.modules.common.widgets

TextField {
    id: field
    required property var pages
    signal chosen(var match)
    readonly property bool searching: text.trim().length > 0
    readonly property var matches: Index.search(catalog, text)
    property int currentIndex: -1
    readonly property var currentMatch: matches[currentIndex] ?? null
    rightPadding: searching ? 38 : 16
    placeholderText: Translation.tr("Search settings")
    color: ZzzStyle.options.paper
    placeholderTextColor: "#ababaf"
    leftPadding: 42
    MaterialSymbol {
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        text: "search"
        iconSize: 20
        color: ZzzStyle.options.muted
    }
    font.family: ZzzStyle.options.body
    background: Rectangle {
        radius: height / 2
        color: ZzzStyle.options.menuCard
        border.color: field.activeFocus ? ZzzStyle.options.accent : ZzzStyle.options.menuEdge
        Behavior on border.color { ColorAnimation { duration: 125 } }
    }
    // Cache translated names when Options opens, before the first keystroke.
    property int revision: 0
    Timer { id: refreshCatalog; interval: 0; onTriggered: field.revision++ }
    function sourceFile(component) {
        const url = component.toString()
        const prefix = "qs:@/qs/"
        if (url.startsWith(prefix)) return Quickshell.shellPath(decodeURIComponent(url.slice(prefix.length)))
        return decodeURIComponent(url.replace(/^file:\/\//, ""))
    }
    onMatchesChanged: {
        currentIndex = matches.length ? 0 : -1
        autoReveal.restart()
    }
    Timer {
        id: autoReveal
        interval: 100
        onTriggered: if (field.searching && field.currentMatch) field.chosen(field.currentMatch)
    }
    Repeater {
        id: sources
        model: field.pages
        onItemAdded: refreshCatalog.restart()
        onItemRemoved: refreshCatalog.restart()
        delegate: Item {
            id: source
            required property var modelData
            property bool loaded: false
            readonly property var labels: loaded ? Index.read(file.text(), modelData.key, WM.compositor) : []
            FileView {
                id: file
                // Quickshell resolves QML loads to qs:@/qs/... virtual URLs.
                // FileView needs the real on-disk source for the index.
                path: field.sourceFile(source.modelData.component)
                blockLoading: false
                onLoaded: { source.loaded = true; refreshCatalog.restart() }
                onLoadFailed: { source.loaded = false; refreshCatalog.restart() }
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
        if (!matches.length) return
        autoReveal.stop()
        currentIndex = Math.max(0, Math.min(matches.length - 1, i))
        chosen(currentMatch)
    }
    function move(delta) { choose(currentIndex + delta) }
    function clearSearch() {
        autoReveal.stop()
        text = ""
    }
    Keys.onEscapePressed: event => {
        if (searching) {
            clearSearch()
            event.accepted = true
        } else {
            // An empty search has nothing to cancel. Let Options handle Esc.
            event.accepted = false
        }
    }
    Keys.onDownPressed: if (searching) move(1)
    Keys.onUpPressed: if (searching) move(-1)
    onAccepted: if (searching) choose(Math.max(0, currentIndex))

    ToolButton {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 36; height: parent.height
        visible: field.searching
        focusPolicy: Qt.NoFocus
        onClicked: field.clearSearch()
        contentItem: MaterialSymbol { text: "close"; iconSize: 18; color: ZzzStyle.options.paper }
        background: Rectangle { radius: 16; color: parent.hovered ? (ZzzStyle.legacy ? "#38383c" : ZzzStyle.options.controlHover) : "transparent" }
    }
}
