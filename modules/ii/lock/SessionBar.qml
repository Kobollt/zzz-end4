import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import "AccessStrings.js" as AccessStrings

Rectangle {
    id: bar
    property color accent
    property string layoutCode
    property string languageCode: Qt.locale().name
    readonly property var labels: AccessStrings.labels(languageCode)
    property bool powerVisible: true
    property bool canShutdown: true
    property bool canRestart: true
    property bool showLanguage: true
    property bool intro: false
    property bool showSession: false
    property bool sessionOpen: false
    property bool sessionEnabled: true
    property string sessionName: labels.session || "Session"
    readonly property bool compact: showSession && width < 900
    readonly property int edgeMargin: compact ? 12 : 26
    signal chooseSession()
    signal changeLayout()
    signal shutdown()
    signal restart()
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    height: 70
    property url wallpaperSource: ""
    color: "#161618"
    clip: true
    Item {
        id: dockPrint
        objectName: "accessDockPrint"
        anchors.fill: parent
        readonly property real flank: Math.max(0, (width - Math.min(width * .12, 240)) / 2)
        Item {
            width: dockPrint.flank
            height: parent.height
            clip: true
            Image {
                objectName: "accessDockWallpaper"
                width: parent.width * 1.36
                height: width * 9/16
                x: parent.width * .17
                y: parent.height * .5 - height * .38
                source: bar.wallpaperSource
                asynchronous: true
                sourceSize.width: 1200
                fillMode: Image.PreserveAspectCrop
                opacity: .21
                layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
                layer.effect: MultiEffect { saturation: -1 }
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "#161618" }
                    GradientStop { position: .2; color: "#151517" }
                    GradientStop { position: .39; color: "#00101012" }
                    GradientStop { position: .59; color: "#00101012" }
                    GradientStop { position: 1; color: "#161618" }
                }
            }
        }
        Repeater {
            model: 2
            Item {
                required property int index
                width: 135; height: parent.height
                x: index ? parent.width-width : 0
                visible: dockPrint.flank > 520
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        width: 17; height: 150; rotation: 34
                        anchors.verticalCenter: parent.verticalCenter
                        x: 27 + index*28
                        color: "#12ffffff"
                    }
                }
            }
        }
        Rectangle { width: parent.width; height: 1; color: "#1fffffff" }
    }
    component ControlKey: Button {
        id: key
        property string symbol
        property color tint: bar.accent
        focusPolicy: Qt.NoFocus
        property bool iconOnly: bar.compact
        property int maxLabelWidth: 180
        TextMetrics { id: metrics; font: label.font; text: key.text }
        width: iconOnly ? 44 : Math.max(130, bar.showSession ? Math.min(maxLabelWidth, metrics.advanceWidth) + 60 : metrics.advanceWidth + 69)
        height: 44
        hoverEnabled: true
        HoverHandler { enabled: key.enabled; cursorShape: Qt.PointingHandCursor }
        opacity: enabled ? 1 : 0.4
        scale: down ? 0.95 : hovered ? 1.035 : 1
        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
        background: Rectangle {
            radius: 22
            color: key.hovered ? key.tint : "#121214"
            border.width: 2; border.color: key.hovered ? key.tint : "#434346"
            Behavior on color { ColorAnimation { duration: 105 } }
        }
        contentItem: Item {
            Rectangle {
                x: key.iconOnly ? (parent.width-width)/2 : 1; anchors.verticalCenter: parent.verticalCenter
                width: 32; height: 32; radius: 16
                color: key.hovered ? "#111113" : key.tint
                Text {
                    anchors.centerIn: parent
                    text: key.symbol
                    color: key.hovered ? key.tint : "#101011"
                    font { family: "Material Symbols Rounded"; pixelSize: 21 }
                }
            }
            Text {
                id: label
                x: 41; anchors.verticalCenter: parent.verticalCenter
                text: key.text
                visible: !key.iconOnly
                width: Math.max(0, parent.width-x)
                elide: Text.ElideRight
                color: key.hovered ? "#09090b" : "#f7f5ef"
                font { family: "Sans"; pixelSize: 15; weight: Font.Black; italic: true }
            }
        }
    }
    Row {
        anchors.left: parent.left; anchors.leftMargin: bar.edgeMargin
        anchors.verticalCenter: parent.verticalCenter
        visible: bar.powerVisible
        spacing: 9
        ControlKey { text: bar.labels.shutdown; symbol: "power_settings_new"; tint: "#ff6650"; enabled: bar.canShutdown; onClicked: bar.shutdown() }
        ControlKey { text: bar.labels.restart; symbol: "restart_alt"; enabled: bar.canRestart; onClicked: bar.restart() }
    }
    Row {
        objectName: "accessRightControls"
        anchors.right: parent.right; anchors.rightMargin: bar.edgeMargin
        anchors.verticalCenter: parent.verticalCenter
        spacing: 9
        ControlKey {
            visible: bar.showLanguage
            text: bar.layoutCode + "  ›"
            symbol: "keyboard"
            width: iconOnly ? 44 : bar.showSession ? 108 : Math.max(108, implicitWidth)
            onClicked: bar.changeLayout()
        }
        ControlKey {
            objectName: "accessSessionButton"
            visible: bar.showSession
            enabled: bar.sessionEnabled
            text: bar.sessionName + (bar.sessionOpen ? "  ▴" : "  ▾")
            symbol: "desktop_windows"
            maxLabelWidth: 156
            onClicked: bar.chooseSession()
        }
    }
}
