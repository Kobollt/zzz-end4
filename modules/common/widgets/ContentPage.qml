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
    property real baseWidth: Math.min(780, Math.max(480, view.width - 2 * contentPadding))
    property bool forceWidth: false
    property real bottomContentPadding: 90
    property alias contentY: view.contentY
    readonly property alias contentHeight: view.contentHeight
    default property alias data: contentColumn.data
    implicitWidth: contentColumn.implicitWidth + scrollbarClearance

    function revealSetting(term) {
        function find(item) {
            if (!item.visible) return null
            if (item.title === term || item.text === term || item.mainText === term || item.buttonText === term || item.label === term)
                return item
            for (const child of item.children) {
                const match = find(child)
                if (match) return match
            }
            return null
        }
        const target = find(contentColumn)
        if (!target) return false
        const y = target.mapToItem(contentColumn, 0, 0).y
        view.contentY = Math.max(0, Math.min(y - 36, view.contentHeight - view.height))
        return true
    }

    StyledFlickable {
        id: view
        anchors { top: parent.top; bottom: parent.bottom; left: parent.left; right: parent.right; rightMargin: root.scrollbarClearance }
        clip: true
        contentHeight: contentColumn.implicitHeight + root.bottomContentPadding
        contentWidth: Math.max(width, contentColumn.width + 2 * root.contentPadding, contentColumn.implicitWidth + 2 * root.contentPadding)
        flickableDirection: Flickable.AutoFlickIfNeeded
        ScrollBar.horizontal: StyledScrollBar { policy: ScrollBar.AsNeeded }
        ScrollBar.vertical: StyledScrollBar {
            id: thumb
            parent: root
            x: view.width; y: 0
            width: root.scrollbarClearance; height: root.height
            z: 2
            leftPadding: 6; rightPadding: 6
            policy: ScrollBar.AsNeeded
        }
        ColumnLayout {
            id: contentColumn
            width: root.forceWidth ? root.baseWidth : Math.max(root.baseWidth, implicitWidth)
            anchors {
                top: parent.top
                left: parent.left
                leftMargin: Math.max(root.contentPadding, (view.width - contentColumn.width) / 2)
            }
            spacing: 30
        }
    }
}
