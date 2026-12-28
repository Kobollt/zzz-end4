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

        property int columns: Math.max(1, Math.min(7, Math.floor(width / 112)))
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

        Rectangle {
            anchors.fill: parent
            z: -1
            radius: 14
            // The dark menu print is intentionally visible between tiles and
            // when filtering down to only a few items; the tile faces stay opaque.
            color: "#0c090a0d"
            border.width: 1
            border.color: "#18FFFFFF"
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

                Rectangle {
                    id: iconBox
                    readonly property bool hot: mouseArea.containsMouse || isFocused
                    anchors.fill: parent
                    radius: 14
                    color: hot ? ZzzStyle.tile : ZzzStyle.panel
                    clip: true

                    // Визуальный фокус = цветная граница как при hover
                    border.width: hot ? 3 : 2
                    border.color: (mouseArea.containsMouse || isFocused)
                                  ? ZzzStyle.accent
                                  : ZzzStyle.line

                    Behavior on border.width { NumberAnimation { duration: 80 } }
                    Behavior on border.color { ColorAnimation { duration: 80 } }

                    Image {
                        id: appIcon
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -11
                        width: Math.min(56, parent.height - 38)
                        height: width
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        smooth: true
                        mipmap: true
                        source: AppSearch.iconSource(modelData.icon, modelData.id)
                    }

                    Text {
                        anchors.centerIn: appIcon
                        visible: appIcon.status === Image.Error || appIcon.status === Image.Null
                        text: (modelData.name || "?").slice(0, 2).toUpperCase()
                        color: ZzzStyle.paper
                        font { family: ZzzStyle.display; pixelSize: 28; italic: true }
                    }

                    Rectangle {
                        anchors {
                            left: parent.left
                            right: parent.right
                            bottom: parent.bottom
                            leftMargin: 3
                            rightMargin: 3
                            bottomMargin: 3
                        }
                        height: 24
                        radius: 8
                        color: iconBox.hot ? ZzzStyle.accent : ZzzStyle.ink
                    }

                    Text {
                        anchors {
                            left: parent.left
                            right: parent.right
                            bottom: parent.bottom
                            bottomMargin: 7
                            leftMargin: 6
                            rightMargin: 6
                        }
                        text: modelData.name || ""
                        color: iconBox.hot ? ZzzStyle.ink : ZzzStyle.paper
                        font.family: ZzzStyle.body
                        font.pixelSize: 13
                        font.bold: true
                        font.italic: true
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        horizontalAlignment: Text.AlignHCenter
                        z: 1
                    }
                }
            }

            MouseArea {
                id: mouseArea
                anchors.fill: parent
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