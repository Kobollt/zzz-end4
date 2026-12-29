import QtQuick

// A private overlay background, not the desktop wallpaper. The mounted image
// is retained for exit; only Options opts into a bounded warm artwork cache.
Item {
    id: root
    required property var motion
    property url artworkSource
    property bool active: true
    property bool retainArtwork: false
    property int decodeWidth: 2560
    // Only use this for opaque artwork that contains the exact scrim.
    // While loading or on failure, retain the original background/fallback.
    property bool precompositedArtwork: false
    readonly property bool opaqueArtReady: precompositedArtwork && backdrop.status === Image.Ready && backdrop.opacity === 1
    property color darken: "#78080a0c"
    readonly property bool artReady: !active || backdrop.status === Image.Ready || backdrop.status === Image.Error

    visible: active && motion.mounted
    opacity: motion.backdropOpacity

    Rectangle {
        anchors.fill: parent
        color: "#101215"
        visible: !root.opaqueArtReady
    }
    Image {
        id: backdrop
        anchors.fill: parent
        source: root.active && (root.retainArtwork || root.motion.mounted) ? root.artworkSource : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: root.retainArtwork
        sourceSize.width: root.decodeWidth
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { enabled: root.retainArtwork && root.motion.mounted && !root.motion.reducedMotion; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        smooth: true
    }
    Rectangle {
        anchors.fill: parent
        color: root.darken
        visible: root.darken.a > 0 && !root.opaqueArtReady
    }
}
