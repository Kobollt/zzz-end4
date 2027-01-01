import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Item {
    id: root
    readonly property real gap: text ? 10 : 0
    implicitWidth: (text ? labelRow.implicitWidth : 0) + gap + buttonsFlow.requiredWidth
    readonly property bool stacked: optionsStyle && text !== "" && width < labelNatural.width + (icon !== "" ? 34 : 0) + gap + buttonsFlow.requiredWidth
    implicitHeight: stacked ? labelRow.implicitHeight + 8 + buttonsFlow.implicitHeight : Math.max(text ? labelRow.implicitHeight : 0, buttonsFlow.implicitHeight)
    TextMetrics { id: labelNatural; font.family: ZzzStyle.options.body; font.weight: Font.Bold; font.pixelSize: Appearance.font.pixelSize.normal; text: root.text }
    Layout.minimumWidth: 0
    property bool optionsStyle: false
    property bool compactLabels: false
    property string text: ""
    property string icon: ""
    property list<var> options: [
        {
            "displayName": "Option 1",
            "icon": "check",
            "value": 1
        },
        {
            "displayName": "Option 2",
            "icon": "close",
            "value": 2
        },
    ]
    property var currentValue: null

    signal selected(var newValue)

    Layout.leftMargin: 8
    Layout.rightMargin: 8

    RowLayout {
        id: labelRow
        spacing: 10
        y: root.stacked ? 0 : (parent.height-height)/2
        width: root.stacked ? root.width : Math.max(0, root.width - root.gap - buttonsFlow.width)
        visible: root.text !== ""
        OptionalMaterialSymbol {
            icon: root.icon
            opacity: root.optionsStyle || root.enabled ? 1 : 0.4
        }
        StyledText {
            id: labelWidget
            wrapMode: Text.Wrap
            Layout.minimumWidth: 0
            Layout.fillWidth: true
            text: root.text
            color: root.optionsStyle ? ZzzStyle.options.paper : Appearance.colors.colOnSecondaryContainer
            font.weight: root.optionsStyle ? Font.Bold : Font.Normal
            font.family: root.optionsStyle ? ZzzStyle.options.body : Appearance.font.family.main
            font.italic: false
            opacity: root.optionsStyle || root.enabled ? 1 : 0.4
        }
    }

    Flow {
        id: buttonsFlow
        // Flow's implicit width follows the current wrap and can collapse to
        // one button in a RowLayout. Measure the natural group once from its
        // actual delegates, then let it wrap only when space is genuinely short.
        property int itemRevision: 0
        readonly property real naturalWidth: {
            const revision = itemRevision
            let total = Math.max(0, choices.count - 1) * spacing
            for (let i = 0; i < choices.count; ++i)
                total += choices.itemAt(i)?.implicitWidth ?? 0
            return total
        }
        readonly property real widest: {
            const revision = itemRevision
            let result = 1
            for (let i = 0; i < choices.count; ++i)
                result = Math.max(result, choices.itemAt(i)?.implicitWidth ?? 0)
            return result
        }
        readonly property real requiredWidth: root.optionsStyle ? widest*choices.count + Math.max(0,choices.count-1)*spacing : naturalWidth
        readonly property int columns: Math.max(1, Math.min(choices.count, Math.floor((width + spacing) / (widest + spacing))))
        y: root.stacked ? labelRow.height + 8 : (parent.height-height)/2
        anchors.right: parent.right
        width: !root.text || root.stacked ? root.width : root.optionsStyle ? Math.min(requiredWidth,root.width) : Math.min(naturalWidth, Math.max(root.width * 0.58, root.width - labelRow.implicitWidth - root.gap))
        spacing: root.optionsStyle ? 5 : 2

        Repeater {
            id: choices
            model: root.options
            onItemAdded: buttonsFlow.itemRevision++
            onItemRemoved: buttonsFlow.itemRevision++
            delegate: SelectionGroupButton {
                id: paletteButton
                width: root.optionsStyle ? Math.max(1,Math.floor((buttonsFlow.width+buttonsFlow.spacing)/buttonsFlow.columns-buttonsFlow.spacing)) : Math.min(implicitWidth,buttonsFlow.width)
                // These fixed choices do not bounce. Size changes should
                // settle layout once, not animate Flow wrapping per frame.
                enableImplicitWidthAnimation: false
                enableImplicitHeightAnimation: false
                horizontalPadding: root.optionsStyle ? (root.compactLabels ? 7 : 10) : 12
                colBackground: root.optionsStyle ? (ZzzStyle.legacy ? "#393a40" : ZzzStyle.options.controlSurface) : Appearance.colors.colSecondaryContainer
                colBackgroundHover: root.optionsStyle ? ZzzStyle.options.controlHover : Appearance.colors.colSecondaryContainerHover
                colBackgroundActive: root.optionsStyle ? ZzzStyle.options.controlPressed : Appearance.colors.colSecondaryContainerActive
                colBackgroundToggledActive: root.optionsStyle ? Qt.darker(ZzzStyle.options.accent, 1.10) : Appearance.colors.colPrimaryActive
                colBackgroundToggled: root.optionsStyle ? ZzzStyle.options.accent : Appearance.colors.colPrimary
                colBackgroundToggledHover: root.optionsStyle ? Qt.lighter(ZzzStyle.options.accent, 1.12) : Appearance.colors.colPrimaryHover
                colText: root.optionsStyle ? (toggled ? ZzzStyle.options.ink : ZzzStyle.options.paper) : (toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer)
                required property var modelData
                required property int index
                // Repeater is itself a Flow child. Use the actual delegates,
                // not children[index], and bind both row ends to wrapping.
                readonly property Item previousChoice: { const revision = buttonsFlow.itemRevision; return choices.itemAt(index - 1) }
                readonly property Item nextChoice: { const revision = buttonsFlow.itemRevision; return choices.itemAt(index + 1) }
                leftmost: !previousChoice || previousChoice.y !== y
                rightmost: !nextChoice || nextChoice.y !== y
                centerLabel: (root.optionsStyle || root.compactLabels) && !buttonIcon
                buttonIcon: root.compactLabels && modelData.displayName ? "" : (modelData.icon || "")
                leftRadius: root.optionsStyle || leftmost || toggled ? height / 2 : Appearance.rounding.unsharpenmore
                rightRadius: root.optionsStyle || rightmost || toggled ? height / 2 : Appearance.rounding.unsharpenmore
                buttonText: modelData.displayName
                toggled: root.currentValue == modelData.value
                onClicked: {
                    root.selected(modelData.value);
                }
            }
        }
    }
}