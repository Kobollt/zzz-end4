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
    function normalizeKeys(value) {
        return value.toLowerCase().replace(/\bwin(?:dows)?\b/g, "super")
            .replace(/\bslash\b/g, "/").replace(/\bperiod\b/g, ".")
            .replace(/\bescape\b/g, "esc").replace(/[+\s]+/g, "")
    }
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
                id: card
                transform: Translate { id: shift }
                // The card survives layer remaps when focus moves between monitors.
                Component.onCompleted: if (Quickshell.env("ZZZ_REDUCE_MOTION") !== "1" &&
                    Config.options.hyprland.animations.enable) entrance.start()
                NumberAnimation {
                    id: entrance
                    target: shift
                    property: "y"
                    from: 44; to: 0; duration: 205
                    easing.type: Easing.OutCubic
                }
                anchors.centerIn: parent
                width: Math.min(1152, parent.width - 44)
                height: Math.min(724, parent.height - 44)
                radius: 32
                color: "#101011"
                border.color: "#49494b"
                focus: true
                property string category: "All"
                readonly property var categories: ["All"].concat(Array.from(new Set(HyprlandKeybinds.rows.map(b => b.category || "Custom"))))
                readonly property string query: search.text.trim().toLowerCase()
                readonly property string keyQuery: root.normalizeKeys(query)
                readonly property var matches: HyprlandKeybinds.rows.filter(b =>
                    (category === "All" || category === b.category)
                    && ((b.comment + " " + b.category).toLowerCase().includes(query)
                        || root.normalizeKeys(b.chord || b.key).includes(keyQuery)))
                Keys.onEscapePressed: {
                    if (root.editing) { root.editing = null; search.forceActiveFocus() }
                    else root.opened = false
                }
                MouseArea { anchors.fill: parent }
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 24
                    spacing: 14
                    RowLayout {
                        spacing: 14
                        Item {
                            visible: card.width > 700
                            implicitWidth: 82
                            implicitHeight: 60
                            Rectangle {
                                width: 78; height: 50; y: 7
                                radius: 13
                                color: Qt.darker(ZzzStyle.accent, 2)
                            }
                            Rectangle {
                                width: 78; height: 50; y: 3
                                radius: 13
                                color: ZzzStyle.accent
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Grid {
                                        columns: 6
                                        spacing: 4
                                        Repeater {
                                            model: 12
                                            Rectangle { width: 6; height: 6; radius: 1.5; color: ZzzStyle.ink }
                                        }
                                    }
                                    Row {
                                        spacing: 4
                                        Repeater {
                                            model: [6, 36, 6]
                                            Rectangle {
                                                required property int modelData
                                                width: modelData; height: 6; radius: 2; color: ZzzStyle.ink
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        Column {
                            Layout.fillWidth: true
                            Text {
                                text: "SHORTCUTS"
                                font { family: ZzzStyle.display; pixelSize: card.width < 750 ? 30 : 48; italic: true; weight: Font.Black }
                                color: ZzzStyle.paper
                            }
                            Text {
                                text: "HYPRLAND   /   KEY BINDINGS"
                                color: ZzzStyle.accent
                                font { family: ZzzStyle.body; pixelSize: 11; letterSpacing: 1.6; weight: Font.Black }
                            }
                        }
                        TextField {
                            id: search
                            Layout.preferredWidth: Math.min(334,card.width * .32)
                            placeholderText: "Search actions or keys"
                            placeholderTextColor: ZzzStyle.muted
                            color: ZzzStyle.paper
                            padding: 13; leftPadding: 44
                            font { family: ZzzStyle.body; pixelSize: 15; bold: true }
                            MaterialSymbol { anchors.left: parent.left; anchors.leftMargin: 13; anchors.verticalCenter: parent.verticalCenter; text: "search"; color: ZzzStyle.paper; iconSize: 22 }
                            background: Rectangle { radius: height/2; color: ZzzStyle.tile; border.color: search.activeFocus ? "#808083" : ZzzStyle.line }
                            Component.onCompleted: forceActiveFocus()
                        }
                        RoundButton {
                            PointingHandInteraction {}
                            id: dismiss
                            implicitWidth: 44; implicitHeight: 44
                            background: Rectangle { radius: 22; color: dismiss.hovered ? ZzzStyle.accent : ZzzStyle.paper }
                            padding: 0
                            Accessible.name: "Close"
                            contentItem: Item {
                                Repeater {
                                    model: [-45, 45]
                                    Rectangle {
                                        required property int modelData
                                        anchors.centerIn: parent
                                        width: 21; height: 3; radius: 1.5
                                        rotation: modelData
                                        antialiasing: true
                                        color: ZzzStyle.ink
                                    }
                                }
                            }
                            onClicked: root.opened = false
                        }
                    }
                    ListView {
                        id: tabs
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42
                        orientation: ListView.Horizontal
                        clip: true
                        spacing: 5
                        model: card.categories
                        boundsBehavior: Flickable.StopAtBounds
                        WheelHandler {
                            target: null
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            onWheel: event => {
                                const delta = event.pixelDelta.y || event.angleDelta.y
                                if (!delta || tabs.contentWidth <= tabs.width) return
                                tabs.cancelFlick()
                                tabs.contentX = Math.max(tabs.originX, Math.min(
                                    tabs.originX + tabs.contentWidth - tabs.width, tabs.contentX - delta))
                                event.accepted = true
                            }
                        }
                        ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
                        delegate: Button {
                            PointingHandInteraction {}
                            id: tab
                            required property string modelData
                            readonly property bool chosen: card.category === modelData
                            height: 40
                            horizontalPadding: card.width > 950 ? 18 : 10
                            contentItem: Text {
                                text: tab.modelData
                                font { family: ZzzStyle.body; pixelSize: 16; italic: true; weight: Font.Black }
                                color: tab.chosen ? ZzzStyle.ink : tab.hovered ? ZzzStyle.paper : ZzzStyle.muted
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle {
                                radius: height/2
                                color: tab.chosen ? ZzzStyle.accent : tab.hovered ? ZzzStyle.tile : "transparent"
                            }
                            onClicked: { card.category = modelData; search.forceActiveFocus() }
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        GridView {
                            id: list
                            anchors.fill: parent
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            cellWidth: (width-8) / (width > 940 ? 2 : 1)
                            cellHeight: 56
                            ScrollBar.vertical: ScrollBar {}
                            model: card.matches
                            onModelChanged: positionViewAtBeginning()
                            Text {
                                visible: !list.count
                                anchors.centerIn: parent
                                text: "No matching shortcuts"
                                color: ZzzStyle.muted
                            }
                            delegate: Rectangle {
                                id: row
                                required property var modelData
                                width: list.cellWidth - 8
                                height: 50
                                radius: 14
                                readonly property bool hot: hover.hovered || root.editing === modelData
                                readonly property bool editable: !!modelData.chord && !/mouse[:_]/i.test(modelData.chord)
                                color: hot ? "#373739" : "#202023"
                                border.color: hot ? ZzzStyle.accent : "transparent"
                                HoverHandler { id: hover }
                                ToolTip.visible: hover.hovered && label.truncated
                                ToolTip.text: modelData.comment
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 16
                                    anchors.rightMargin: 9
                                    spacing: 5
                                    Text {
                                        id: label
                                        Layout.fillWidth: true
                                        text: row.modelData.comment
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        font { family: ZzzStyle.body; pixelSize: 15; weight: Font.Bold }
                                        color: ZzzStyle.paper
                                    }
                                    Repeater {
                                        model: (row.modelData.chord || row.modelData.key).split(/\s*\+\s*/)
                                        Rectangle {
                                            id: keycap
                                            required property string modelData
                                            implicitWidth: cap.implicitWidth + 18
                                            implicitHeight: 29
                                            radius: 7
                                            color: "#080808"
                                            Rectangle {
                                                width: parent.width; height: 26; radius: 7
                                                color: row.hot ? ZzzStyle.accent : ZzzStyle.paper
                                                Text {
                                                    id: cap
                                                    anchors.centerIn: parent
                                                    text: keycap.modelData.replace("SUPER", "WIN").replace("escape", "Esc").replace("XF86Audio", "Media ").replace("Slash", "/").replace("Period", ".")
                                                    font { family: ZzzStyle.body; weight: Font.Black; pixelSize: 13 }
                                                    color: ZzzStyle.ink
                                                }
                                            }
                                        }
                                    }
                                    RoundButton {
                                        PointingHandInteraction {}
                                        id: edit
                                        implicitWidth: 32; implicitHeight: 32
                                        enabled: row.editable && !save.running
                                        background: Rectangle { radius: 16; color: edit.hovered ? ZzzStyle.accent : "transparent" }
                                        contentItem: MaterialSymbol {
                                            text: row.editable ? "edit" : "mouse"
                                            iconSize: 18; color: edit.hovered ? ZzzStyle.ink : row.hot ? ZzzStyle.paper : "#96969b"
                                        }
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
                        Repeater {
                            model: 2
                            Rectangle {
                                required property int index
                                readonly property bool isBottom: index === 1
                                width: parent.width - 8
                                height: 24
                                y: isBottom ? parent.height - height : 0
                                rotation: isBottom ? 180 : 0
                                opacity: isBottom ? (list.atYEnd ? 0 : 1) : (list.atYBeginning ? 0 : 1)
                                Behavior on opacity { NumberAnimation { duration: 100 } }
                                gradient: Gradient {
                                    GradientStop { position: 0; color: card.color }
                                    GradientStop { position: 1; color: "transparent" }
                                }
                            }
                        }
                    }
                    RowLayout {
                        visible: !root.editing
                        Layout.preferredHeight: 26
                        Text { text: list.count + " SHORTCUTS"; color: ZzzStyle.accent; font { weight: Font.Black; italic: true; pixelSize: 14 } }
                        Item { Layout.fillWidth: true }
                        MaterialSymbol { text: "edit"; iconSize: 16; color: ZzzStyle.muted }
                        Text { text: "Edit shortcut      •      Esc   Close"; color: ZzzStyle.muted; font.bold: true }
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
                        Button {
                            PointingHandInteraction {}
                            enabled: !save.running
                            contentItem: Text { text: "  Cancel  "; color: ZzzStyle.paper; font.bold: true }
                            background: Rectangle { radius: 12; color: ZzzStyle.tile }
                            onClicked: { root.editing = null; search.forceActiveFocus() }
                        }
                        Button {
                            PointingHandInteraction {}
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
