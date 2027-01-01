import qs.modules.common.widgets
import qs.modules.common
import QtQuick
import QtQuick.Layouts

RowLayout {
    id: root
    property bool optionsStyle: false
    property string text: ""
    property string icon
    property alias value: spinBoxWidget.value
    property alias stepSize: spinBoxWidget.stepSize
    property alias from: spinBoxWidget.from
    property alias to: spinBoxWidget.to
    spacing: 10
    Layout.leftMargin: 8
    Layout.rightMargin: 8

    RowLayout {
        spacing: 10
        OptionalMaterialSymbol {
            icon: root.icon
            opacity: root.enabled ? 1 : root.optionsStyle ? 0.72 : 0.4
        }
        StyledText {
            id: labelWidget
            wrapMode: Text.Wrap
            Layout.minimumWidth: 0
            Layout.fillWidth: true
            text: root.text
            font.weight: root.optionsStyle ? Font.Bold : Font.Normal
            font.family: root.optionsStyle ? ZzzStyle.options.body : Appearance.font.family.main
            font.italic: false
            color: root.optionsStyle ? ZzzStyle.options.paper : Appearance.colors.colOnSecondaryContainer
            opacity: root.enabled ? 1 : root.optionsStyle ? 0.72 : 0.4
        }
    }

    StyledSpinBox {
        id: spinBoxWidget
        optionsStyle: root.optionsStyle
        radius: root.optionsStyle ? 20 : Appearance.rounding.small
        Layout.fillWidth: false
        Layout.minimumWidth: implicitWidth
        Layout.maximumWidth: implicitWidth
        Layout.maximumHeight: implicitHeight
    }
}
