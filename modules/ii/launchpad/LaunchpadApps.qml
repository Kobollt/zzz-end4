import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Item {
    id: root

    property bool storageMode: GlobalStates.launchpadStorage


    property string searchQuery: ""
    readonly property int appCount: filteredApps.length
    property alias appGrid: appGrid

    property var filteredApps: {
        if (root.storageMode) return []
        var list = []
        var all = DesktopEntries.applications.values || []
        var q = searchQuery.trim().toLowerCase()
        for (var i = 0; i < all.length; ++i) {
            var app = all[i]
            if (!app) continue
            if (q.length === 0
                || (app.name && app.name.toLowerCase().indexOf(q) !== -1)
                || (app.genericName && app.genericName.toLowerCase().indexOf(q) !== -1)) {
                list.push(app)
            }
        }
        return list
    }

    onSearchQueryChanged: {
        if (searchQuery === "") {
            appGrid.positionViewAtBeginning()
        }
        appGrid.currentIndex = -1
    }

    function launchCurrent() {
        if (appGrid.currentIndex >= 0 && appGrid.currentIndex < root.filteredApps.length) {
            var app = root.filteredApps[appGrid.currentIndex]
            if (app && typeof app.execute === "function") {
                app.execute()
                GlobalStates.launchpadOpen = false
                GlobalStates.launchpadScreen = null
            }
        }
    }

    function moveCurrent(dx, dy) {
        if (root.filteredApps.length === 0) return

        var cols = appGrid.columns
        var rows = Math.ceil(root.filteredApps.length / cols)
        var oldIndex = appGrid.currentIndex
        if (oldIndex < 0) oldIndex = 0

        var oldX = oldIndex % cols
        var oldY = Math.floor(oldIndex / cols)

        var newX = oldX + dx
        var newY = oldY + dy

        if (newX < 0) { newX = 0; newY = Math.max(0, newY - 1) }
        if (newX >= cols) { newX = cols - 1; newY = Math.min(rows - 1, newY + 1) }
        if (newY < 0) newY = 0
        if (newY >= rows) newY = rows - 1

        var newIndex = newY * cols + newX
        if (newIndex >= root.filteredApps.length)
            newIndex = root.filteredApps.length - 1

        appGrid.currentIndex = newIndex
        appGrid.positionViewAtIndex(newIndex, GridView.Contain)
    }

    GridView {
        id: appGrid
        TouchpadScroll { view: appGrid }
        anchors.fill: parent
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        focus: true
        keyNavigationEnabled: false
        model: root.filteredApps

        property int columns: Math.max(1, Math.min(7, Math.floor(width / 124)))
        cellWidth: width / columns
        cellHeight: height / (height >= 360 ? 3 : 2)

        // Только стрелки и Enter. Tab обрабатывает родитель.
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.launchCurrent()
                event.accepted = true
            } else if (event.key === Qt.Key_Down) {
                if (root.filteredApps.length > 0) {
                    if (appGrid.currentIndex < 0) appGrid.currentIndex = 0
                    else root.moveCurrent(0, 1)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Up) {
                if (root.filteredApps.length > 0) {
                    if (appGrid.currentIndex < 0) appGrid.currentIndex = 0
                    else root.moveCurrent(0, -1)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Right) {
                if (root.filteredApps.length > 0) {
                    if (appGrid.currentIndex < 0) appGrid.currentIndex = 0
                    else root.moveCurrent(1, 0)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Left) {
                if (root.filteredApps.length > 0) {
                    if (appGrid.currentIndex < 0) appGrid.currentIndex = 0
                    else root.moveCurrent(-1, 0)
                }
                event.accepted = true
            }
        }

        delegate: Item {
            required property var modelData
            required property int index

            width: appGrid.cellWidth
            height: appGrid.cellHeight

            property bool isFocused: appGrid.currentIndex === index

            Item {
                id: card
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    top: parent.top
                    topMargin: 6
                }
                width: parent.width - 10
                height: parent.height - 11

                LaunchpadAppCard {
                    anchors.fill: parent
                    selected: isFocused
                    hovered: mouseArea.containsMouse
                    cornerRadius: ZzzStyle.menuRadius
                    normalColor: ZzzStyle.menuCard
                    hoverColor: ZzzStyle.menuHover
                    selectedColor: ZzzStyle.menuHighlight
                    labelColor: ZzzStyle.menuProfile
                    edgeColor: ZzzStyle.menuEdge
                    accent: ZzzStyle.accent
                    selectedLabelSolid: !ZzzStyle.legacy
                    selectedLabelInk: ZzzStyle.ink
                    italicLabels: ZzzStyle.legacy || ZzzStyle.arcade
                    paper: ZzzStyle.paper
                    appName: modelData.name || ""
                    bodyFont: ZzzStyle.body
                    displayFont: ZzzStyle.display
                    iconSource: AppSearch.iconSource(modelData.icon, modelData.id)
                    roundIcon: /(^|[.])syncsound(?:-personal)?(?:\.desktop)?$/i.test(String(modelData.id || ""))
                }
            }

            MouseArea {
                id: mouseArea
                anchors.fill: card
                acceptedButtons: Qt.LeftButton
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    appGrid.currentIndex = index
                    if (modelData && typeof modelData.execute === "function") {
                        modelData.execute()
                        GlobalStates.launchpadOpen = false
                        GlobalStates.launchpadScreen = null
                    }
                }
            }
        }
    }
}