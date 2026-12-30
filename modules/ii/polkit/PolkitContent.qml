import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets

Item {
    id: root
    property bool scanning: false
    readonly property bool usePasswordChars: !PolkitService.flow?.responseVisible ?? true

    Keys.onPressed: event => { // Esc to close
        if (event.key === Qt.Key_Escape) {
            PolkitService.cancel();
        }
    }

    function submit() {
        if (!PolkitService.flow?.isResponseRequired) return
        PolkitService.submit(inputField.text);
        inputField.clear()
    }
    Connections {
        target: PolkitService
        function onInteractionAvailableChanged() {
            if (!PolkitService.interactionAvailable) return;
            inputField.text = "";
            inputField.forceActiveFocus();
        }
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        color: Appearance.colors.colScrim
        opacity: 0
        Component.onCompleted: {
            opacity = 1
        }
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
    }

    WindowDialog {
        anchors.centerIn: parent
        backgroundWidth: Math.min(450, root.width - 32)
        fitContent: true
        panelColor: ZzzStyle.menuGlass
        show: false
        Component.onCompleted: {
            show = true
        }

        Item {
            visible: root.scanning
            Layout.fillWidth: true
            Layout.preferredHeight: 116 * Math.min(1, width / 404)
            FingerprintCard {
                anchors.centerIn: parent
                scale: Math.min(1, parent.width / 404)
            }
        }
        MaterialSymbol {
            visible: !root.scanning
            Layout.alignment: Qt.AlignHCenter
            iconSize: 46
            text: root.scanning ? "fingerprint" : "security"
            color: ZzzStyle.accent
        }

        WindowDialogTitle {
            id: titleText
            visible: !root.scanning
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            font.family: ZzzStyle.body
            font.weight: Font.Black
            font.italic: true
            color: ZzzStyle.paper
            text: root.scanning ? Translation.tr("Fingerprint requested") : Translation.tr("Authentication")
        }

        WindowDialogParagraph {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignLeft
            textFormat: Text.PlainText
            color: ZzzStyle.paper
            text: PolkitService.cleanMessage
        }
        WindowDialogParagraph {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            color: PolkitService.flow?.supplementaryIsError ? "#ff8870" : ZzzStyle.accent
            text: PolkitService.flow?.supplementaryMessage ?? ""
            visible: text.length > 0
        }

        MaterialTextField {
            id: inputField
            color: ZzzStyle.paper
            placeholderTextColor: ZzzStyle.muted
            font.family: ZzzStyle.body
            background: Rectangle {
                radius: 16
                color: ZzzStyle.menuCard
                border.color: inputField.activeFocus ? ZzzStyle.accent : ZzzStyle.menuEdge
                Behavior on border.color { ColorAnimation { duration: 130 } }
            }
            Layout.fillWidth: true
            focus: true
            enabled: PolkitService.interactionAvailable && !!PolkitService.flow?.isResponseRequired
            onEnabledChanged: if (enabled) forceActiveFocus()
            placeholderText: PolkitService.cleanPrompt
            echoMode: root.usePasswordChars ? TextInput.Password : TextInput.Normal
            onAccepted: root.submit();

            Keys.onPressed: event => { // Esc to close
                if (event.key === Qt.Key_Escape) {
                    PolkitService.cancel();
                }
            }
        }

        WindowDialogButtonRow {
            Layout.margins: 0
            spacing: 8
            Item {
                Layout.fillWidth: true
            }
            DialogButton {
                colBackground: ZzzStyle.menuCard
                colBackgroundHover: ZzzStyle.menuHover
                colEnabled: ZzzStyle.paper
                buttonText: Translation.tr("Cancel")
                onClicked: PolkitService.cancel();
            }
            DialogButton {
                Layout.minimumWidth: 76
                colBackground: enabled ? ZzzStyle.accent : ZzzStyle.menuCard
                colBackgroundHover: Qt.lighter(ZzzStyle.accent, 1.1)
                colEnabled: ZzzStyle.ink
                enabled: PolkitService.interactionAvailable && !!PolkitService.flow?.isResponseRequired
                buttonText: Translation.tr("OK")
                onClicked: root.submit();
            }
        }
    }
}
