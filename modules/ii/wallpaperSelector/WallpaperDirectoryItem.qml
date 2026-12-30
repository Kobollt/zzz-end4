import QtQuick
import "WallpaperTileGeometry.js" as Geometry
import QtQuick.Layouts
import QtQuick.Window
import QtQuick.Shapes

import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services

MouseArea {
    id: root

    required property var fileModelData

    property bool isDirectory:
        fileModelData.fileIsDir

    property bool useThumbnail:
        !isDirectory
        && !root.isGif
        && (Images.isValidImageByName(
            fileModelData.fileName
        ) || root.isVideo)

    readonly property string fileExt: {
        const n = fileModelData.fileName || ""
        const parts = n.split('.')
        return parts.length > 1 ? parts.pop().toLowerCase() : ""
    }

    readonly property bool isVideo:
        !isDirectory
        && ["mp4", "webm", "mkv", "mov", "avi"].includes(root.fileExt)

    readonly property bool isGif:
        !isDirectory
        && root.fileExt === "gif"

    property bool selected: false
    property bool drawSelectionOutline: true
    property int itemIndex: 0
    property bool showLabel: true
    property bool prefetchThumbnail: true
    property bool thumbnailInViewport: true

    property bool featured: false

    property alias colBackground:
        backgroundFill.color

    property alias colText:
        wallpaperItemName.color

    readonly property color accent: ZzzStyle.accent

    property alias radius:
        rootRadius.radius

    signal activated()
    signal previewRequested()

    signal featureToggled(
        var fileModelData,
        bool featured
    )

    hoverEnabled: true

    acceptedButtons:
        Qt.LeftButton
        | Qt.RightButton

    property real slant: 0
    property real cornerRadius: 0

    onClicked: function(mouse) {
        if (mouse.button === Qt.RightButton) {
            return
        }

        if (
            GlobalStates.wallpaperSelectorTarget
            === "lockWall"
            || !Config.options.background.enableWallpaperPreview
        ) {
            root.activated()
        } else {
            root.previewRequested()
        }
    }

    // ПКМ
    onPressed: function(mouse) {
        if (mouse.button === Qt.RightButton) {
            root.featured = !root.featured

            root.featureToggled(
                root.fileModelData,
                root.featured
            )

            mouse.accepted = true
            return
        }
    }

    Item {
        id: card

        anchors.fill: parent

        Item {
            id: wallpaperContent
            anchors.fill: parent

            Rectangle {
                id: backgroundFill
                visible: false
                anchors.fill: parent

                color:
                    "#151515"
            }

            Loader {
                id: thumbnailLoader

                anchors.fill: parent

                active:
                    root.useThumbnail && root.prefetchThumbnail

                sourceComponent:
                    ThumbnailImage {
                        id: thumbnailImage
                        visible: false
                        generateThumbnail: true
                        generationPriority: root.thumbnailInViewport ? 1 : 0

                        sourcePath:
                            root.fileModelData.filePath

                        thumbnailSizeName: "xxx-large"
                        // Isolated generated cache key; do not delete or
                        // regenerate another application's thumbnails.
                        legacyCacheVariant: "zzz-wallpaper-v2-2560"
                        cacheVariant: "zzz-wallpaper-v3-1024"
                        thumbnailMaxSize: 1024

                        cache: false

                        fillMode:
                            Image.PreserveAspectCrop

                        clip: true

                        // Probe only: actual tile raster is bounded and
                        // loaded once from the generated cache thumbnail.
                        sourceSize.width: Math.max(256,Math.min(1024,Math.ceil(width*Screen.devicePixelRatio)))
                        sourceSize.height: -1


                    }
            }

            Loader {
                id: gifLoader
                visible: false
                active: root.isGif && root.prefetchThumbnail
                sourceComponent: Image {
                    source: Qt.resolvedUrl(root.fileModelData.filePath)
                    asynchronous: true
                    cache: false
                    sourceSize.width: 256
                }
            }

            WallpaperTilePaint {
                anchors.fill: parent
                sourceItem: root.isGif ? gifLoader.item : thumbnailLoader.item
                cornerRadius: root.cornerRadius
                slant: root.slant
                // The selected outline's outer edge is inset one logical px.
                // Keep the entire labelled raster just inside that edge:
                // otherwise its black caption/shadow leaks around the curve.
                contentInset: root.selected ? 1 + 1 / Math.max(1,Screen.devicePixelRatio) : 0
                backgroundColor: backgroundFill.color
                labelColor: ZzzStyle.ink
                showLabel: root.showLabel
                dimOpacity: root.selected ? .03 : root.containsMouse ? .08 : .30
            }

            // Use the installed Papirus full-size folder artwork rather than
            // a hand-drawn imitation. One warm, neutral variant is stable
            // on both the dark and selected mint tiles.
            Item {
                id: directoryIcon
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -11
                width: Math.min(96,Math.max(1,parent.width-root.slant-2*root.cornerRadius)*.82)
                height: width
                visible: root.isDirectory
                Image {
                    id: themeFolder
                    anchors.fill: parent
                    visible: parent.visible && status === Image.Ready
                    source: parent.visible ?  "file:///usr/share/icons/Papirus/64x64/places/folder-brown.svg" : ""
                    fillMode: Image.PreserveAspectFit
                    sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
                    smooth: true
                    cache: true
                }
                Image {
                    id: alternateFolder
                    anchors.fill: parent
                    visible: parent.visible && themeFolder.status === Image.Error && status === Image.Ready
                    source: parent.visible && themeFolder.status === Image.Error ? "file:///usr/share/icons/Adwaita/scalable/places/folder.svg" : ""
                    fillMode: Image.PreserveAspectFit
                    sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
                    smooth: true
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: directoryIcon.visible && themeFolder.status === Image.Error && alternateFolder.status === Image.Error
                    text: "folder"
                    iconSize: Math.min(84, directoryIcon.width)
                    color: root.selected ? ZzzStyle.ink : ZzzStyle.paper
                    fill: 1
                }
            }

            // =========================================
            // ИНДЕКС
            // =========================================

            StyledText {
                id: indexLabel

                anchors.left:
                    parent.left

                anchors.bottom:
                    parent.bottom

                anchors.leftMargin:
                    root.slant + 10

                anchors.bottomMargin: 8

                text: root.featured ? "★" : String(
                        root.itemIndex + 1
                    ).padStart(
                        2,
                        "0"
                    )
                color: root.featured ? ZzzStyle.accent : ZzzStyle.gold
                font.family: ZzzStyle.display
                font.pixelSize: 15

                font.weight:
                    Font.Black

                z: 30
            }

            // =========================================
            // НАЗВАНИЕ
            // =========================================

            StyledText {
                id: wallpaperItemName

                visible:
                    root.showLabel

                anchors.left:
                    parent.left

                anchors.right:
                    parent.right

                anchors.bottom:
                    parent.bottom

                anchors.leftMargin:
                    root.slant + 38

                anchors.rightMargin: Math.max(12, root.cornerRadius*.55 + 3)

                anchors.bottomMargin: 8
                clip: true

                text:
                    root.fileModelData.fileName

                color: root.selected ? ZzzStyle.accent : ZzzStyle.paper
                font.family: ZzzStyle.body
                font.italic: true

                font.pixelSize: 14

                font.weight:
                    Font.Black

                elide:
                    Text.ElideRight

                opacity: 1

                z: 30
            }
        }

        Canvas {
            id: cardOutline

            anchors.fill: parent

            z: 20

            antialiasing: true

            opacity:
                root.selected && root.drawSelectionOutline
                    ? 1
                    : 0

            onPaint: {
                var ctx = getContext("2d")

                ctx.clearRect(0,0,width,height)
                ctx.lineWidth = root.selected ? 9 : 2
                ctx.lineJoin = "miter"
                ctx.strokeStyle = root.selected ? ZzzStyle.accent : "#FFFFFF"
                Geometry.trace(ctx,width,height,root.slant,root.cornerRadius,ctx.lineWidth/2+1)

                ctx.stroke()
            }

            Component.onCompleted: {
                requestPaint()
            }

            onWidthChanged: {
                requestPaint()
            }

            onHeightChanged: {
                requestPaint()
            }

            Connections {
                target:
                    Appearance.colors

                function onColPrimaryChanged() {
                    cardOutline.requestPaint()
                }
            }

            Connections {
                target: root

                function onSelectedChanged() {
                    cardOutline.requestPaint()
                }

                function onContainsMouseChanged() {
                    cardOutline.requestPaint()
                }
            }
        }

        Canvas {
            id: accentLine

            anchors.fill: parent

            z: 21

            visible: false

            opacity:
                root.selected
                    ? 1
                    : 0.45

            onPaint: {
                var ctx = getContext("2d")

                var w = width
                var h = height
                var s = root.slant

                ctx.clearRect(
                    0,
                    0,
                    w,
                    h
                )

                ctx.beginPath()

                ctx.moveTo(
                    s + 1,
                    1
                )

                ctx.lineTo(
                    s + 5,
                    1
                )

                ctx.lineTo(
                    7,
                    h - 1
                )

                ctx.lineTo(
                    3,
                    h - 1
                )

                ctx.closePath()

                ctx.fillStyle =
                    ZzzStyle.accent

                ctx.fill()
            }

            Component.onCompleted: {
                requestPaint()
            }

            onWidthChanged: {
                requestPaint()
            }

            onHeightChanged: {
                requestPaint()
            }

            Connections {
                target:
                    Appearance.colors

                function onColPrimaryChanged() {
                    accentLine.requestPaint()
                }
            }
        }

        Rectangle {
            id: rootRadius

            visible: false

            radius:
                root.cornerRadius
        }
    }
}