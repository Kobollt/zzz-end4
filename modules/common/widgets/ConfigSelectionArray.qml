import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

RowLayout {
    id: root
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

    spacing: 10
    Layout.leftMargin: 8
    Layout.rightMargin: 8

    RowLayout {
        id: labelRow
        spacing: 10
        Layout.fillWidth: root.text !== ""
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
            color: root.optionsStyle ? ZzzStyle.paper : Appearance.colors.colOnSecondaryContainer
            font.weight: root.optionsStyle ? Font.Bold : Font.Normal
            font.family: root.optionsStyle ? ZzzStyle.body : Appearance.font.family.main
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
        Layout.fillWidth: !root.text
        Layout.preferredWidth: root.text === "" ? naturalWidth
            : Math.min(naturalWidth, Math.max(64, root.width - labelRow.implicitWidth - root.spacing))
        Layout.minimumWidth: Math.min(naturalWidth, 64)
        Layout.alignment: Qt.AlignRight
        spacing: root.optionsStyle ? 5 : 2

        Repeater {
            id: choices
            model: root.options
            onItemAdded: buttonsFlow.itemRevision++
            onItemRemoved: buttonsFlow.itemRevision++
            delegate: SelectionGroupButton {
                id: paletteButton
                width: root.compactLabels && buttonsFlow.naturalWidth <= buttonsFlow.width
                    ? implicitWidth + Math.floor((buttonsFlow.width - buttonsFlow.naturalWidth) / Math.max(1, choices.count))
                    : Math.min(implicitWidth, buttonsFlow.width)
                // These fixed choices do not bounce. Size changes should
                // settle layout once, not animate Flow wrapping per frame.
                enableImplicitWidthAnimation: false
                enableImplicitHeightAnimation: false
                horizontalPadding: root.optionsStyle && root.width < 540 ? 7 : 12
                colBackground: root.optionsStyle ? "#393a40" : Appearance.colors.colSecondaryContainer
                colBackgroundHover: root.optionsStyle ? ZzzStyle.controlHover : Appearance.colors.colSecondaryContainerHover
                colBackgroundActive: root.optionsStyle ? ZzzStyle.controlPressed : Appearance.colors.colSecondaryContainerActive
                colBackgroundToggledActive: root.optionsStyle ? Qt.darker(ZzzStyle.accent, 1.10) : Appearance.colors.colPrimaryActive
                colBackgroundToggled: root.optionsStyle ? ZzzStyle.accent : Appearance.colors.colPrimary
                colBackgroundToggledHover: root.optionsStyle ? Qt.lighter(ZzzStyle.accent, 1.12) : Appearance.colors.colPrimaryHover
                colText: root.optionsStyle ? (toggled ? ZzzStyle.ink : ZzzStyle.paper) : (toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer)
                required property var modelData
                required property int index
                // Repeater is itself a Flow child. Use the actual delegates,
                // not children[index], and bind both row ends to wrapping.
                readonly property Item previousChoice: { const revision = buttonsFlow.itemRevision; return choices.itemAt(index - 1) }
                readonly property Item nextChoice: { const revision = buttonsFlow.itemRevision; return choices.itemAt(index + 1) }
                leftmost: !previousChoice || previousChoice.y !== y
                rightmost: !nextChoice || nextChoice.y !== y
                centerLabel: root.compactLabels && !buttonIcon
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