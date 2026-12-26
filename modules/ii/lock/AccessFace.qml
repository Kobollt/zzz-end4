import QtQuick
import QtQuick.Shapes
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
    readonly property real presentedLead: turn.lead
    readonly property real unit: Math.min(width / 1920, height / 1080)
    // Animate the split ratio so a resize never animates the screen coordinates.
    property real splitProgress: reservePlayerSpace ? 1 : 0
    Behavior on splitProgress {
        NumberAnimation { duration: 390; easing.type: Easing.InOutCubic }
    }
    readonly property real centerX: width * (0.5 - 0.225 * splitProgress)
    // Used by the settings demo to keep avatar taps passive too.
    function containsAvatar(x, y) {
        const p = avatarFrame.mapFromItem(root, x, y)
        const dx = p.x - avatarFrame.width / 2
        const dy = p.y - avatarFrame.height / 2
        return dx*dx + dy*dy <= Math.pow(avatarFrame.width / 2, 2)
    }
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
                hoverEnabled: true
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
            width: 610; height: width * 780 / 852
            anchors.horizontalCenter: parent.horizontalCenter
            y: 125
            scale: 0.76 * (0.8 + 0.2 * root.settle)
            rotation: (root.settle - 1) * 58 + turn.step * 60
            QtObject {
                id: turn
                Component.onCompleted: moveTo(root.count)
                property real step: 0
                property real lead: 1
                property int count: 0
                function moveTo(next) {
                    if (next === count) return
                    const delta = next - count
                    count = next
                    spin.stop()
                    const targetLead = delta > 0 ? 1 : 0
                    // A reset of the field must clear all six visual slots
                    // immediately, without replaying a long series of rotations.
                    if (Math.abs(delta) > 1 || root.leaving || next === 0 && step > 1.2) {
                        anticipationMotion.stop()
                        lead = targetLead
                        step = next
                        return
                    }
                    if (Math.abs(lead-targetLead) > .001 && (!anticipationMotion.running || anticipationMotion.to !== targetLead)) {
                        anticipationMotion.stop()
                        anticipationMotion.from = lead
                        anticipationMotion.to = targetLead
                        anticipationMotion.start()
                    } else if (Math.abs(lead-targetLead) <= .001) {
                        anticipationMotion.stop()
                        lead = targetLead
                    }
                    // Begin at the rendered angle, including rapid reversal.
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
            NumberAnimation {
                id: anticipationMotion
                target: turn
                property: "lead"
                duration: 115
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
                    readonly property var maskState: GearMask.slotState(turn.step, index, turn.lead)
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
                        Shape {
                            objectName: "maskedGlyph" + bridge.index
                            anchors.centerIn: parent
                            width: 29; height: 29
                            visible: bridge.shown > 0
                            // One small native path; a replacement swaps
                            // geometry once at the fade floor, no morph or layer.
                            ShapePath {
                                strokeWidth: -1
                                fillColor: bridge.maskState.current ? "#fff6e8" : root.accent
                                PathSvg { path: GearMask.glyphPath(bridge.shown, root.shapes) }
                            }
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

        Text {
            id: usernameLabel
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            style: Text.Outline
            styleColor: "#dc101015"
            objectName: "accessUsername"
            y: 639
            width: 600
            text: root.username
            color: "#fffaf2"
            font { family: "Sans"; pixelSize: 34; weight: Font.Black; italic: true }
            Text {
                z: -1
                y: 2
                width: usernameLabel.width
                text: usernameLabel.text
                textFormat: Text.PlainText
                font: usernameLabel.font
                horizontalAlignment: usernameLabel.horizontalAlignment
                elide: usernameLabel.elide
                color: "#b008080c"
                style: Text.Outline
                styleColor: "#8008080c"
            }
        }
        Text {
            id: promptLabel
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            style: Text.Outline
            styleColor: "#dc101015"
            objectName: "accessPrompt"
            y: 697
            width: 740
            text: root.failed ? root.labels.failed : root.prompt || (root.count ? root.labels.submit : root.labels.password)
            color: root.failed ? "#ff7c76" : root.accent
            font { family: "Sans"; pixelSize: 24; italic: true; weight: Font.Bold }
            Text {
                z: -1
                y: 2
                width: promptLabel.width
                text: promptLabel.text
                textFormat: Text.PlainText
                font: promptLabel.font
                horizontalAlignment: promptLabel.horizontalAlignment
                elide: promptLabel.elide
                color: "#b008080c"
                style: Text.Outline
                styleColor: "#8008080c"
            }
        }
    }

}
