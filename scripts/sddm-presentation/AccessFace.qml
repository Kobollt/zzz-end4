import QtQuick
import QtQuick.Shapes
import "Components/Commons"
import "GearMask.js" as GearMask
import "AccessStrings.js" as AccessStrings

// Presentation only. Password text and authentication remain with the host.
Item {
    id: root
    property int count: 0
    property color accent
    property int spinTime: 285
    property real settle: 1
    property bool leaving: false
    property bool failed: false
    property bool shapes: true
    property bool reservePlayerSpace: false
    property int clockPlate: 2
    property bool usePhoto: true
    property string heading: "‹   ESC"
    property string prompt: ""
    property string username
    property url avatarPath
    property url equipmentPath
    property date currentTime: new Date()
    property string languageCode: Qt.locale().name
    readonly property var labels: AccessStrings.labels(languageCode)
    readonly property real presentedStep: turn.step
    readonly property real unit: Math.min(width / 1920, height / 1080)
    // Animate the split ratio so a resize never animates the screen coordinates.
    property real splitProgress: reservePlayerSpace ? 1 : 0
    Behavior on splitProgress {
        NumberAnimation { duration: 390; easing.type: Easing.InOutCubic }
    }
    readonly property real centerX: width * (0.5 - 0.225 * splitProgress)
    signal submit()
    signal back()
    onCountChanged: turn.moveTo(count)
    onFailedChanged: if (failed) wrongPasswordShakeAnim.restart()

    Rectangle {
        anchors.fill: parent
        opacity: root.splitProgress
        visible: opacity > 0
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#f508080a" }
            GradientStop { position: 0.32; color: "#d509090b" }
            GradientStop { position: 0.62; color: "#5909090c" }
            GradientStop { position: 1; color: "#1a09090c" }
        }
    }
    Item {
        width: parent.width; height: 210 * root.unit
        Text {
            anchors.left: parent.left; anchors.leftMargin: 57 * root.unit
            y: 26 * root.unit
            visible: root.heading.length > 0
            text: root.heading
            color: root.accent
            font { family: "Sans"; pixelSize: 24 * root.unit; weight: Font.Black; italic: true }
            MouseArea {
                anchors.fill: parent; anchors.margins: -12
                cursorShape: Qt.PointingHandCursor
                onClicked: root.back()
            }
        }
        ClockPlate {
            now: root.currentTime
            languageCode: root.languageCode
            unit: root.unit
            style: root.clockPlate
        }
    }

    // Keep contrast on bright wallpaper without shading the space around the gear.
    component AccessLabel: Text {
        id: label
        anchors.horizontalCenter: parent.horizontalCenter
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        style: Text.Outline
        styleColor: "#dc101015"
        Text {
            z: -1
            y: 2
            width: label.width
            text: label.text
            textFormat: Text.PlainText
            font: label.font
            horizontalAlignment: label.horizontalAlignment
            elide: label.elide
            color: "#b008080c"
            style: Text.Outline
            styleColor: "#8008080c"
        }
    }

    Item {
        id: consolePanel
        width: 840; height: 880
        scale: root.unit
        x: root.centerX - width / 2 - 60 * (1 - root.settle)
        y: parent.height / 2 - height / 2

        Item {
            id: passwordGear
            objectName: "passwordGear"
            clip: false
            transform: Translate { id: shake }
            SequentialAnimation {
                id: wrongPasswordShakeAnim
                NumberAnimation { target: shake; property: "x"; to: -14; duration: 50 }
                NumberAnimation { target: shake; property: "x"; to: 12; duration: 70 }
                NumberAnimation { target: shake; property: "x"; to: -6; duration: 55 }
                NumberAnimation { target: shake; property: "x"; to: 0; duration: 55 }
            }
            readonly property var masks: [
                MaterialShape.Shape.Clover4Leaf, MaterialShape.Shape.Arrow,
                MaterialShape.Shape.Pill, MaterialShape.Shape.SoftBurst,
                MaterialShape.Shape.Diamond, MaterialShape.Shape.ClamShell,
                MaterialShape.Shape.Pentagon, MaterialShape.Shape.Circle
            ]
            width: 610; height: width * 780 / 852
            anchors.horizontalCenter: parent.horizontalCenter
            y: 125
            scale: 0.76 * (0.8 + 0.2 * root.settle)
            rotation: (root.settle - 1) * 58 + turn.step * 60
            QtObject {
                id: turn
                Component.onCompleted: moveTo(root.count)
                property real step: 0
                property int count: 0
                function moveTo(next) {
                    if (next === count) return
                    const delta = next - count
                    count = next
                    spin.stop()
                    // Begin at the current rendered angle, including on
                    // the first keystroke and during a rapid reversal.
                    if (Math.abs(delta) > 1 || root.leaving) {
                        step = next
                        return
                    }
                    spin.from = step
                    spin.to = next
                    spin.duration = Math.max(70, Math.min(root.spinTime, root.spinTime * Math.abs(next-step)))
                    spin.start()
                }
            }
            NumberAnimation {
                id: spin
                target: turn
                property: "step"
                easing.type: Easing.InOutSine
            }
            Image {
                anchors.fill: parent
                source: root.equipmentPath
                mipmap: true
            }
            // One painted mask per physical bridge. Angular phase (not a
            // timer per keystroke) determines the ordinal and the lead fade.
            Repeater {
                model: GearMask.slots
                delegate: Item {
                    id: bridge
                    required property int index
                    objectName: "maskedBridge" + index
                    readonly property var maskState: GearMask.slotState(turn.step, index)
                    readonly property int shown: maskState.position
                    readonly property real level: maskState.opacity
                    readonly property real angle: (-90-index*60)*Math.PI/180
                    x: (parent.width-width)/2+157*Math.cos(angle)
                    y: (parent.height-height)/2+157*Math.sin(angle)
                    width: 45; height: 45
                    rotation: -passwordGear.rotation
                    opacity: level
                    scale: 0.7+0.3*level
                    Rectangle {
                        anchors.fill: parent
                        radius: width/2
                        color: "#f00b0a0b"
                        border.width: 2
                        border.color: bridge.maskState.current ? root.accent : "#595451"
                        MaterialShape {
                            anchors.centerIn: parent
                            shape: root.shapes ? passwordGear.masks[Math.max(0,bridge.shown-1)%passwordGear.masks.length] : MaterialShape.Shape.Circle
                            implicitSize: 29
                            // Do not morph a replaced ordinal over the old
                            // glyph; it is swapped once at the fade floor.
                            animation: NumberAnimation { duration: 0 }
                            color: bridge.maskState.current ? "#fff6e8" : root.accent
                        }
                    }
                }
            }
            Rectangle {
                id: avatarFrame
                objectName: "accessAvatar"
                anchors.centerIn: parent
                width: 186; height: 186; radius: 93
                color: "#ce08080a"; border.width: 7
                border.color: root.failed ? "#ff4646" : root.accent
                rotation: -passwordGear.rotation
                Canvas {
                    id: avatar
                    anchors.centerIn: parent
                    width: 168; height: width
                    visible: !root.failed && root.usePhoto
                    readonly property url path: root.avatarPath
                    property bool ready: false
                    function refresh() {
                        ready = false
                        if (!root.usePhoto || !path.toString()) return
                        if (isImageLoaded(path)) { ready = true; requestPaint() }
                        else loadImage(path)
                    }
                    Component.onCompleted: refresh()
                    onPathChanged: Qt.callLater(refresh)
                    Connections { target: root; function onUsePhotoChanged() { avatar.refresh() } }
                    Image {
                        id: original
                        source: root.usePhoto ? avatar.path : ""
                        visible: false
                        onStatusChanged: if (status === Image.Ready) avatar.requestPaint()
                    }
                    onImageLoaded: {
                        ready = isImageLoaded(path)
                        if (ready) requestPaint()
                    }
                    onPaint: {
                        if (!ready) return
                        const ctx = getContext("2d")
                        ctx.reset()
                        ctx.beginPath()
                        ctx.arc(width / 2, height / 2, width / 2, 0, Math.PI * 2)
                        ctx.clip()
                        const w = original.implicitWidth, h = original.implicitHeight
                        const size = Math.min(w,h)
                        if (size > 0) ctx.drawImage(path, (w-size)/2, (h-size)/2, size, size, 0, 0, width, height)
                    }
                }
                Text {
                    anchors.centerIn: parent
                    visible: root.failed || !root.usePhoto || !avatar.ready
                    text: root.failed ? "!" : root.username.slice(0, 2).toUpperCase()
                    color: "#fff9ed"
                    font { family: "Sans"; pixelSize: 68; weight: Font.Black; italic: true }
                }
            }
        }

        AccessLabel {
            objectName: "accessUsername"
            y: 639
            width: 600
            text: root.username
            color: "#fffaf2"
            font { family: "Sans"; pixelSize: 34; weight: Font.Black; italic: true }
        }
        AccessLabel {
            objectName: "accessPrompt"
            y: 697
            width: 740
            text: root.failed ? root.labels.failed : root.prompt || (root.count ? root.labels.submit : root.labels.password)
            color: root.failed ? "#ff7c76" : root.accent
            font { family: "Sans"; pixelSize: 24; italic: true; weight: Font.Bold }
        }
    }

}
