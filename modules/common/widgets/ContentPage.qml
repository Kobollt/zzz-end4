import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.modules.common
import qs.modules.common.widgets

Item {
    id: root
    // Reserve a physical lane outside the clipped scrolling viewport, even
    // when the thumb is hidden. Horizontal scrolling cannot move a row under it.
    property real scrollbarClearance: 16
    property real contentPadding: 10
    // Optional real contextual preview outside the scrolling settings lane.
    // Small logical viewports retain a bounded sticky footer instead of
    // forcing horizontally clipped cards or hiding the preview entirely.
    property Item stickyPreviewItem: null
    readonly property alias stickyPreviewContainer: previewPane
    readonly property bool stickySplit: !!stickyPreviewItem && width >= 535
    readonly property bool stickyCompact: !!stickyPreviewItem && !stickySplit
    readonly property real stickyPreviewWidth: stickySplit ? Math.min(364, Math.max(180, width * .36)) : width
    readonly property real stickyPreviewHeight: stickyCompact ? Math.min(170, height * .32) : height
    readonly property real settingsLaneWidth: view.width
    property real baseWidth: Math.min(900, Math.max(stickyPreviewItem ? 0 : 480, view.width - 2 * contentPadding))
    property bool forceWidth: false
    property real bottomContentPadding: 90
    property alias contentY: view.contentY
    readonly property alias contentHeight: view.contentHeight
    default property alias data: contentColumn.data
    implicitWidth: contentColumn.implicitWidth + scrollbarClearance

    // Search is a temporary view of the existing controls. Bind only visibility
    // and restore prior bindings (including dependencies and conditional rows).
    property var searchBindings: []
    Component {
        id: searchVisibility
        Binding { property: "visible"; value: false; restoreMode: Binding.RestoreBindingOrValue }
    }
    function clearSearchFilter() {
        for (const binding of searchBindings) {
            binding.when = false
            binding.destroy()
        }
        searchBindings = []
    }
    function hideForSearch(item) {
        const binding = searchVisibility.createObject(root, {target: item})
        if (binding) searchBindings.push(binding)
    }
    function ownSearchLabel(item, terms) {
        return [item.title, item.text, item.mainText, item.buttonText, item.label,
            item.placeholderText, item.sectionTitle].some(value => typeof value === "string" && terms.includes(value))
    }
    function containsSearchLabel(item, terms) {
        if (ownSearchLabel(item, terms)) return true
        for (const child of item.children ?? []) if (containsSearchLabel(child, terms)) return true
        return false
    }
    function setSearchFilter(matches) {
        clearSearchFilter()
        if (!matches?.length || matches.some(match => !match.group)) return
        const groups = [...new Set(matches.map(match => match.group))]
        const sections = []
        function collect(item) {
            if (item.searchSection === true) sections.push(item)
            for (const child of item.children ?? []) collect(child)
        }
        collect(contentColumn)
        // If a generated or conditional section cannot be mapped, keep the
        // page intact rather than claiming a control exists or showing nothing.
        if (!sections.some(section => groups.includes(section.title))) return
        for (const section of sections) {
            if (!groups.includes(section.title)) {
                // Do not hide parents of matching nested sections.
                if (!containsSearchLabel(section, groups)) hideForSearch(section)
                continue
            }
            const terms = matches.filter(match => match.group === section.title).map(match => match.term)
            if (terms.includes(section.title) || terms.includes("")) continue
            const children = [...section.searchContent.children]
            const matching = children.filter(child => containsSearchLabel(child, terms))
            if (!matching.length) continue
            for (const child of children) {
                if (!matching.includes(child)) {
                    hideForSearch(child)
                } else if (typeof child.searchRows === "function") {
                    const rows = child.searchRows()
                    const matchingRows = rows.filter(row => containsSearchLabel(row, terms))
                    if (matchingRows.length)
                        for (const row of rows) if (!matchingRows.includes(row)) hideForSearch(row)
                }
            }
        }
    }

    function revealSetting(term, section = "") {
        function find(item, heading = false) {
            if (!item.visible) return null
            if (heading ? item.title === section : (item.title === term || item.text === term
                    || item.mainText === term || item.buttonText === term || item.label === term
                    || item.placeholderText === term || item.sectionTitle === term))
                return item
            for (const child of item.children) {
                const match = find(child, heading)
                if (match) return match
            }
            return null
        }
        // The sticky pane is outside the scroll viewport but remains a real
        // searchable control target, e.g. Change wallpaper.
        const stickyTarget = stickyPreviewItem ? stickyPreviewItem.children.map(child => find(child)).find(Boolean) || find(stickyPreviewItem) : null
        if (stickyTarget) {
            const rect = stickyTarget.mapToItem(previewPane, 0, 0, stickyTarget.width, stickyTarget.height)
            previewMark.x = rect.x; previewMark.y = rect.y
            previewMark.width = rect.width; previewMark.height = Math.min(56, rect.height)
            previewFade.restart(); return true
        }
        const group = section ? find(contentColumn, true) : null
        const target = group ? find(group) || group : find(contentColumn)
        if (!target) return false
        const y = target.mapToItem(contentColumn, 0, 0).y
        view.contentY = Math.max(0, Math.min(y - 36, view.contentHeight - view.height))
        const rect = target.mapToItem(view.contentItem, 0, 0, target.width, target.height)
        mark.x = rect.x
        mark.y = rect.y
        mark.width = rect.width
        mark.height = Math.min(56, rect.height)
        fade.restart()
        return true
    }

    StyledFlickable {
        id: view
        anchors { top: parent.top; bottom: parent.bottom; left: parent.left; right: parent.right
            rightMargin: root.scrollbarClearance + (root.stickySplit ? root.stickyPreviewWidth + 10 : 0)
            bottomMargin: root.stickyCompact ? root.stickyPreviewHeight + 10 : 0
        }
        clip: true
        // The entire page used to revisit every section/row for every
        // touchpad sample, even if none was approaching the viewport.
        readonly property real optionsCullBandSize: 64
        readonly property real optionsCullBand: Math.floor(contentY / optionsCullBandSize) * optionsCullBandSize
        contentHeight: contentColumn.implicitHeight + root.bottomContentPadding
        contentWidth: root.stickyPreviewItem && root.forceWidth ? width : Math.max(width, contentColumn.width + 2 * root.contentPadding, contentColumn.implicitWidth + 2 * root.contentPadding)
        flickableDirection: Flickable.AutoFlickIfNeeded
        ScrollBar.horizontal: StyledScrollBar { policy: ScrollBar.AsNeeded }
        ScrollBar.vertical: StyledScrollBar {
            id: thumb
            parent: root
            x: view.width; y: 0
            width: root.scrollbarClearance; height: view.height
            z: 2
            leftPadding: 6; rightPadding: 6
            policy: ScrollBar.AsNeeded
        }
        Rectangle {
            id: mark
            opacity: 0
            color: ZzzStyle.options.accent
            radius: 10
            z: 5
            NumberAnimation { id: fade; target: mark; property: "opacity"; from: 0.26; to: 0; duration: 1100 }
        }
        ColumnLayout {
            id: contentColumn
            // Sections may skip drawing outside this viewport without changing
            // their layout or visibility bindings (settings search).
            readonly property Item optionsScrollViewport: view
            width: root.forceWidth ? root.baseWidth : Math.max(root.baseWidth, implicitWidth)
            anchors {
                top: parent.top
                left: parent.left
                leftMargin: Math.max(root.contentPadding, (view.width - contentColumn.width) / 2)
            }
            spacing: 30
        }
    }
    Item {
        id: previewPane
        parent: root
        objectName: "settingsStickyPreview"
        visible: !!root.stickyPreviewItem
        x: root.stickySplit ? root.width - width : 0
        y: root.stickyCompact ? root.height - height : 0
        width: root.stickyPreviewWidth
        height: root.stickyPreviewHeight
        clip: root.stickyCompact
        Rectangle {
            id: previewMark
            z: 20; opacity: 0; color: ZzzStyle.options.accent; radius: 10
            NumberAnimation { id: previewFade; target: previewMark; property: "opacity"; from: .24; to: 0; duration: 1100 }
        }
    }
    // Paint only over edges where content continues beyond the viewport.
    Repeater {
        model: 2
        Rectangle {
            required property int index
            width: view.width
            height: 16
            y: index ? view.height - height : 0
            rotation: index ? 180 : 0
            opacity: view.contentHeight > view.height && (index ? !view.atYEnd : !view.atYBeginning) ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 100 } }
            gradient: Gradient {
                GradientStop { position: 0; color: ZzzStyle.legacy ? "#70090a0d" : Qt.rgba(Appearance.material.background.r, Appearance.material.background.g, Appearance.material.background.b, .44) }
                GradientStop { position: 1; color: ZzzStyle.legacy ? "#00090a0d" : "transparent" }
            }
        }
    }
}
