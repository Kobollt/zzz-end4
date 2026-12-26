pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import qs.modules.common.models
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

Item {
    id: root

    property real cardWidth:     240
    property real buttonPadding: 5
    property real artMargin:     5

    property var player: MprisController.activePlayer

    property var    artUrl:      player?.trackArtUrl ?? ""
    property string trackTitle:  player?.trackTitle  ?? ""
    property string trackArtist: player?.trackArtist ?? ""
    property bool   isPlaying:   player?.isPlaying   ?? false
    property bool   hasTrack:    trackTitle.length > 0

    property string artDownloadLocation: Directories.coverArt
    property string artFileName:         Qt.md5(artUrl)
    property string artFilePath:         `${artDownloadLocation}/${artFileName}`
    property bool   artDownloaded:       false

    property string displayedArtFilePath: {
        if (!root.artDownloaded) return ""
        if (root.artUrl.startsWith("file://")) return root.artUrl
        return Qt.resolvedUrl(artFilePath)
    }

    property color artDominantColor: ColorUtils.mix(
        colorQuantizer?.colors[0] ?? Appearance.colors.colPrimary,
        Appearance.colors.colPrimaryContainer,
        0.8)

    property QtObject blendedColors: AdaptedMaterialScheme {
        color: root.artDominantColor
    }

    onArtFilePathChanged: {
        if (!root.artUrl || root.artUrl.length === 0) {
            root.artDominantColor = Appearance.m3colors.m3secondaryContainer
            root.artDownloaded = false
            return
        }

        if (root.artUrl.startsWith("file://")) {
            root.artDownloaded = true
            return
        }

        artDownloader.targetFile  = root.artUrl
        artDownloader.artFilePath = root.artFilePath
        root.artDownloaded = false
        artDownloader.running = true
    }

    Process {
        id: artDownloader
        property string targetFile:  root.artUrl
        property string artFilePath: root.artFilePath
        command: ["bash", "-c",
            `[ -f ${artFilePath} ] || curl -sSL '${targetFile}' -o '${artFilePath}'`]
        onExited: { root.artDownloaded = true }
    }

    ColorQuantizer {
        id: colorQuantizer
        source: root.displayedArtFilePath
        depth: 0
        rescaleSize: 1
    }

    visible:        root.hasTrack
    implicitWidth:  root.hasTrack ? root.cardWidth : 0
    implicitHeight: parent?.height ?? 46

    Behavior on implicitWidth {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    StyledRectangularShadow {
        target: card
    }

    Rectangle {
        id: card
        anchors.fill:         parent
        anchors.topMargin:    Appearance.sizes.hyprlandGapsOut
        anchors.bottomMargin: Appearance.sizes.hyprlandGapsOut
        anchors.leftMargin:   Appearance.sizes.hyprlandGapsOut
        anchors.rightMargin:  Appearance.sizes.hyprlandGapsOut - 2
        radius: Appearance.sizes.dockRadius
        color:  "transparent"

        layer.enabled: true
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width:  card.width
                height: card.height
                radius: card.radius
            }
        }

        Rectangle {
            anchors.fill: parent
            color: ColorUtils.applyAlpha(root.blendedColors.colLayer0, 0.85)
            z: 0
        }

        Image {
            id: blurredArt
            anchors.fill: parent
            source: root.displayedArtFilePath
            fillMode: Image.PreserveAspectCrop
            cache: false
            antialiasing: true
            asynchronous: true
            z: 1
            layer.enabled: true
            layer.effect: MultiEffect {
                blurEnabled: true
                blurMax: 60
                blur: 0.6
                saturation: 0.15
            }
        }

        Rectangle {
            anchors.fill: parent
            color: ColorUtils.transparentize("#0D0F12", 0.55)
            z: 2
        }

        RowLayout {
            width:  card.width
            height: card.height
            clip:   true
            spacing: 8
            z: 3

            Rectangle {
                id: artRect
                Layout.alignment:  Qt.AlignVCenter
                Layout.leftMargin: root.artMargin + 2
                implicitWidth:     32
                implicitHeight:    32
                color:  ColorUtils.transparentize(root.blendedColors.colLayer1, 0.6)
                radius: Appearance.sizes.dockRadius - 1

                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width:  artRect.width
                        height: artRect.height
                        radius: artRect.radius
                    }
                }

                StyledImage {
                    anchors.fill: parent
                    source: root.displayedArtFilePath
                    fillMode: Image.PreserveAspectCrop
                    cache: false
                    antialiasing: true
                    sourceSize.width:  artRect.width
                    sourceSize.height: artRect.height
                }
            }

            ColumnLayout {
                Layout.fillWidth:  true
                Layout.fillHeight: true
                spacing: -1

                Item { Layout.fillHeight: true }

                StyledText {
                    Layout.fillWidth: true
                    text: root.trackArtist.toUpperCase()
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.letterSpacing: 0.8
                    color: Appearance.colors.colDockSubtext
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: StringUtils.cleanMusicTitle(root.trackTitle) || "Untitled"
                    font.pixelSize: Appearance.font.pixelSize.small + 1
                    font.weight: 600
                    color: Appearance.colors.colDockText
                    elide: Text.ElideRight
                }

                Item { Layout.fillHeight: true }
            }

            RowLayout {
                Layout.rightMargin: 4
                Layout.alignment:   Qt.AlignVCenter
                spacing: 3

                Rectangle {
                    implicitWidth:  22
                    implicitHeight: 22
                    radius: Appearance.sizes.dockRadius - 1
                    color: root.isPlaying
                        ? Appearance.colors.colDockAccent
                        : ColorUtils.transparentize(Appearance.colors.colDockSubtext, 0.25)
                    border.color: root.isPlaying
                        ? Appearance.colors.colDockAccent
                        : ColorUtils.transparentize(Appearance.colors.colDockSubtext, 0.4)
                    border.width: 1

                    Behavior on color {
                        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                    }
                    Behavior on border.color {
                        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.player?.togglePlaying()
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: root.isPlaying ? "pause" : "play_arrow"
                        iconSize: Appearance.font.pixelSize.normal
                        fill: 1
                        color: root.isPlaying
                            ? "#0D0F12"
                            : Appearance.colors.colDockText
                    }
                }

                Rectangle {
                    implicitWidth:  22
                    implicitHeight: 22
                    radius: Appearance.sizes.dockRadius - 1
                    color: ColorUtils.transparentize(Appearance.colors.colDockSubtext, 0.15)
                    border.color: ColorUtils.transparentize(Appearance.colors.colDockSubtext, 0.3)
                    border.width: 1

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.player?.next()
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: "skip_next"
                        iconSize: Appearance.font.pixelSize.normal
                        fill: 1
                        color: Appearance.colors.colDockText
                    }
                }
            }
        }
    }
}
