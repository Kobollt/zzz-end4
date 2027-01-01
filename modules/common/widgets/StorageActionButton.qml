import QtQuick
import QtQuick.Controls
import qs.modules.common

AbstractButton {
    id: root
    property string iconName: ""
    property real iconRotation: 0
    property string subtitle: ""
    property bool selected: false
    property bool compact: false
    property bool refined: false
    property string visualStyle: "normal" // Options navigation, profile, or utility
    readonly property bool optionsStyle: visualStyle !== "normal"
    readonly property var tokens: optionsStyle ? ZzzStyle.options : ZzzStyle
    property bool showChevron: true
    property bool motionEnabled: true
    property int iconPixelSize: refined ? 24 : 26
    property Component leadingArt: null
    property string toolTipText: ""
    // Use Qt's actual keyboard-focus modality; a click must not draw a
    // white frame merely because the control legitimately owns focus.
    property bool pointerFocused: false
    property bool keyboardInteracted: false
    readonly property bool keyboardFocusOutline: activeFocus && !pointerFocused && (visualFocus || keyboardInteracted)
    onActiveFocusChanged: if (!activeFocus) { pointerFocused = false; keyboardInteracted = false }
    onFocusReasonChanged: {
        if (focusReason === Qt.TabFocusReason || focusReason === Qt.BacktabFocusReason || focusReason === Qt.ShortcutFocusReason) {
            pointerFocused = false
            keyboardInteracted = true
        }
    }
    PointHandler {
        // Passive observer: preserve native click/touch/keyboard activation and
        // focus ownership, including clicking a button already tab-focused.
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onActiveChanged: if (active) { root.pointerFocused = true; root.keyboardInteracted = false }
    }
    Keys.onPressed: event => {
        root.pointerFocused = false
        root.keyboardInteracted = true
        event.accepted = false
    }
    hoverEnabled: true
    opacity: root.enabled ? 1 : 0.4
    focusPolicy: Qt.StrongFocus
    padding: 0
    implicitHeight: visualStyle === "profile" ? 64 : 56
    implicitWidth: compact ? 56 : 230
    Accessible.name: text
    Accessible.selected: selected
    HoverHandler { enabled: root.enabled; cursorShape: Qt.PointingHandCursor }
    StyledToolTip {
        extraVisibleCondition: false
        alternativeVisibleCondition: (root.hovered || root.keyboardFocusOutline) && (root.toolTipText !== "" || root.compact || title.truncated)
        text: root.toolTipText || (root.subtitle ? root.text + " · " + root.subtitle : root.text)
        delay: 350
    }
    background: StorageChoiceSurface {
        id: tile
        selected: root.selected
        optionsStyle: root.optionsStyle
        hovered: root.enabled && (root.hovered || root.down)
        hoverSelect: false
        pressed: root.enabled && root.down
        focusOutline: root.keyboardFocusOutline
        motionEnabled: root.motionEnabled
        restingColor: root.visualStyle === "profile" ? root.tokens.menuProfile : (root.visualStyle === "navigation" || root.visualStyle === "utility") ? "transparent" : "#e0303238"
        radius: root.visualStyle === "profile" ? (ZzzStyle.legacy ? 17 : root.tokens.menuRadius) : height/2
        border.width: focusOutline ? 2 : 1
        border.color: focusOutline ? root.tokens.paper : root.selected ? Qt.alpha(root.tokens.accent, 0.38) : (root.visualStyle === "navigation" || root.visualStyle === "utility") ? "transparent" : root.tokens.menuEdge
    }
    contentItem: Item {
        TextMetrics { id: utilityMetrics; font.family: root.tokens.body; font.pixelSize: 17; font.weight: Font.DemiBold; text: root.text }
        Item {
            id: leadingSlot
            readonly property real center: root.compact ? parent.width / 2 : root.visualStyle === "utility" ? Math.max(21,(parent.width - Math.min(utilityMetrics.width, parent.width - 44) - 42)/2 + 21) : 27
            x: center - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(42, parent.width)
            height: width
            Loader {
                anchors.fill: parent
                active: root.leadingArt !== null
                sourceComponent: root.leadingArt
            }
            Rectangle {
                anchors.centerIn: parent
                width: Math.min(37, parent.width); height: width; radius: width/2
                visible: root.visualStyle === "navigation"
                color: root.optionsStyle && !ZzzStyle.legacy ? root.tokens.controlSurface : "#35363c"
            }
            MaterialSymbol {
                anchors.centerIn: parent
                visible: root.leadingArt === null
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: root.iconName
                iconSize: root.iconPixelSize
                rotation: root.iconRotation
                color: root.visualStyle === "utility" ? root.tokens.accent : root.visualStyle === "navigation" ? (root.selected ? root.tokens.muted : root.tokens.paper) : tile.foreground
            }
        }
        Column {
            visible: !root.compact
            x: root.visualStyle === "utility" ? leadingSlot.x + leadingSlot.width : 58
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, parent.width - x - (root.showChevron ? (root.visualStyle === "profile" ? 36 : 46) : 10))
            spacing: 1
            Text {
                id: title
                width: parent.width
                height: 24
                verticalAlignment: Text.AlignVCenter
                text: root.text
                color: tile.foreground
                elide: Text.ElideRight
                font { family: root.tokens.body; pixelSize: root.visualStyle === "profile" ? 17 : root.refined ? 17 : 19; weight: root.selected ? Font.Black : Font.DemiBold; italic: root.selected || root.visualStyle === "profile" }
                minimumPixelSize: 13
                fontSizeMode: root.subtitle ? Text.FixedSize : Text.HorizontalFit
            }
            Text {
                visible: root.subtitle !== ""
                width: parent.width
                text: root.subtitle
                color: tile.secondaryForeground
                elide: Text.ElideRight
                font { family: root.tokens.body; pixelSize: 13; weight: root.visualStyle === "profile" ? Font.Medium : Font.DemiBold }
            }
        }
        MaterialSymbol {
            visible: !root.compact && root.showChevron
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: "chevron_right"
            iconSize: root.refined ? 22 : 28
            color: tile.foreground
        }
    }
}
