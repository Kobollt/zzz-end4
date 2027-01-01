import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

ContentSubsection {
    id: root

    property string sectionTitle
    property var layout
    property var getWidgetName: (id) => id
    property var tryCrossLaneDrop: (index, x, y) => false
    property var getWidgetIcon: (id) => "widgets"
    property var availableWidgets: []
    property var onUpdate: (list) => {}

    title: sectionTitle
    Layout.fillWidth: true
    Layout.leftMargin: 0
    Layout.topMargin: 2

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Item {
            Layout.fillWidth: true
            implicitHeight: itemFlow.implicitHeight

            Flow {
                id: itemFlow
                anchors.fill: parent
                spacing: 5

                Repeater {
                    id: itemRepeater
                    model: root.layout

                    delegate: SelectionGroupButton {
                        required property var modelData
                        required property int index
                        enableImplicitWidthAnimation: false
                        enableImplicitHeightAnimation: false
                        isDragging: dragHandler.active
                        leftmost: true; rightmost: true
                        buttonIcon: root.getWidgetIcon(modelData)
                        trailingIcon: "close"
                        StyledToolTip { text: Translation.tr("Drag to rearrange. Click to remove.") }
                        buttonText: root.getWidgetName(modelData)
                        toggled: dragHandler.active
                        colText: toggled ? ZzzStyle.options.ink : ZzzStyle.options.paper
                        colBackground: "#393a40"
                        colBackgroundHover: ZzzStyle.options.controlHover
                        colBackgroundToggled: ZzzStyle.options.accent

                        DragHandler {
                            id: dragHandler
                            target: null

                            property bool wasDragging: false
                            function findNewIndex(dragX, dragY) {
                                let newIndex = index
                                let minDist = Infinity

                                for (let i = 0; i < itemRepeater.count; i++) {
                                    if (i === index) continue
                                    const child = itemRepeater.itemAt(i)
                                    if (!child) continue
                                    const childCenter = child.mapToItem(null, child.width / 2, child.height / 2)
                                    const dx = dragX - childCenter.x
                                    const dy = dragY - childCenter.y
                                    const dist = Math.sqrt(dx * dx + dy * dy)
                                    if (dist < minDist) {
                                        minDist = dist
                                        newIndex = i
                                    }
                                }
                                return newIndex
                            }

                            onActiveChanged: {
                                if (active) { wasDragging = true; return }
                                if (wasDragging) {
                                    wasDragging = false
                                    dropIndicator.visible = false
                                    dropIndicator.targetIndex = -1
                                    const dragX = dragHandler.centroid.scenePosition.x
                                    const dragY = dragHandler.centroid.scenePosition.y
                                    if (root.tryCrossLaneDrop(index, dragX, dragY)) return
                                    const at = root.mapFromItem(null, dragX, dragY)
                                    if (!root.contains(at)) return
                                    const newIndex = findNewIndex(dragX, dragY)
                                    if (newIndex !== index) {
                                        let list = root.layout.slice()
                                        const item = list.splice(index, 1)[0]
                                        list.splice(newIndex, 0, item)
                                        root.onUpdate(list)
                                    }
                                }
                            }

                            onCentroidChanged: {
                                if (!active) return
                                const dragX = dragHandler.centroid.scenePosition.x
                                const dragY = dragHandler.centroid.scenePosition.y
                                const newIndex = findNewIndex(dragX, dragY)

                                if (newIndex !== index) {
                                    const refChild = itemRepeater.itemAt(newIndex)
                                    if (refChild) {
                                        const refLocal = refChild.mapToItem(itemFlow, 0, 0)
                                        dropIndicator.x = newIndex < index
                                            ? refLocal.x - 5
                                            : refLocal.x + refChild.width + 1
                                        dropIndicator.y = refLocal.y
                                        dropIndicator.height = refChild.height
                                        dropIndicator.visible = true
                                        dropIndicator.targetIndex = newIndex
                                    }
                                } else {
                                    dropIndicator.visible = false
                                    dropIndicator.targetIndex = -1
                                }
                            }
                        }

                        onClicked: {
                            let list = root.layout.slice()
                            list.splice(index, 1)
                            root.onUpdate(list)
                        }
                    }
                }
            }

            Rectangle {
                id: dropIndicator
                property int targetIndex: -1
                visible: false
                width: 3
                height: 32
                radius: 2
                color: Appearance.colors.colPrimary

                Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Behavior on y { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 150 } }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: -4
                    width: 8; height: 8; radius: 4
                    color: Appearance.colors.colPrimary
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: -4
                    width: 8; height: 8; radius: 4
                    color: Appearance.colors.colPrimary
                }
            }
        }

        RippleButton {
            objectName: "barLayoutAddWidget"
            Layout.rightMargin: 8
            implicitWidth: 34
            implicitHeight: 34
            buttonRadius: 17
            colBackground: dropdown.dropdownOpen ? ZzzStyle.options.accent : "#424349"
            colBackgroundHover: ZzzStyle.options.controlHover
            contentItem: MaterialSymbol {
                text: dropdown.dropdownOpen ? "remove" : "add"
                iconSize: 21
                color: dropdown.dropdownOpen ? ZzzStyle.options.ink : ZzzStyle.options.paper
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            Layout.alignment: Qt.AlignVCenter
            Accessible.name: Translation.tr("Add widget")
            onClicked: dropdown.dropdownOpen = !dropdown.dropdownOpen
        }
    }

    Item {
        id: dropdown
        Layout.fillWidth: true
        Layout.topMargin: 5
        objectName: "barLayoutDropdown"
        visible: implicitHeight > 0
        readonly property bool choicesReady: dropdownLoader.status === Loader.Ready
        implicitHeight: dropdownOpen && choicesReady ? dropdownLoader.item.implicitHeight + 8 : 0
        opacity: dropdownOpen && choicesReady ? 1 : 0
        clip: true

        property bool dropdownOpen: false

        Behavior on implicitHeight {
            animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this)
        }
        Behavior on opacity {
            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
        }

        // A closed add-menu previously instantiated all of the available
        // widget buttons in each of the three bar sections. Incubate only
        // when requested and retain until both exit animations have ended.
        Loader {
            id: dropdownLoader
            objectName: "barLayoutDropdownLoader"
            anchors.top: parent.top
            anchors.topMargin: 4
            width: parent.width
            active: dropdown.dropdownOpen || dropdown.implicitHeight > 0.001 || dropdown.opacity > 0.001
            asynchronous: true
            sourceComponent: Rectangle {
                id: dropdownRect
                implicitHeight: dropdownFlow.implicitHeight + 16
                color: "transparent"
                radius: Appearance.rounding.large

                Flow {
                    id: dropdownFlow
                    anchors { fill: parent; margins: 8 }
                    spacing: 5
                    Repeater {
                        model: root.availableWidgets
                        delegate: SelectionGroupButton {
                            objectName: "barLayoutAvailableWidget"
                            required property var modelData
                            enableImplicitWidthAnimation: false
                            enableImplicitHeightAnimation: false
                            leftmost: true; rightmost: true
                            colText: ZzzStyle.options.paper
                            colBackground: "#393a40"
                            colBackgroundHover: ZzzStyle.options.controlHover
                            buttonText: modelData.name
                            buttonIcon: modelData.icon ?? ""
                            onClicked: {
                                let list = root.layout.slice()
                                list.push(modelData.id)
                                root.onUpdate(list)
                                const keepOpen = ["visualizer", "divisor"]
                                if (!keepOpen.includes(modelData.id)) {
                                    Qt.callLater(() => { dropdown.dropdownOpen = false })
                                }
                            }
                        }
                    }
                    StyledText {
                        visible: root.availableWidgets.length === 0
                        text: Translation.tr("No widgets available")
                        color: Appearance.colors.colSubtext
                        font.pixelSize: Appearance.font.pixelSize.small
                    }
                }
            }
        }
    }
}
