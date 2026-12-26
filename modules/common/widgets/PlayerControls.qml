pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.models
import qs.modules.common.widgets
import qs.services
import qs.modules.common.functions
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

Item {
    id: root
    required property var player
    required property QtObject blendedColors
    required property string displayedArtFilePath
    required property real radius
    // The ordinary popup and lock/preview share this presentation. On a
    // secure surface avoid shader masks/ripple layers and never initiate media.
    property bool securePresentation: false
    property string unknownTitle: "Untitled"
    property string previousLabel: "Previous"
    property string nextLabel: "Next"
    property string playLabel: "Play"
    property string pauseLabel: "Pause"
    property string seekLabel: "Seek"
    property int seekEpoch: 0
    property var previousAction: () => root.player?.previous()
    property var nextAction: () => root.player?.next()
    property var toggleAction: () => root.player?.togglePlaying()
    property var seekAction: seconds => {
        if (root.player?.canSeek)
            root.player.position = seconds;
    }
    readonly property real duration: Number(root.player?.length ?? 0)
    readonly property real position: Number(root.player?.position ?? 0)
    readonly property bool validTimeline: Number.isFinite(duration) && duration > 0 && Number.isFinite(
                                              position) && position >= 0 && (!securePresentation || (!
                                                                                                     !root.player
                                                                                                     ?.lengthSupported
                                                                                                     && !!root.player
                                                                                                     ?.positionSupported))
    readonly property real progress: validTimeline ? Math.max(0, Math.min(1, position / duration)) : 0
    readonly property bool seekable: !!root.player?.canSeek && (!securePresentation || (!!root.player
                                                                                        ?.canControl
                                                                                        && validTimeline))
    signal toggleLyrics

    component TrackChangeButton: RippleButton {
        implicitWidth: 24
        implicitHeight: 24
        property var iconName
        property string actionLabel: ""
        objectName: iconName === "skip_previous" ? "mediaKey-previous" : iconName === "skip_next"
                                                   ? "mediaKey-next" : "mediaKey-lyrics"
        rippleEnabled: !root.securePresentation
        focusPolicy: root.securePresentation ? Qt.NoFocus : Qt.StrongFocus
        Accessible.name: actionLabel
        colBackground: ColorUtils.transparentize(root.blendedColors.colSecondaryContainer, 1)
        colBackgroundHover: root.blendedColors.colSecondaryContainerHover
        colRipple: root.blendedColors.colSecondaryContainerActive
        contentItem: MaterialSymbol {
            iconSize: Appearance.font.pixelSize.huge
            fill: 1
            horizontalAlignment: Text.AlignHCenter
            color: root.blendedColors.colOnSecondaryContainer
            text: iconName
            Behavior on color {
                animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 13
        spacing: 15

        Rectangle {
            id: artBackground
            Layout.fillHeight: true
            implicitWidth: height
            radius: Appearance.rounding.verysmall
            color: ColorUtils.transparentize(root.blendedColors.colLayer1, 0.5)

            layer.enabled: !root.securePresentation
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: artBackground.width
                    height: artBackground.height
                    radius: artBackground.radius + 6
                }
            }

            StyledImage {
                id: mediaArt
                property int size: parent.height
                anchors.fill: parent
                source: root.securePresentation ? "" : root.displayedArtFilePath
                fillMode: Image.PreserveAspectCrop
                cache: false
                antialiasing: true
                width: size
                height: size
                sourceSize.width: size
                sourceSize.height: size
            }
            // The secure card uses the same cover slot, no offscreen mask or
            // stale retained image. Source is a local-only URL from its host.
            Image {
                id: secureArt
                objectName: "lockMediaArt"
                anchors.fill: parent
                visible: root.securePresentation && status === Image.Ready
                source: root.securePresentation ? root.displayedArtFilePath : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: Math.max(1, Math.round(width * 2))
                sourceSize.height: Math.max(1, Math.round(height * 2))
                asynchronous: true
                retainWhileLoading: false
                cache: false
            }
            MaterialSymbol {
                anchors.centerIn: parent
                visible: root.securePresentation && secureArt.status !== Image.Ready
                iconSize: 44
                color: root.blendedColors.colSubtext
                text: "music_note"
            }
        }

        ColumnLayout {
            Layout.fillHeight: true
            spacing: 2

            StyledText {
                id: trackTitle
                objectName: "lockMediaTitle"
                Layout.fillWidth: true
                font.family: ZzzStyle.body
                font.variableAxes: ({})
                font.weight: Font.DemiBold
                font.pixelSize: Appearance.font.pixelSize.large
                color: root.blendedColors.colOnLayer0
                elide: Text.ElideRight
                text: StringUtils.cleanMusicTitle(root.player?.trackTitle) || root.unknownTitle
                textFormat: root.securePresentation ? Text.PlainText : Text.AutoText
                animateChange: !root.securePresentation
                animationDistanceX: 6
                animationDistanceY: 0
            }

            StyledText {
                id: trackArtist
                objectName: "lockMediaArtist"
                Layout.fillWidth: true
                font.family: ZzzStyle.body
                font.variableAxes: ({})
                font.weight: Font.Medium
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.blendedColors.colSubtext
                elide: Text.ElideRight
                text: root.player?.trackArtist
                textFormat: root.securePresentation ? Text.PlainText : Text.AutoText
                animateChange: !root.securePresentation
                animationDistanceX: 6
                animationDistanceY: 0
            }

            Item {
                Layout.fillHeight: true
            }

            Item {
                Layout.fillWidth: true
                implicitHeight: trackTime.implicitHeight + sliderRow.implicitHeight

                StyledText {
                    id: trackTime
                    anchors.bottom: sliderRow.top
                    anchors.bottomMargin: 5
                    anchors.left: parent.left
                    font.family: ZzzStyle.body
                    font.variableAxes: ({})
                    font.weight: Font.Medium
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: root.blendedColors.colSubtext
                    elide: Text.ElideRight
                    font.features: {
                        "tnum": 1
                    }
                    objectName: "lockMediaTime"
                    width: Math.max(0, parent.width - playPauseButton.width - 6)
                    text: root.securePresentation && !root.validTimeline ? "" :
                        StringUtils.friendlyTimeForSeconds(root.position) + " / " + StringUtils.friendlyTimeForSeconds(root.duration)
                }

                    RowLayout {
                        id: sliderRow
                        anchors {
                            bottom: parent.bottom
                            left: parent.left
                            right: parent.right
                        }

                        TrackChangeButton {
                            iconName: "skip_previous"
                            actionLabel: root.previousLabel
                            enabled: !root.securePresentation || (!!root.player?.canControl && !!root.player
                                                                  ?.canGoPrevious)
                            downAction: () => root.previousAction()
                        }

                        Item {
                            id: progressBarContainer
                            Layout.fillWidth: true
                            implicitHeight: Math.max(sliderLoader.implicitHeight,
                                                     progressBarLoader.implicitHeight)

                            Loader {
                                id: sliderLoader
                                anchors.fill: parent
                                active: root.seekable
                                sourceComponent: StyledSlider {
                                    id: seekSlider
                                    objectName: "lockMediaSeek"
                                    configuration: StyledSlider.Configuration.Wavy
                                    animateWave: !root.securePresentation
                                wavy: !root.securePresentation
                                    showValueTooltip: !root.securePresentation
                                    focusPolicy: root.securePresentation ? Qt.NoFocus : Qt.StrongFocus
                                    Accessible.name: root.seekLabel
                                    highlightColor: root.blendedColors.colPrimary
                                    trackColor: root.blendedColors.colSecondaryContainer
                                    handleColor: root.blendedColors.colPrimary
                                    live: !root.securePresentation
                                    property int dragEpoch: -1
                                    property real candidate: -1
                                    Binding {
                                        target: seekSlider
                                        property: "value"
                                        value: root.progress
                                        when: !root.securePresentation || !seekSlider.pressed
                                        restoreMode: Binding.RestoreNone
                                    }
                                    onPressedChanged: {
                                        if (!root.securePresentation)
                                            return;
                                        if (pressed) {
                                            dragEpoch = root.seekEpoch;
                                            candidate = -1;
                                        } else if (candidate >= 0 && dragEpoch === root.seekEpoch
                                                   && root.seekable) {
                                            root.seekAction(candidate * root.duration);
                                            candidate = -1;
                                        }
                                    }
                                    onMoved: {
                                        if (!root.securePresentation)
                                            root.seekAction(value * root.duration);
                                        else if (pressed && dragEpoch === root.seekEpoch)
                                            candidate = position;
                                    }
                                }
                            }

                            Loader {
                                id: progressBarLoader
                                anchors {
                                    verticalCenter: parent.verticalCenter
                                    left: parent.left
                                    right: parent.right
                                }
                                active: !root.seekable && (!root.securePresentation || root.validTimeline)
                                sourceComponent: StyledProgressBar {
                                    wavy: !root.securePresentation && root.player?.isPlaying
                                    highlightColor: root.blendedColors.colPrimary
                                    trackColor: root.blendedColors.colSecondaryContainer
                                    value: root.progress
                                }
                            }
                        }

                        TrackChangeButton {
                            iconName: "skip_next"
                            actionLabel: root.nextLabel
                            enabled: !root.securePresentation || (!!root.player?.canControl && !!root.player
                                                                  ?.canGoNext)
                            downAction: () => root.nextAction()
                        }

                        TrackChangeButton {
                            iconName: "lyrics"
                            visible: !root.securePresentation && !GlobalStates.sidebarRightOpen
                            downAction: () => root.toggleLyrics()
                        }
                    }

                    RippleButton {
                        id: playPauseButton
                        anchors.right: parent.right
                        anchors.bottom: sliderRow.top
                        anchors.bottomMargin: 5
                        property real size: 44
                        implicitWidth: size
                        implicitHeight: size
                        objectName: root.player?.isPlaying ? "mediaKey-pause" : "mediaKey-play"
                        enabled: !root.securePresentation || (!!root.player?.canControl && !!root.player
                                                              ?.canTogglePlaying)
                        rippleEnabled: !root.securePresentation
                        focusPolicy: root.securePresentation ? Qt.NoFocus : Qt.StrongFocus
                        Accessible.name: root.player?.isPlaying ? root.pauseLabel : root.playLabel
                        downAction: () => root.toggleAction()

                        buttonRadius: root.player?.isPlaying ? Appearance?.rounding.normal : size / 2
                        colBackground: root.player?.isPlaying ? root.blendedColors.colPrimary :
                                                                root.blendedColors.colSecondaryContainer
                        colBackgroundHover: root.player?.isPlaying ? root.blendedColors.colPrimaryHover :
                                                                     root.blendedColors.colSecondaryContainerHover
                        colRipple: root.player?.isPlaying ? root.blendedColors.colPrimaryActive :
                                                            root.blendedColors.colSecondaryContainerActive

                        contentItem: MaterialSymbol {
                            iconSize: Appearance.font.pixelSize.huge
                            fill: 1
                            horizontalAlignment: Text.AlignHCenter
                            color: root.player?.isPlaying ? root.blendedColors.colOnPrimary :
                                                            root.blendedColors.colOnSecondaryContainer
                            text: root.player?.isPlaying ? "pause" : "play_arrow"
                            Behavior on color {
                                animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(
                                               this)
                            }
                        }
                    }
                }
            }
        }
    }
