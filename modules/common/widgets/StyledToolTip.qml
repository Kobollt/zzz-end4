import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ToolTip {
    id: root
    property bool extraVisibleCondition: true
    property bool alternativeVisibleCondition: false

    readonly property bool internalVisibleCondition: (extraVisibleCondition && (parent.hovered === undefined || parent?.hovered)) || alternativeVisibleCondition
    // Positive popup margins let Qt clamp the panel to the current window.
    // Keep it off the hovered item to avoid covering adjacent controls.
    margins: 8
    y: parent ? parent.height + 5 : 0
    verticalPadding: 8
    horizontalPadding: 13
    background: null
    font {
        family: ZzzStyle.body
        variableAxes: Appearance.font.variableAxes.main
        pixelSize: 14
        weight: Font.DemiBold
        hintingPreference: Font.PreferNoHinting // Prevent shaky text
    }

    delay: 0
    visible: internalVisibleCondition
    
    contentItem: StyledToolTipContent {
        id: contentItem
        font: root.font
        text: root.text
        shown: root.internalVisibleCondition
        horizontalPadding: root.horizontalPadding
        verticalPadding: root.verticalPadding
    }
}
