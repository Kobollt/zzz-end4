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
    property real uiScale: 1
    function dp(value) { return Math.max(1, Math.round(value * uiScale)) }
    readonly property bool compact: showSession && width < dp(900)
    readonly property int edgeMargin: dp(compact ? 12 : 26)
    signal chooseSession()
    signal changeLayout()
    signal shutdown()
    signal restart()
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    height: dp(70)
    property url wallpaperSource: ""
    // The CRT intro already fills the whole screen. Keep the system buttons
    // as overlays; drawing the login wallpaper dock here creates a strip
    // from a completely different scene at the bottom of the video.
    color: intro ? "transparent" : "#161618"
    clip: true
    Item {
        id: dockPrint
        objectName: "accessDockPrint"
        anchors.fill: parent
        visible: !bar.intro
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
        property string trailing: ""
        TextMetrics { id: metrics; font: label.font; text: key.text }
        readonly property real wantedWidth: iconOnly ? bar.dp(44) : Math.max(bar.dp(130), bar.showSession ? Math.min(bar.dp(maxLabelWidth), metrics.advanceWidth) + bar.dp(trailing ? 78 : 60) : metrics.advanceWidth + bar.dp(69))
        width: wantedWidth
        height: bar.dp(44)
        leftPadding: bar.dp(6)
        rightPadding: bar.dp(8)
        topPadding: bar.dp(5)
        bottomPadding: bar.dp(5)
        hoverEnabled: true
        ToolTip.visible: hovered && (iconOnly || label.truncated)
        ToolTip.text: key.text
        ToolTip.delay: 450
        HoverHandler { enabled: key.enabled; cursorShape: Qt.PointingHandCursor }
        opacity: enabled ? 1 : 0.4
        scale: down ? 0.95 : hovered ? 1.035 : 1
        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
        background: Rectangle {
            radius: height / 2
            color: key.hovered ? key.tint : "#121214"
            border.width: bar.dp(2); border.color: key.hovered ? key.tint : "#434346"
            Behavior on color { ColorAnimation { duration: 105 } }
        }
        contentItem: Item {
            Rectangle {
                x: key.iconOnly ? (parent.width-width)/2 : bar.dp(1); anchors.verticalCenter: parent.verticalCenter
                width: bar.dp(32); height: bar.dp(32); radius: width / 2
                color: key.hovered ? "#111113" : key.tint
                Text {
                    anchors.centerIn: parent
                    text: key.symbol
                    color: key.hovered ? key.tint : "#101011"
                    font { family: "Material Symbols Rounded"; pixelSize: bar.dp(21) }
                }
            }
            Text {
                id: label
                objectName: key.objectName ? key.objectName + "Label" : ""
                x: bar.dp(41); anchors.verticalCenter: parent.verticalCenter
                text: key.text
                visible: !key.iconOnly
                width: Math.max(0, parent.width-x-(arrow.visible ? arrow.width + bar.dp(5) : 0))
                elide: Text.ElideRight
                color: key.hovered ? "#09090b" : "#f7f5ef"
                font { family: "Sans"; pixelSize: bar.dp(15); weight: Font.Black; italic: true }
            }
            Text {
                id: arrow
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: key.trailing
                visible: !key.iconOnly && key.trailing !== ""
                color: label.color
                font { family: "Sans"; pixelSize: bar.dp(15); weight: Font.Bold }
            }
        }
    }
    Row {
        id: leftControls
        objectName: "accessLeftControls"
        anchors.left: parent.left; anchors.leftMargin: bar.edgeMargin
        anchors.verticalCenter: parent.verticalCenter
        visible: bar.powerVisible
        spacing: bar.dp(9)
        ControlKey { text: bar.labels.shutdown; symbol: "power_settings_new"; tint: "#ff6650"; enabled: bar.canShutdown; onClicked: bar.shutdown() }
        ControlKey { text: bar.labels.restart; symbol: "restart_alt"; enabled: bar.canRestart; onClicked: bar.restart() }
    }
    Row {
        objectName: "accessRightControls"
        anchors.right: parent.right; anchors.rightMargin: bar.edgeMargin
        anchors.verticalCenter: parent.verticalCenter
        spacing: bar.dp(9)
        ControlKey {
            id: layoutButton
            visible: bar.showLanguage
            text: bar.layoutCode
            trailing: "›"
            symbol: "keyboard"
            width: iconOnly ? bar.dp(44) : bar.showSession ? bar.dp(110) : Math.max(bar.dp(108), implicitWidth)
            onClicked: bar.changeLayout()
        }
        ControlKey {
            objectName: "accessSessionButton"
            visible: bar.showSession
            enabled: bar.sessionEnabled
            text: bar.sessionName
            trailing: bar.sessionOpen ? "▴" : "▾"
            symbol: "desktop_windows"
            maxLabelWidth: 230
            // Retain a readable session label even when the power controls
            // are compact, and clamp to the space left by the two rows.
            readonly property real available: Math.max(bar.dp(44), bar.width - 2 * bar.edgeMargin - (leftControls.visible ? leftControls.width + bar.dp(12) : 0) - (layoutButton.visible ? layoutButton.width + bar.dp(9) : 0))
            iconOnly: available < bar.dp(145)
            width: Math.min(wantedWidth, available)
            onClicked: bar.chooseSession()
        }
    }
}
