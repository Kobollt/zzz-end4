import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import "indicators"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root
    property string protectionMessage: ""
    property var indicatorScreen: null
    readonly property var focusedScreen: indicatorScreen ?? Brightness.focusedScreen
    property string currentIndicator: "volume"
    readonly property var indicatorItem: osdLoader.item?.indicator ?? null
    // Keep the layer surface and indicator alive through the exit. The old
    // Loader followed the requested boolean directly, destroying it in one frame.
    property real revealProgress: 0
    readonly property bool surfaceLoaded: osdLoader.active
    readonly property bool requestedOpen: GlobalStates.osdVolumeOpen
    property bool motionStarted: false

    function updateReveal() {
        if (requestedOpen) {
            // Newly created Wayland surfaces may take a frame to map. Delay
            // only the first entry until the panel exists; reverse in place.
            if (revealProgress <= 0 && !motionStarted) {
                Qt.callLater(() => { if (requestedOpen) startReveal(1); });
            } else {
                startReveal(1);
            }
        } else {
            osdTimeout.stop();
            startReveal(0);
        }
    }

    function startReveal(target) {
        revealAnimation.stop();
        if (revealProgress === target) {
            if (target === 0) finishReveal();
            return;
        }
        motionStarted = true;
        revealAnimation.from = revealProgress;
        revealAnimation.to = target;
        revealAnimation.duration = target > revealProgress ? 200 : 180;
        revealAnimation.easing.type = target > revealProgress ? Easing.OutCubic : Easing.InOutQuad;
        revealAnimation.start();
    }

    function finishReveal() {
        if (requestedOpen) return;
        motionStarted = false;
        root.protectionMessage = "";
        root.indicatorScreen = null;
    }

    onRequestedOpenChanged: updateReveal()
    Component.onCompleted: { if (requestedOpen) updateReveal(); }

    NumberAnimation {
        id: revealAnimation
        target: root
        property: "revealProgress"
        onFinished: { if (root.revealProgress <= 0) root.finishReveal(); }
    }

    Component { id: volumeComponent; VolumeIndicator {} }
    Component { id: brightnessComponent; BrightnessIndicator { displayScreen: root.focusedScreen } }
    Component { id: gammaComponent; GammaIndicator {} }

    function triggerOsd() {
        GlobalStates.osdVolumeOpen = true;
        osdTimeout.restart();
    }

    Timer {
        id: osdTimeout
        interval: Config.options.osd.timeout
        repeat: false
        running: false
        onTriggered: {
            GlobalStates.osdVolumeOpen = false;
        }
    }

    Connections {
        target: Brightness
        function onBrightnessChanged(screen) {
            root.indicatorScreen = screen;
            root.protectionMessage = "";
            root.currentIndicator = "brightness";
            root.triggerOsd();
        }
    }

    Connections {
        target: Hyprsunset
        function onGammaChangeAttempt() {
            root.protectionMessage = "";
            root.indicatorScreen = null;
            root.currentIndicator = "gamma";
            root.triggerOsd();
        }
    }

    Connections {
        // Listen to volume changes
        target: Audio.sink?.audio ?? null
        function onVolumeChanged() {
            if (!Audio.ready)
                return;
            root.indicatorScreen = null;
            root.protectionMessage = "";
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
        function onMutedChanged() {
            if (!Audio.ready)
                return;
            root.indicatorScreen = null;
            root.protectionMessage = "";
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
    }

    Connections {
        // Listen to protection triggers
        target: Audio
        function onSinkProtectionTriggered(reason) {
            root.protectionMessage = reason;
            root.indicatorScreen = null;
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
    }

    Loader {
        id: osdLoader
        active: root.requestedOpen || root.motionStarted || root.revealProgress > 0

        sourceComponent: PanelWindow {
            id: osdRoot
            color: "transparent"
            screen: root.focusedScreen
            readonly property var indicator: osdIndicatorLoader.item

            WlrLayershell.namespace: "quickshell:onScreenDisplay"
            WlrLayershell.layer: WlrLayer.Overlay
            anchors {
                top: !Config.options.bar.bottom
                bottom: Config.options.bar.bottom
            }
            mask: Region {
                item: osdValuesWrapper
            }

            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            margins {
                top: Appearance.sizes.barHeight
                bottom: Appearance.sizes.barHeight
            }

            implicitWidth: columnLayout.implicitWidth
            implicitHeight: columnLayout.implicitHeight
            visible: osdLoader.active

            ColumnLayout {
                id: columnLayout
                anchors.horizontalCenter: parent.horizontalCenter

                Item {
                    id: osdValuesWrapper
                    // Extra space for shadow
                    implicitHeight: contentColumnLayout.implicitHeight
                    implicitWidth: contentColumnLayout.implicitWidth
                    clip: true

                    MouseArea {
                        anchors.fill: parent
                        enabled: root.revealProgress >= 0.99 && root.requestedOpen
                        hoverEnabled: enabled
                        onEntered: GlobalStates.osdVolumeOpen = false
                    }

                    Column {
                        id: contentColumnLayout
                        anchors {
                            top: parent.top
                            left: parent.left
                            right: parent.right
                        }
                        spacing: 0
                        opacity: root.revealProgress
                        transform: Translate {
                            y: (Config.options.bar.bottom ? 1 : -1) * 9 * (1 - root.revealProgress)
                        }

                        Loader {
                            id: osdIndicatorLoader
                            sourceComponent: root.currentIndicator === "brightness" ? brightnessComponent
                                : root.currentIndicator === "gamma" ? gammaComponent : volumeComponent
                        }

                        Item {
                            id: protectionMessageWrapper
                            anchors.horizontalCenter: parent.horizontalCenter
                            implicitHeight: protectionMessageBackground.implicitHeight
                            implicitWidth: protectionMessageBackground.implicitWidth
                            visible: root.protectionMessage !== ""

                            StyledRectangularShadow {
                                target: protectionMessageBackground
                            }
                            Rectangle {
                                id: protectionMessageBackground
                                anchors.centerIn: parent
                                color: Appearance.m3colors.m3error
                                property real padding: 10
                                implicitHeight: protectionMessageRowLayout.implicitHeight + padding * 2
                                implicitWidth: protectionMessageRowLayout.implicitWidth + padding * 2
                                radius: Appearance.rounding.normal

                                RowLayout {
                                    id: protectionMessageRowLayout
                                    anchors.centerIn: parent
                                    MaterialSymbol {
                                        id: protectionMessageIcon
                                        text: "dangerous"
                                        iconSize: Appearance.font.pixelSize.hugeass
                                        color: Appearance.m3colors.m3onError
                                    }
                                    StyledText {
                                        id: protectionMessageTextWidget
                                        horizontalAlignment: Text.AlignHCenter
                                        color: Appearance.m3colors.m3onError
                                        wrapMode: Text.Wrap
                                        text: root.protectionMessage
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "osdVolume"

        function trigger() {
            root.indicatorScreen = null;
            root.currentIndicator = "volume";
            root.triggerOsd();
        }

        function hide() {
            GlobalStates.osdVolumeOpen = false;
        }

        function toggle() {
            if (GlobalStates.osdVolumeOpen) GlobalStates.osdVolumeOpen = false;
            else root.triggerOsd();
        }
    }
    CompositorGlobalShortcut {
        name: "osdVolumeTrigger"
        description: "Triggers volume OSD on press"

        onPressed: {
            root.indicatorScreen = null;
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
    }
    CompositorGlobalShortcut {
        name: "osdVolumeHide"
        description: "Hides volume OSD on press"

        onPressed: {
            GlobalStates.osdVolumeOpen = false;
        }
    }
}
