import qs.modules.common.widgets
import qs.modules.common
import QtQuick
import QtQuick.Layouts
import qs.services

RowLayout {
    id: root
    spacing: 10
    Layout.leftMargin: 8
    Layout.rightMargin: 8

    property bool optionsStyle: false
    property string text: ""
    property string buttonIcon: ""
    property alias value: slider.value
    property alias stopIndicatorValues: slider.stopIndicatorValues
    property bool usePercentTooltip: true
    property real from: slider.from
    property real to: slider.to
    property real textWidth: 120
    property bool showLabel: true

    RowLayout {
        id: row
        visible: root.showLabel
        spacing: 10

        OptionalMaterialSymbol {
            id: iconWidget
            icon: root.buttonIcon
            iconSize: Appearance.font.pixelSize.larger
        }
        StyledText {
            id: labelWidget
            Layout.preferredWidth: root.textWidth
            text: root.text
            color: Appearance.colors.colOnSecondaryContainer
        }
    }
    StyledSlider {
        id: slider
        configuration: StyledSlider.Configuration.XS
        highlightColor: root.optionsStyle ? ZzzStyle.options.accent : Appearance.colors.colPrimary
        trackColor: root.optionsStyle ? ZzzStyle.options.controlSurface : Appearance.colors.colSecondaryContainer
        handleColor: root.optionsStyle ? ZzzStyle.options.accent : Appearance.colors.colPrimary
        dotColor: root.optionsStyle ? ZzzStyle.options.paper : Appearance.m3colors.m3onSecondaryContainer
        dotColorHighlighted: root.optionsStyle ? ZzzStyle.options.ink : Appearance.m3colors.m3onPrimary
        usePercentTooltip: root.usePercentTooltip
        value: root.value
        from: root.from
        to: root.to
    }
}