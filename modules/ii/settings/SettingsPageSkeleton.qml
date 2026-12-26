import QtQuick

// Shape-level placeholder for asynchronous page incubation. It is never a
// second page or a render layer; no text, commands, or controls are active.
Item {
    id: root
    property bool isQuick: false
    property bool motionEnabled: true
    property real phase: 0
    readonly property bool animating: shimmer.running
    clip: true

    NumberAnimation on phase {
        id: shimmer
        from: 0; to: 1
        duration: 1300
        loops: Animation.Infinite
        running: root.visible && root.motionEnabled
    }

    component Bone: Rectangle {
        color: "#26262a"
        radius: Math.min(12, height / 2)
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: Math.max(0, root.phase * 1.65 - .8); color: "#28282d" }
            GradientStop { position: Math.max(0, Math.min(1, root.phase * 1.65 - .475)); color: root.motionEnabled ? "#34343a" : "#28282d" }
            GradientStop { position: Math.max(0, Math.min(1, root.phase * 1.65 - .15)); color: "#28282d" }
        }
    }

    Item {
        id: scaffold
        x: 12; y: 8
        width: Math.max(1, root.width - 40)
        height: root.height - y
        readonly property real previewWidth: Math.min(420, width * .53)
        readonly property real rowStart: root.isQuick ? 350 : 68
        Bone { width: Math.min(scaffold.width * .42, 190); height: 22 }
        Bone { visible: root.isQuick; y: 30; width: scaffold.previewWidth; height: 280; radius: 16 }
        Repeater {
            model: root.isQuick ? 12 : 0
            Bone {
                required property int index
                readonly property real cellWidth: Math.max(1, (scaffold.width - scaffold.previewWidth - 16) / 3)
                x: scaffold.previewWidth + 6 + (index % 3) * (cellWidth + 5)
                y: 30 + Math.floor(index / 3) * 71.25
                width: cellWidth; height: 66.25
            }
        }
        Bone { y: scaffold.rowStart - 26; width: Math.min(scaffold.width * .28, 132); height: 18 }
        Repeater {
            model: root.isQuick ? 3 : 6
            Rectangle {
                required property int index
                y: scaffold.rowStart + 66 * index
                width: scaffold.width; height: 58
                radius: 14; color: "#1c1c20"
                Bone { x: 13; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22 }
                Bone { x: 45; anchors.verticalCenter: parent.verticalCenter; width: Math.min(parent.width * .37, 145); height: 14 }
                Bone { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter; width: 55; height: 24 }
            }
        }
    }
}
