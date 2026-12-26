import QtQuick
import "../../modules/ii/dock" as Dock

// Inert representative overlay: no production services, actual motion and accent.
Item {
    id: scene
    width: 900; height: 600
    property string variant: "options"
    property real phase: 0
    property bool testPhase: false
    property alias running: motion.running
    property alias progress: motion.progress
    property alias enterDuration: motion.enterDuration
    property alias exitDuration: motion.exitDuration
    function setPhase(value) {
        if (!motion.requested) motion.requested = true
        motion.driver.pause()
        motion.progress = value
    }
    Dock.DockOverlayMotion { id: motion; variant: scene.variant }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient { GradientStop { position:0; color:"#3b5165" } GradientStop { position:1; color:"#101724" } }
    }
    Rectangle {
        anchors.fill: parent
        opacity: motion.backdropOpacity
        color: "#98080a0d"
    }
    Rectangle {
        id: panel
        width: scene.variant === "storage" ? 410 : scene.variant === "more" ? 510 : scene.variant === "wallpapers" ? 848 : 738
        height: scene.variant === "storage" ? 486 : scene.variant === "more" ? 374 : scene.variant === "wallpapers" ? 558 : 490
        x: scene.variant === "storage" ? 45 : (parent.width-width)/2
        y: (parent.height-height)/2
        opacity: motion.surfaceOpacity
        scale: motion.surfaceScale
        transform: Translate { x: motion.offsetX; y: motion.offsetY }
        radius: 20; color:"#242429"; border.color:"#5d616b"; border.width:1; clip:true
        Text { x:24; y:18; text: scene.variant.toUpperCase(); color:"#f6f5ee"; font.family:"Blast"; font.pixelSize:30; font.italic:true; font.weight:Font.Black }
        Rectangle { x:24; y:68; width:parent.width-48; height:3; radius:1; color:"#44474f" }
        Repeater {
            model: scene.variant === "more" ? 6 : 5
            Rectangle {
                required property int index
                x: 24 + (scene.variant === "more" || scene.variant === "wallpapers" ? index%3 * ((panel.width-48)/3) : 0)
                y: 90 + (scene.variant === "more" || scene.variant === "wallpapers" ? Math.floor(index/3) * ((panel.height-104)/2) : index*((panel.height-112)/5))
                width: scene.variant === "more" || scene.variant === "wallpapers" ? (panel.width-48)/3-10 : panel.width-48
                height: scene.variant === "more" || scene.variant === "wallpapers" ? (panel.height-104)/2-12 : (panel.height-112)/5-8
                radius: 10; color:index===0?"#687e46":"#34343a"
                Text { anchors.centerIn: parent; text:["One", "Two", "Three", "Four", "Five", "Six"][parent.index]; font.pixelSize:18; color:"#f6f5ee" }
            }
        }
    }
    Dock.DockOverlayAccent { anchors.fill: parent; motion: motion; accent:"#bce775"; z:5 }
}
