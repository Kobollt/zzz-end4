pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

Scope {
    id: root
    property bool opened: false
    property var editing: null
    property string error: ""
    onOpenedChanged: {
        editing = null
        error = ""
        if (opened) HyprlandKeybinds.refresh()
    }
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() { root.opened = false }
    }
    GlobalShortcut { name: "cheatsheetToggle"; onPressed: root.opened = !root.opened }
    GlobalShortcut { name: "cheatsheetOpen"; onPressed: root.opened = true }
    GlobalShortcut { name: "cheatsheetClose"; onPressed: root.opened = false }
    IpcHandler {
        target: "cheatsheet"
        function toggle(): void { root.opened = !root.opened }
        function close(): void { root.opened = false }
    }
    Process {
        id: save
        stdout: StdioCollector {
            onStreamFinished: {
                root.error = text.trim()
                if (!root.error) {
                    root.editing = null
                    HyprlandKeybinds.refresh()
                }
            }
        }
        function apply(value) {
            if (running || !root.editing) return
            const b = root.editing
            command = ["python3", Quickshell.shellPath("scripts/hyprland/edit_keybind.py"),
                b.path, String(b.line), b.chord, value]
            running = true
        }
    }
    Loader {
        active: root.opened && !GlobalStates.screenLocked
        sourceComponent: PanelWindow {
            id: panel
            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:cheatsheet"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: "#99000000"
            MouseArea { anchors.fill: parent; onClicked: root.opened = false }
            Rectangle {
                anchors.centerIn: parent
                width: Math.min(880, parent.width - 48)
                height: Math.min(680, parent.height - 48)
                radius: 26
                color: ZzzStyle.ink
                border.color: ZzzStyle.line
                focus: true
                Keys.onEscapePressed: {
                    if (root.editing) { root.editing = null; search.forceActiveFocus() }
                    else root.opened = false
                }
                MouseArea { anchors.fill: parent }
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 24
                    spacing: 12
                    RowLayout {
                        Rectangle { implicitWidth: 10; implicitHeight: 34; rotation: 12; color: ZzzStyle.accent }
                        Text {
                            text: " SHORTCUTS"
                            font { family: ZzzStyle.display; pixelSize: 34; bold: true; italic: true }
                            color: ZzzStyle.paper
                            Layout.fillWidth: true
                        }
                        Text { text: "HYPRLAND   /   " + list.count; color: ZzzStyle.accent; font.bold: true }
                        ToolButton {
                            contentItem: MaterialSymbol { text: "close"; color: ZzzStyle.paper; iconSize: 24 }
                            onClicked: root.opened = false
                        }
                    }
                    TextField {
                        id: search
                        Layout.fillWidth: true
                        placeholderText: "Search actions or keys…"
                        placeholderTextColor: ZzzStyle.muted
                        color: ZzzStyle.paper
                        padding: 12
                        background: Rectangle { radius: 14; color: ZzzStyle.tile }
                        Component.onCompleted: forceActiveFocus()
                    }
                    ListView {
                        id: list
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 4
                        ScrollBar.vertical: ScrollBar {}
                        model: HyprlandKeybinds.rows.filter(b =>
                            (b.comment + " " + b.chord).toLowerCase().includes(search.text.toLowerCase()))
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            width: list.width - 12
                            height: 48
                            radius: 12
                            color: edit.hovered ? ZzzStyle.tile : ZzzStyle.panel
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 8
                                Text {
                                    Layout.fillWidth: true
                                    text: row.modelData.comment
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font { family: ZzzStyle.body; pixelSize: 15; bold: true }
                                    color: ZzzStyle.paper
                                }
                                Repeater {
                                    model: (row.modelData.chord || row.modelData.key).split(/\s*\+\s*/)
                                    Rectangle {
                                        required property string modelData
                                        implicitWidth: cap.implicitWidth + 18
                                        implicitHeight: 28
                                        radius: 8
                                        color: ZzzStyle.accent
                                        Text {
                                            id: cap
                                            anchors.centerIn: parent
                                            text: parent.modelData.replace("SUPER", "WIN")
                                            font.bold: true
                                            color: ZzzStyle.ink
                                        }
                                    }
                                }
                                ToolButton {
                                    id: edit
                                    enabled: !!row.modelData.chord && !/mouse[:_]/i.test(row.modelData.chord) && !save.running
                                    opacity: enabled ? 1 : 0.3
                                    contentItem: MaterialSymbol { text: "edit"; iconSize: 20; color: edit.hovered ? ZzzStyle.accent : ZzzStyle.paper }
                                    onClicked: {
                                        root.error = ""
                                        root.editing = row.modelData
                                        input.text = root.editing.chord
                                        input.forceActiveFocus()
                                        input.selectAll()
                                    }
                                }
                            }
                        }
                    }
                    Text {
                        visible: !!root.editing
                        text: root.error || (root.editing?.comment ?? "") + "   /   SUPER = WIN"
                        color: root.error ? ZzzStyle.gold : ZzzStyle.paper
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                    RowLayout {
                        visible: !!root.editing
                        TextField {
                            id: input
                            Layout.fillWidth: true
                            color: ZzzStyle.paper
                            padding: 12
                            background: Rectangle { color: ZzzStyle.tile; radius: 10; border.color: ZzzStyle.accent }
                            onAccepted: save.apply(text)
                        }
                        Button { text: "Cancel"; enabled: !save.running; onClicked: root.editing = null }
                        Button {
                            enabled: !save.running
                            contentItem: Text { text: "  Save  "; font.bold: true; color: ZzzStyle.ink }
                            background: Rectangle { color: ZzzStyle.accent; radius: 12 }
                            onClicked: save.apply(input.text)
                        }
                    }
                }
            }
        }
    }
}
