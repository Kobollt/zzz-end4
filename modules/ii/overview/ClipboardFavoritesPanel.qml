pragma ComponentBehavior: Bound

import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Layouts
import Quickshell

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

FocusScope {
    id: root

    property string searchQuery: ""
    property real panelWidth: 360
    property bool openingPresentation: false
    property bool decorationsReady: true
    readonly property var filteredFavorites: Cliphist.filteredFavorites(root.searchQuery)
    readonly property bool hasFavorites: root.filteredFavorites.length > 0

    signal returnFocusRequested()

    function focusFirstItem() {
        if (root.filteredFavorites.length === 0) return false;
        favoritesListView.currentIndex = 0;
        favoritesListView.positionViewAtIndex(0, ListView.Beginning);
        favoritesListView.forceActiveFocus();
        if (favoritesListView.currentItem)
            favoritesListView.currentItem.forceActiveFocus();
        return true;
    }

    implicitWidth: favoritesContent.implicitWidth + Appearance.sizes.elevationMargin * 2
    implicitHeight: favoritesContent.implicitHeight + Appearance.sizes.elevationMargin * 2

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            GlobalStates.overviewOpen = false;
            event.accepted = true;
        }
    }

    StyledRectangularShadow {
        target: favoritesContent
    }

    Rectangle {
        id: favoritesContent
        anchors {
            top: parent.top
            horizontalCenter: parent.horizontalCenter
            topMargin: Appearance.sizes.elevationMargin
        }
        clip: true
        implicitWidth: root.panelWidth
        implicitHeight: columnLayout.implicitHeight
        radius: 28
        color: Appearance.colors.colBackgroundSurfaceContainer

        Behavior on implicitHeight {
            enabled: GlobalStates.overviewOpen && !root.openingPresentation
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }

        ColumnLayout {
            id: columnLayout
            width: parent.width
            spacing: 0

            layer.enabled: visible && GraphicsInfo.api !== GraphicsInfo.Software
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: favoritesContent.width
                    height: favoritesContent.height
                    radius: favoritesContent.radius
                }
            }

            RowLayout {
                id: headerBar
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.rightMargin: 14
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                spacing: 8

                Item {
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                    implicitWidth: headerIcon.implicitWidth
                    implicitHeight: 40

                    MaterialShapeWrappedMaterialSymbol {
                        id: headerIcon
                        anchors.centerIn: parent
                        iconSize: Appearance.font.pixelSize.huge
                        shape: MaterialShape.Shape.Sunny
                        text: "star"
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("Favorites")
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnSurface
                }

                StyledText {
                    visible: Cliphist.favorites.length > 0
                    text: root.searchQuery.trim() !== ""
                        ? `${root.filteredFavorites.length}/${Cliphist.favorites.length}`
                        : `${Cliphist.favorites.length}`
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Appearance.colors.colOutlineVariant
            }

            Item {
                visible: root.filteredFavorites.length === 0
                Layout.fillWidth: true
                implicitHeight: emptyCol.implicitHeight + 36

                ColumnLayout {
                    id: emptyCol
                    anchors.centerIn: parent
                    spacing: 4

                    MaterialSymbol {
                        Layout.alignment: Qt.AlignHCenter
                        text: "star"
                        iconSize: Appearance.font.pixelSize.hugeass
                        color: Appearance.colors.colSubtext
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.searchQuery.trim() !== ""
                            ? Translation.tr("No matching favorites")
                            : Translation.tr("No favorites yet")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtext
                    }
                }
            }

            StyledListView {
                id: favoritesListView
                visible: root.filteredFavorites.length > 0
                Layout.fillWidth: true
                implicitHeight: Math.min(600, favoritesListView.contentHeight + topMargin + bottomMargin)
                clip: true
                cacheBuffer: 80
                topMargin: 10
                bottomMargin: 10
                spacing: 2
                animateAppearance: false
                model: root.filteredFavorites
                highlightMoveDuration: 100

                onCountChanged: {
                    if (favoritesListView.activeFocus) {
                        if (favoritesListView.count === 0) {
                            root.returnFocusRequested();
                        } else if (favoritesListView.currentIndex >= favoritesListView.count) {
                            favoritesListView.currentIndex = favoritesListView.count - 1;
                        }
                    }
                }

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Left || event.key === Qt.Key_Tab) {
                        root.returnFocusRequested();
                        event.accepted = true;
                    }
                }

                delegate: RippleButton {
                    id: favItem
                    required property var modelData
                    readonly property bool isImage: favItem.modelData?.type === "image"
                    readonly property string itemText: favItem.modelData?.text ?? ""
                    readonly property string displayText: favItem.modelData?.preview || favItem.itemText.replace(/\s+/g, " ").trim()

                    property int horizontalMargin: 10
                    property int buttonHorizontalPadding: 10
                    property int buttonVerticalPadding: 6
                    property bool keyboardDown: false
                    readonly property bool selected: favItem.hovered || favItem.activeFocus
                    property color colForeground: favItem.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.m3colors.m3onSurface

                    anchors.left: parent?.left
                    anchors.right: parent?.right
                    implicitHeight: rowLayout.implicitHeight + favItem.buttonVerticalPadding * 2
                    buttonRadius: Appearance.rounding.normal
                    colBackground: (favItem.down || favItem.keyboardDown) ? Appearance.colors.colPrimaryContainerActive :
                        (favItem.selected ? Appearance.colors.colPrimaryContainer : ColorUtils.transparentize(Appearance.colors.colPrimaryContainer, 1))
                    colBackgroundHover: Appearance.colors.colPrimaryContainer
                    colRipple: Appearance.colors.colPrimaryContainerActive

                    PointingHandInteraction {}

                    background {
                        anchors.fill: favItem
                        anchors.leftMargin: favItem.horizontalMargin
                        anchors.rightMargin: favItem.horizontalMargin
                    }

                    onClicked: {
                        GlobalStates.overviewOpen = false;
                        Cliphist.copyFavorite(favItem.modelData);
                    }

                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            favItem.keyboardDown = true;
                            favItem.clicked();
                            event.accepted = true;
                        }
                    }

                    Keys.onReleased: event => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            favItem.keyboardDown = false;
                            event.accepted = true;
                        }
                    }

                    RowLayout {
                        id: rowLayout
                        spacing: 10
                        anchors.fill: parent
                        anchors.leftMargin: favItem.horizontalMargin + favItem.buttonHorizontalPadding
                        anchors.rightMargin: favItem.horizontalMargin + favItem.buttonHorizontalPadding

                        ColumnLayout {
                            id: contentColumn
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 2

                            StyledText {
                                visible: favItem.isImage
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: favItem.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colSubtext
                                text: (favItem.modelData?.width > 0 && favItem.modelData?.height > 0)
                                    ? `${favItem.modelData.width}×${favItem.modelData.height}`
                                    : Translation.tr("Image")
                            }

                            RowLayout {
                                visible: !favItem.isImage
                                Layout.fillWidth: true
                                spacing: 6

                                Loader {
                                    visible: !favItem.isImage && favItem.itemText !== "" && favItem.itemText === Quickshell.clipboardText
                                    active: !favItem.isImage && favItem.itemText !== "" && favItem.itemText === Quickshell.clipboardText
                                    sourceComponent: Rectangle {
                                        implicitWidth: activeCheck.implicitHeight
                                        implicitHeight: activeCheck.implicitHeight
                                        radius: Appearance.rounding.full
                                        color: Appearance.colors.colPrimary
                                        MaterialSymbol {
                                            id: activeCheck
                                            anchors.centerIn: parent
                                            text: "check"
                                            font.pixelSize: Appearance.font.pixelSize.normal
                                            color: Appearance.m3colors.m3onPrimary
                                        }
                                    }
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    color: favItem.colForeground
                                    horizontalAlignment: Text.AlignLeft
                                    elide: Text.ElideRight
                                    text: favItem.displayText
                                }
                            }

                            Loader {
                                active: favItem.isImage
                                sourceComponent: Rectangle {
                                    id: imgWrapper
                                    readonly property int imgW: favItem.modelData?.width ?? 0
                                    readonly property int imgH: favItem.modelData?.height ?? 0
                                    readonly property real imgScale: (imgW > 0 && imgH > 0)
                                        ? Math.min(contentColumn.width / imgW, 140 / imgH, 1)
                                        : 1
                                    color: Appearance.colors.colLayer1
                                    radius: Appearance.rounding.small
                                    implicitWidth: imgW > 0 ? imgW * imgScale : Math.min(contentColumn.width, 180)
                                    implicitHeight: imgH > 0 ? imgH * imgScale : 90
                                    clip: true

                                    layer.enabled: favImage.status === Image.Ready
                                    layer.effect: OpacityMask {
                                        maskSource: Rectangle {
                                            width: imgWrapper.width
                                            height: imgWrapper.height
                                            radius: imgWrapper.radius
                                        }
                                    }

                                    StyledImage {
                                        id: favImage
                                        anchors.fill: parent
                                        source: root.decorationsReady && favItem.modelData?.imagePath ? Qt.resolvedUrl("file://" + favItem.modelData.imagePath) : ""
                                        fillMode: Image.PreserveAspectFit
                                        antialiasing: true
                                        sourceSize.width: imgWrapper.implicitWidth
                                        sourceSize.height: imgWrapper.implicitHeight
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: favItem.buttonVerticalPadding
                            Layout.bottomMargin: -favItem.buttonVerticalPadding
                            spacing: 4

                            RippleButton {
                                implicitHeight: 34
                                implicitWidth: 34
                                focusPolicy: Qt.NoFocus
                                colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                                colRipple: Appearance.colors.colSecondaryContainerActive

                                contentItem: Item {
                                    anchors.centerIn: parent
                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        text: "content_copy"
                                        font.pixelSize: Appearance.font.pixelSize.hugeass
                                        color: favItem.colForeground
                                    }
                                }

                                onClicked: Cliphist.copyFavorite(favItem.modelData)

                                StyledToolTip {
                                    text: Translation.tr("Copy")
                                }
                            }

                            RippleButton {
                                implicitHeight: 34
                                implicitWidth: 34
                                focusPolicy: Qt.NoFocus
                                colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                                colRipple: Appearance.colors.colSecondaryContainerActive

                                contentItem: Item {
                                    anchors.centerIn: parent
                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        text: "star"
                                        fill: 1
                                        font.pixelSize: Appearance.font.pixelSize.hugeass
                                        color: Appearance.colors.colPrimary
                                    }
                                }

                                onClicked: Cliphist.removeFavorite(favItem.modelData.id)

                                StyledToolTip {
                                    text: Translation.tr("Remove from favorites")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
