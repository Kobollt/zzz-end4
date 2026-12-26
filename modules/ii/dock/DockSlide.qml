import QtQuick

QtObject {
    id: root
    required property bool shown
    required property bool reducedMotion
    property real progress: shown ? 1 : 0
    Behavior on progress {
        enabled: !root.reducedMotion
        NumberAnimation {
            duration: root.shown ? 270 : 230
            easing.type: root.shown ? Easing.OutCubic : Easing.InOutSine
        }
    }
}
