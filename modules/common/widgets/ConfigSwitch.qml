import qs.modules.common.widgets
import qs.modules.common
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

RippleButton {
    id: root
    property bool optionsStyle: false
    property string buttonIcon
    property alias iconSize: iconWidget.iconSize
    opacity: enabled ? 1 : optionsStyle ? 0.72 : 0.4
    colBackgroundHover: optionsStyle ? "#0cffffff" : "transparent"
    rippleEnabled: !optionsStyle
    buttonRadius: optionsStyle ? 14 : Appearance.rounding.small

    Layout.fillWidth: true
    Layout.minimumWidth: 0
    Layout.bottomMargin: optionsStyle ? 0 : 6
    implicitHeight: contentItem.implicitHeight + 8 
    font.pixelSize: optionsStyle ? 16 : Appearance.font.pixelSize.small
    font.weight: optionsStyle ? Font.Bold : Font.Normal
    font.family: optionsStyle ? ZzzStyle.options.body : Appearance.font.family.main
    font.italic: false
    
    onClicked: checked = !checked

    contentItem: RowLayout {
        spacing: 10
        OptionalMaterialSymbol {
            id: iconWidget
            icon: root.buttonIcon
            opacity: root.optionsStyle || root.enabled ? 1 : 0.4
            iconSize: Appearance.font.pixelSize.larger
        }
        StyledText {
            id: labelWidget
            Layout.fillWidth: true
            text: root.text
            wrapMode: Text.Wrap
            Layout.minimumWidth: 0
            font: root.font
            color: root.optionsStyle ? ZzzStyle.options.paper : Appearance.colors.colOnSecondaryContainer
            opacity: root.optionsStyle || root.enabled ? 1 : 0.4
        }
        StyledSwitch {
            id: switchWidget
            steady: root.optionsStyle
            activeColor: root.optionsStyle ? (root.enabled ? ZzzStyle.options.accent : ZzzStyle.options.menuHighlight) : Appearance.colors.colPrimaryContainer
            inactiveColor: root.optionsStyle ? ZzzStyle.options.controlSurface : Appearance.m3colors.m3surfaceBright
            // A single click owner keeps the thumb bound to the setting.
            focusPolicy: root.optionsStyle ? Qt.NoFocus : Qt.StrongFocus
            checkable: !root.optionsStyle
            down: root.down
            useShadowEffect: !root.optionsStyle
            thumbColor: root.optionsStyle ? (root.enabled && root.checked ? ZzzStyle.options.controlAccentThumb : ZzzStyle.options.controlThumb) : Appearance.colors.colPrimary
            Layout.fillWidth: false
            checked: root.checked
            onClicked: root.clicked()
        }
    }
}

