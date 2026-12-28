pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Native Niri IPC workspaces and windows in either layout. This is a real
// app/window map, not the Hyprland view or a synthetic screen capture.
Item {
    id: root
    required property var screen
    property string outputName: WM.activeWorkspace?.output ?? screen?.name ?? ""
    readonly property var workspaces: WM.ordinaryWorkspaces.filter(w => w.output === outputName).sort((a,b) => a.idx - b.idx)
    readonly property real previewScale: Math.max(0.01, Math.min(1, Config.options.overview.scale))
    readonly property bool niriStyle: Config.options.overview.style === "niri"
    readonly property bool centerIcons: Config.options.overview.centerIcons
    readonly property real cardWidth: Math.min((screen?.width ?? 1280) - 48, Math.max(148, (screen?.width ?? 1280) * previewScale))
    readonly property real cardHeight: Math.min((screen?.height ?? 800) * 0.62, Math.max(104, (screen?.height ?? 800) * previewScale))
    readonly property int cardGap: 10
    readonly property int activeIndex: workspaces.findIndex(ws => ws.is_active)
    // Niri's workspace axis is vertical. Keep the viewport below the search
    // bar and scroll the same live workspace cards instead of fabricating
    // slots or importing the Hyprland-only capture/drag machinery.
    readonly property real maximumPreviewHeight: Math.max(100, (screen?.height ?? 800) - 160)
    implicitWidth: niriStyle ? cardWidth + 20 : Math.min((screen?.width ?? 1280) - 24, workspaces.length * (cardWidth + cardGap) + 10)
    implicitHeight: niriStyle
        ? Math.min(maximumPreviewHeight, workspaces.length * (cardHeight + cardGap) + 10)
        : cardHeight + 20
    visible: workspaces.length > 0

    function windowsForWorkspace(wsId) {
        if (!root.workspaces.some(ws => ws.id === wsId)) return []
        return WM.windowList.filter(win => win.workspaceId === wsId)
    }
    function ordinaryNumber(wsId) {
        return root.workspaces.findIndex(ws => ws.id === wsId) + 1
    }
    function activateWorkspace(ws) {
        // Resolve the stable workspace id against the latest IPC snapshot.
        // The compositor receives its actual name/per-output index, never a
        // compact display number or the id itself.
        if (WM.focusOrdinaryWorkspace(ws.id)) GlobalStates.overviewOpen = false
    }
    function activateWindow(win) {
        WM.focusWindow(win.id)
        GlobalStates.overviewOpen = false
    }
    function showActiveWorkspace() {
        if (activeIndex >= 0) list.positionViewAtIndex(activeIndex, ListView.Center)
    }
    onActiveIndexChanged: Qt.callLater(showActiveWorkspace)
    onNiriStyleChanged: Qt.callLater(showActiveWorkspace)
    onWidthChanged: Qt.callLater(showActiveWorkspace)
    Component.onCompleted: Qt.callLater(showActiveWorkspace)

    Rectangle {
        anchors.fill: parent
        color: ZzzStyle.panel
        radius: 22
        border.color: ZzzStyle.line
    }
    ListView {
        id: list
        anchors.fill: parent
        anchors.margins: 10
        orientation: root.niriStyle ? ListView.Vertical : ListView.Horizontal
        spacing: root.cardGap
        model: root.workspaces
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        snapMode: ListView.SnapToItem
        TouchpadScroll { view: list; horizontal: !root.niriStyle }
        ScrollBar.horizontal: ScrollBar { policy: root.niriStyle ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded }
        ScrollBar.vertical: ScrollBar { policy: root.niriStyle ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }
        delegate: Rectangle {
            id: card
            required property var modelData
            readonly property var windows: root.windowsForWorkspace(modelData.id)
            width: root.cardWidth
            height: root.cardHeight
            radius: 16
            color: modelData.is_active ? "#253a38" : "#181e27"
            border.color: modelData.is_active ? ZzzStyle.accent : ZzzStyle.line
            border.width: modelData.is_active ? 2 : 1
            clip: true

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.activateWorkspace(card.modelData)
            }
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 5
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: card.modelData.name || String(root.ordinaryNumber(card.modelData.id))
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        color: card.modelData.is_active ? ZzzStyle.accent : ZzzStyle.paper
                        font { family: ZzzStyle.body; pixelSize: 13; weight: Font.Black }
                    }
                    Text {
                        text: String(card.windows.length)
                        color: ZzzStyle.muted
                        font { family: ZzzStyle.body; pixelSize: 11; bold: true }
                    }
                }
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Text {
                        anchors.centerIn: parent
                        visible: !card.windows.length
                        text: root.ordinaryNumber(card.modelData.id)
                        color: "#60ffffff"
                        font { family: ZzzStyle.display; pixelSize: Math.min(parent.height * 0.65, 60); italic: true; weight: Font.Black }
                    }
                    GridLayout {
                        anchors.fill: parent
                        columnSpacing: 4; rowSpacing: 4
                        columns: Math.max(1, Math.min(card.windows.length, Math.floor(width / 50)))
                        Repeater {
                            // Use the real window list, including off-screen tiled
                            // windows. Large workspaces remain readable with a count.
                            model: card.windows.slice(0, Math.max(1, parent.columns * Math.floor(parent.height / 34)))
                            delegate: Rectangle {
                                id: tile
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.minimumWidth: 0
                                Layout.minimumHeight: 0
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 1
                                radius: 9
                                color: hovered.hovered ? "#344351" : "#26303b"
                                border.color: modelData.focused ? ZzzStyle.accent : "#22ffffff"
                                clip: true
                                HoverHandler { id: hovered }
                                readonly property bool compact: width < 70 || height < 42
                                Item {
                                    anchors.fill: parent; anchors.margins: 4
                                    Image {
                                        id: appIcon
                                        source: AppSearch.windowIcon(tile.modelData.appId)
                                        asynchronous: true
                                        anchors.centerIn: root.centerIcons || tile.compact ? parent : undefined
                                        anchors.left: root.centerIcons || tile.compact ? undefined : parent.left
                                        anchors.top: root.centerIcons || tile.compact ? undefined : parent.top
                                        fillMode: Image.PreserveAspectFit
                                        width: Math.min(36, parent.width * 0.65, parent.height * 0.78)
                                        height: width
                                        sourceSize: Qt.size(48, 48)
                                    }
                                    Text {
                                        visible: !root.centerIcons && !tile.compact
                                        anchors.left: appIcon.right; anchors.leftMargin: 3
                                        anchors.right: parent.right; anchors.top: parent.top
                                        text: tile.modelData.title || tile.modelData.appId
                                        textFormat: Text.PlainText
                                        color: ZzzStyle.paper
                                        font { family: ZzzStyle.body; pixelSize: 11; bold: true }
                                        elide: Text.ElideRight
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                    onClicked: event => {
                                        if (event.button === Qt.MiddleButton) WM.closeWindow(tile.modelData.id)
                                        else root.activateWindow(tile.modelData)
                                    }
                                }
                                ToolTip.visible: hovered.hovered
                                ToolTip.text: tile.modelData.title || tile.modelData.appId
                            }
                        }
                    }
                }
            }
        }
    }
}
