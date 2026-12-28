pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

Scope {
    id: root
    property string invokedOn: ""
    property bool opened: false
    readonly property bool creating: editing?.creating === true
    readonly property bool editableAction: !!editing?.revision
    readonly property var mouseKeys: ["mouse:272", "mouse:273", "mouse:274", "mouse:275", "mouse:276", "mouse_up", "mouse_down"]
    function keyLabel(key) {
        const i = mouseKeys.indexOf(key)
        return i >= 0 ? ["Mouse L", "Mouse R", "Middle", "Mouse 4", "Mouse 5", "Wheel ↑", "Wheel ↓"][i]
            : key.replace("SUPER", "WIN").replace("escape", "Esc").replace("XF86Audio", "Media ").replace("Slash", "/").replace("Period", ".")
    }
    function normalizeKeys(value) {
        return value.toLowerCase().replace(/\bwin(?:dows)?\b/g, "super")
            .replace(/\bslash\b/g, "/").replace(/\bperiod\b/g, ".")
            .replace(/\bescape\b/g, "esc").replace(/[+\s]+/g, "")
    }
    signal saved(string newTitle)
    property bool luaMode: false
    property var editing: null
    property string error: ""
    function open() {
        if (opened || GlobalStates.screenLocked) return
        invokedOn = Hyprland.focusedMonitor?.name ?? ""
        opened = true
    }
    function togglePanel() {
        if (opened) opened = false
        else open()
    }
    onOpenedChanged: {
        editing = null
        error = ""
        if (opened) HyprlandKeybinds.refresh()
    }
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() { root.opened = false }
    }
    GlobalShortcut { name: "cheatsheetToggle"; onPressed: root.togglePanel() }
    GlobalShortcut { name: "cheatsheetOpen"; onPressed: root.open() }
    GlobalShortcut { name: "cheatsheetClose"; onPressed: root.opened = false }
    IpcHandler {
        target: "cheatsheet"
        function toggle(): void { root.togglePanel() }
        function close(): void { root.opened = false }
    }
    Process {
        id: save
        property bool restoring: false
        property string newTitle: ""
        stdout: StdioCollector {
            onStreamFinished: {
                root.error = text.trim()
                if (!root.error) {
                    root.editing = null
                    HyprlandKeybinds.refresh()
                    root.saved(save.newTitle)
                }
            }
        }
        function restore(binding) {
            if (running) return
            root.error = ""
            restoring = true
            newTitle = ""
            command = ["python3", Quickshell.shellPath("scripts/hyprland/edit_keybind.py"),
                "--restore", binding.path, String(binding.line), binding.chord, binding.deleteRevision]
            running = true
        }
        function apply(value, name = null, action = null, remove = false) {
            if (running || !root.editing) return
            const b = root.editing
            restoring = false
            newTitle = !remove && name !== null && (root.creating || (root.editableAction && name !== b.comment)) ? name.trim() : ""
            root.error = ""
            let args
            if (root.creating)
                args = [root.luaMode ? "--create-lua" : "--create", HyprlandKeybinds.userKeybindConfigPath, value, name, action]
            else if (remove) {
                if (!b.deleteRevision) return
                args = ["--delete", b.path, String(b.line), b.chord, b.deleteRevision]
            }
            else if (root.editableAction && name !== null)
                args = [root.luaMode ? "--edit-lua" : "--edit", b.path, String(b.line), b.chord, b.revision, value, name, action]
            else
                args = [b.path, String(b.line), b.chord, value]
            command = ["python3", Quickshell.shellPath("scripts/hyprland/edit_keybind.py")].concat(args)
            running = true
        }
    }
    Loader {
        active: root.opened && !GlobalStates.screenLocked
        sourceComponent: PanelWindow {
            id: panel
            screen: Quickshell.screens.find(s => s.name === root.invokedOn) ?? Quickshell.screens[0]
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
                Connections {
                    target: root
                    function onSaved(newTitle) {
                        if (card.confirmDelete || save.restoring) {
                            card.confirmDelete = false
                            search.clear()
                            card.category = "All"
                        }
                        if (newTitle) {
                            card.category = "All"
                            search.text = newTitle
                            search.selectAll()
                        }
                        search.forceActiveFocus()
                    }
                }
                property bool recording: false
                property bool confirmDelete: false
                function recordMouse(key, modifiers) {
                    const held = []
                    if (modifiers & Qt.ControlModifier) held.push("CTRL")
                    if (modifiers & Qt.AltModifier) held.push("ALT")
                    if (modifiers & Qt.ShiftModifier) held.push("SHIFT")
                    if (modifiers & Qt.MetaModifier) held.push("WIN")
                    const mods = held.length ? held : input.text.split(/[+\s]+/).filter(v => /^(win|super|alt|shift|ctrl)$/i.test(v))
                    if (!mods.length && (key === "mouse:272" || key === "mouse:273"))
                        mods.push("WIN")
                    input.text = mods.concat([key]).join(" + ")
                    recording = false
                    input.forceActiveFocus()
                }
                function beginEdit(binding) {
                    confirmDelete = false
                    recording = false
                    root.error = ""
                    root.editing = binding
                    Qt.callLater(list.revealEditedRow)
                    input.text = binding.chord || ""
                    titleInput.text = binding.revision ? binding.comment : ""
                    root.luaMode = !!binding.lua
                    modeButton.otherCommand = ""
                    commandInput.text = binding.customCommand ?? ""
                    commandInput.cursorPosition = 0
                    titleInput.cursorPosition = 0
                    if (root.creating) titleInput.forceActiveFocus()
                    else {
                        input.forceActiveFocus()
                        input.selectAll()
                    }
                }
                function submit() {
                    if (recording || confirmDelete) return
                    const b = root.editing
                    if (!root.creating && titleInput.text === b.comment && commandInput.text === b.customCommand && root.luaMode === b.lua)
                        save.apply(input.text)
                    else
                        save.apply(input.text, titleInput.text, commandInput.text)
                }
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
                color: "#090e15"
                ClippingRectangle {
                    anchors.fill: parent
                    radius: card.radius
                    color: card.color
                    Image {
                        anchors.fill: parent
                        source: Quickshell.shellPath("assets/images/shortcuts.jpg")
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        opacity: 0.55
                    }
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#35060910" }
                            GradientStop { position: 0.22; color: "#72060910" }
                            GradientStop { position: 0.65; color: "#24060910" }
                            GradientStop { position: 1; color: "#c5080c13" }
                        }
                    }
                }
                Rectangle { anchors.fill: parent; radius: card.radius; color: "transparent"; border.color: "#48ffffff" }
                focus: true
                property string category: "All"
                readonly property var categories: ["All"].concat(Array.from(new Set(HyprlandKeybinds.rows.map(b => b.category || "Custom"))))
                readonly property string query: search.text.trim().toLowerCase()
                readonly property string keyQuery: root.normalizeKeys(query)
                readonly property var matches: HyprlandKeybinds.rows.filter(b =>
                    (category === "All" || category === b.category)
                    && ((b.comment + " " + b.category).toLowerCase().includes(query)
                        || root.normalizeKeys(b.chord || b.key).includes(keyQuery)))
                Shortcut {
                    sequence: "Ctrl+N"
                    enabled: !save.running
                    onActivated: card.beginEdit({creating: true})
                }
                Keys.onEscapePressed: {
                    if (save.running) return
                    if (recording) { recording = false; input.forceActiveFocus(); return }
                    if (confirmDelete) { confirmDelete = false; return }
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
                            Layout.preferredWidth: Math.min(288,card.width * .29)
                            placeholderText: "Search actions or keys"
                            placeholderTextColor: ZzzStyle.muted
                            color: ZzzStyle.paper
                            implicitHeight: 36; padding: 8; leftPadding: 34
                            font { family: ZzzStyle.body; pixelSize: 13; bold: true }
                            MaterialSymbol { anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: "search"; color: ZzzStyle.paper; iconSize: 17 }
                            background: Rectangle { radius: height/2; color: "#ed19222e"; border.color: search.activeFocus ? "#808083" : ZzzStyle.line }
                            Component.onCompleted: forceActiveFocus()
                        }
                        Button {
                            id: addButton
                            PointingHandInteraction {}
                            enabled: !save.running
                            implicitHeight: 36
                            horizontalPadding: 13
                            Accessible.name: "New shortcut"
                            ToolTip.visible: hovered
                            ToolTip.text: "New shortcut (Ctrl+N)"
                            contentItem: Text {
                                text: card.width < 900 ? "+" : "+  New shortcut"
                                color: ZzzStyle.ink
                                verticalAlignment: Text.AlignVCenter
                                font { family: ZzzStyle.body; weight: Font.Black; pixelSize: 13 }
                            }
                            background: Rectangle { radius: 22; color: addButton.hovered ? ZzzStyle.paper : ZzzStyle.accent }
                            onClicked: card.beginEdit({creating: true})
                        }
                        RoundButton {
                            PointingHandInteraction {}
                            id: dismiss
                            implicitWidth: 36; implicitHeight: 36
                            background: Rectangle { radius: 22; color: dismiss.hovered ? ZzzStyle.accent : ZzzStyle.paper }
                            padding: 0
                            Accessible.name: "Close"
                            contentItem: Item {
                                Repeater {
                                    model: [-45, 45]
                                    Rectangle {
                                        required property int modelData
                                        anchors.centerIn: parent
                                        width: 16; height: 2; radius: 1
                                        rotation: modelData
                                        antialiasing: true
                                        color: ZzzStyle.ink
                                    }
                                }
                            }
                            onClicked: root.opened = false
                        }
                    }
                    Flickable {
                        id: tabs
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42
                        flickableDirection: Flickable.HorizontalFlick
                        contentWidth: categoryRow.width
                        contentHeight: height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        WheelHandler {
                            target: null
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            onWheel: event => {
                                const delta = event.pixelDelta.y || event.angleDelta.y
                                if (!delta || tabs.contentWidth <= tabs.width) return
                                tabs.cancelFlick()
                                tabs.contentX = Math.max(tabs.originX, Math.min(
                                    tabs.originX + tabs.contentWidth - tabs.width, tabs.contentX - delta * (event.phase === Qt.NoScrollPhase ? 1 : 2.5)))
                                event.accepted = true
                            }
                        }
                        ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
                        FontMetrics {
                            id: categoryMetrics
                            font { family: ZzzStyle.body; pixelSize: 16; italic: true; weight: Font.Black }
                        }
                        Row {
                            id: categoryRow
                            spacing: 5
                            readonly property var minimums: card.categories.map(label =>
                                Math.ceil(categoryMetrics.advanceWidth(label)) + 20)
                            // Reserve space for long labels, then share the rest equally.
                            readonly property real sharedWidth: {
                                const sizes = minimums.slice().sort((a, b) => b - a)
                                let space = tabs.width - spacing * (sizes.length - 1)
                                for (let i = 0; i < sizes.length; ++i) {
                                    const share = space / (sizes.length - i)
                                    if (sizes[i] <= share) return share
                                    space -= sizes[i]
                                }
                                return 0
                            }
                            Repeater {
                                model: card.categories
                                delegate: Button {
                                    PointingHandInteraction {}
                                    id: tab
                                    required property int index
                                    required property string modelData
                                    readonly property bool chosen: card.category === modelData
                                    height: 40
                                    width: Math.max(categoryRow.minimums[index] ?? 0, categoryRow.sharedWidth)
                                    horizontalPadding: 10
                                    contentItem: Text {
                                        text: tab.modelData
                                        font: categoryMetrics.font
                                        color: tab.chosen ? ZzzStyle.ink : ZzzStyle.paper
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                    background: Rectangle {
                                        radius: height/2
                                        color: tab.chosen ? ZzzStyle.accent : tab.hovered ? "#394858" : "#eb202932"
                                    }
                                    onClicked: { card.category = modelData; search.forceActiveFocus() }
                                }
                            }
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        GridView {
                            id: list
                            TouchpadScroll { view: list }
                            // Keep whole rows when the editor changes the available height.
                            readonly property int visibleRows: Math.max(1, Math.min(
                                Math.round(parent.height / 56), Math.floor(parent.height / 46)))
                            readonly property int columnGap: parent.width > 940 ? 8 : 0
                            // Include the last cell's trailing gap outside the card area.
                            width: parent.width + columnGap
                            height: visibleRows * cellHeight
                            anchors.verticalCenter: parent.verticalCenter
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            cellWidth: width / (columnGap ? 2 : 1)
                            cellHeight: Math.max(46, Math.floor(parent.height / visibleRows))
                            snapMode: GridView.SnapToRow
                            function alignRows() {
                                if (moving || !count) return
                                const last = Math.max(0, contentHeight - height)
                                const offset = Math.round((contentY - originY) / cellHeight) * cellHeight
                                contentY = originY + Math.max(0, Math.min(last, offset))
                            }
                            function revealEditedRow() {
                                const index = card.matches.indexOf(root.editing)
                                if (index >= 0) positionViewAtIndex(index, GridView.Contain)
                                alignRows()
                            }
                            onHeightChanged: Qt.callLater(revealEditedRow)
                            onCellHeightChanged: Qt.callLater(alignRows)
                            onMovementEnded: alignRows()
                            ScrollBar.vertical: ScrollBar {
                                parent: list.parent
                                anchors.left: parent.right
                                anchors.leftMargin: 2
                                anchors.verticalCenter: list.verticalCenter
                                height: list.height
                            }
                            model: card.matches
                            onModelChanged: positionViewAtBeginning()
                            Text {
                                visible: !list.count
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: -list.columnGap / 2
                                text: "No matching shortcuts"
                                color: ZzzStyle.muted
                            }
                            delegate: Rectangle {
                                id: row
                                required property var modelData
                                width: list.cellWidth - list.columnGap
                                height: list.cellHeight - 6
                                radius: 14
                                readonly property bool hot: hover.hovered || root.editing === modelData
                                readonly property bool editable: !!modelData.chord
                                color: hot ? "#ed263443" : "#c2101721"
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
                                                    text: root.keyLabel(keycap.modelData)
                                                    font { family: ZzzStyle.body; weight: Font.Black; pixelSize: 13 }
                                                    color: ZzzStyle.ink
                                                }
                                            }
                                        }
                                    }
                                    RoundButton {
                                        id: resetButton
                                        PointingHandInteraction {}
                                        implicitWidth: 32; implicitHeight: 32
                                        padding: 0
                                        visible: !!row.modelData.defaultChord && !!row.modelData.deleteRevision
                                        enabled: !save.running
                                        Accessible.name: "Restore original name, action and keys  ·  " + (row.modelData.defaultChord ?? "")
                                        ToolTip.visible: hovered
                                        ToolTip.text: Accessible.name
                                        background: Rectangle { radius: 10; color: resetButton.hovered ? ZzzStyle.accent : "#25ffffff" }
                                        contentItem: MaterialSymbol {
                                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                                            text: "restart_alt"; iconSize: 18
                                            color: resetButton.hovered ? ZzzStyle.ink : ZzzStyle.paper
                                        }
                                        onClicked: {
                                            card.beginEdit(row.modelData)
                                            save.restore(row.modelData)
                                        }
                                    }
                                    RoundButton {
                                        PointingHandInteraction {}
                                        id: edit
                                        implicitWidth: 32; implicitHeight: 32
                                        padding: 0
                                        visible: row.editable
                                        enabled: !save.running
                                        background: Rectangle { radius: 10; color: edit.hovered ? ZzzStyle.accent : "#25ffffff" }
                                        contentItem: MaterialSymbol {
                                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                                            text: "edit"
                                            iconSize: 18; color: edit.hovered ? ZzzStyle.ink : ZzzStyle.paper
                                        }
                                        onClicked: card.beginEdit(row.modelData)
                                    }
                                    ShortcutDeleteButton {
                                        id: deleteButton
                                        visible: !!row.modelData.deleteRevision
                                        enabled: !save.running
                                        Accessible.name: "Delete " + row.modelData.comment
                                        onClicked: {
                                            card.beginEdit(row.modelData)
                                            card.confirmDelete = true
                                            card.forceActiveFocus()
                                        }
                                    }
                                }
                            }
                        }
                    }
                    RowLayout {
                        visible: !root.editing
                        Layout.preferredHeight: 26
                        Text { text: list.count + (list.count === 1 ? " SHORTCUT" : " SHORTCUTS"); color: ZzzStyle.accent; font { weight: Font.Black; italic: true; pixelSize: 14 } }
                        Item { Layout.fillWidth: true }
                        MaterialSymbol { text: "edit"; iconSize: 16; color: ZzzStyle.muted }
                        Text { text: "Edit shortcut      •      Esc   Close"; color: ZzzStyle.muted; font.bold: true }
                    }
                    Text {
                        visible: !!root.editing
                        text: root.error || (card.confirmDelete ? "Delete " + root.editing?.chord + "  ·  " + root.editing?.comment + "?"
                            : (root.creating ? "New shortcut" : "Edit shortcut") + "   /   WIN = SUPER")
                        textFormat: Text.PlainText
                        color: root.error || card.confirmDelete ? ZzzStyle.gold : ZzzStyle.paper
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        visible: (root.creating || root.editableAction) && !card.confirmDelete
                        TextField {
                            Layout.preferredHeight: 42
                            Layout.minimumWidth: 0
                            id: titleInput
                            Layout.preferredWidth: 1
                            Layout.fillWidth: true
                            placeholderText: "Name"
                            placeholderTextColor: ZzzStyle.muted
                            color: ZzzStyle.paper
                            padding: 11
                            background: Rectangle { radius: 12; color: "#ed19222e"; border.color: titleInput.activeFocus ? ZzzStyle.accent : ZzzStyle.line }
                            onAccepted: commandInput.forceActiveFocus()
                        }
                        ShortcutEditorButton {
                            enabled: !save.running
                            id: modeButton
                            property string otherCommand: ""
                            text: root.luaMode ? "LUA" : "SHELL"
                            Accessible.name: root.luaMode ? "Switch to Shell" : "Switch to Lua"
                            Layout.preferredWidth: 104
                            horizontalPadding: 0
                            background: Rectangle {
                                radius: 11
                                color: "#080808"
                                Rectangle {
                                    width: parent.width
                                    height: parent.height - 4
                                    y: modeButton.down ? 4 : 0
                                    radius: 11
                                    color: modeButton.hovered || modeButton.visualFocus || modeButton.down ? ZzzStyle.accent : ZzzStyle.paper
                                }
                            }
                            contentItem: Item {
                                Row {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: modeButton.down ? 2 : -2
                                    spacing: 6
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modeButton.text
                                        color: ZzzStyle.ink
                                        font { family: ZzzStyle.body; weight: Font.Black; pixelSize: 14 }
                                    }
                                    MaterialSymbol {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "swap_horiz"
                                        iconSize: 21
                                        color: ZzzStyle.ink
                                    }
                                }
                            }
                            ToolTip.visible: hovered
                            ToolTip.text: "Switch between a shell command and a Lua action"
                            onClicked: {
                                const previous = commandInput.text
                                commandInput.text = otherCommand
                                otherCommand = previous
                                root.luaMode = !root.luaMode
                                commandInput.forceActiveFocus()
                            }
                        }
                        TextField {
                            Layout.preferredHeight: 42
                            Layout.minimumWidth: 0
                            id: commandInput
                            Layout.preferredWidth: 1
                            Layout.fillWidth: true
                            placeholderText: root.luaMode ? "Lua action, e.g. hl.dsp.window.close()" : "Shell command, e.g. kitty -e htop"
                            placeholderTextColor: ZzzStyle.muted
                            color: ZzzStyle.paper
                            padding: 11
                            background: Rectangle { radius: 12; color: "#ed19222e"; border.color: commandInput.activeFocus ? ZzzStyle.accent : ZzzStyle.line }
                            onAccepted: input.forceActiveFocus()
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        visible: !!root.editing
                        TextField {
                            Layout.preferredHeight: 42
                            Layout.minimumWidth: 0
                            id: input
                            visible: !card.confirmDelete
                            Layout.fillWidth: true
                            placeholderText: "WIN + SHIFT + F8"
                            placeholderTextColor: ZzzStyle.muted
                            color: ZzzStyle.paper
                            padding: 11
                            background: Rectangle { color: "#ed19222e"; radius: 12; border.color: input.activeFocus ? ZzzStyle.accent : ZzzStyle.line }
                            rightPadding: deleteAction.visible ? 84 : 48
                            onAccepted: card.submit()
                            RoundButton {
                                id: mouseButton
                                anchors.right: parent.right
                                anchors.rightMargin: deleteAction.visible ? 42 : 5
                                anchors.verticalCenter: parent.verticalCenter
                                width: 32; height: 32
                                padding: 0
                                enabled: !save.running
                                Accessible.name: "Record mouse"
                                ToolTip.visible: hovered
                                ToolTip.text: Accessible.name
                                PointingHandInteraction {}
                                background: Rectangle { radius: 10; color: mouseButton.hovered ? ZzzStyle.accent : "#25ffffff" }
                                contentItem: MaterialSymbol {
                                    text: "mouse"
                                    iconSize: 19
                                    color: mouseButton.hovered ? ZzzStyle.ink : ZzzStyle.paper
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                                onClicked: {
                                    root.error = ""
                                    card.recording = true
                                    card.forceActiveFocus()
                                }
                            }
                            ShortcutDeleteButton {
                                id: deleteAction
                                visible: !!root.editing?.deleteRevision
                                anchors.right: parent.right
                                anchors.rightMargin: 5
                                anchors.verticalCenter: parent.verticalCenter
                                width: 32; height: 32
                                enabled: !save.running
                                onClicked: {
                                    root.error = ""
                                    card.confirmDelete = true
                                    card.forceActiveFocus()
                                }
                            }
                        }
                    }
                    RowLayout {
                        visible: !!root.editing
                        Layout.fillWidth: true
                        spacing: 10
                        ShortcutEditorButton {
                            enabled: !save.running
                            id: removeButton
                            visible: card.confirmDelete
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            text: "Confirm deletion"
                            foreground: ZzzStyle.ink
                            background: Rectangle { radius: 21; color: removeButton.hovered ? "#ffbbb5" : "#ff9990" }
                            onClicked: {
                                root.error = ""
                                save.apply("", null, null, true)
                            }
                        }
                        ShortcutEditorButton {
                            enabled: !save.running
                            id: cancelButton
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            text: "Cancel"
                            background: Rectangle { radius: 21; color: cancelButton.hovered ? "#394858" : "#eb202932"; border.color: "#60ffffff" }
                            onClicked: {
                                if (card.confirmDelete) { card.confirmDelete = false; root.error = ""; return }
                                root.editing = null
                                search.forceActiveFocus()
                            }
                        }
                        ShortcutEditorButton {
                            enabled: !save.running
                            visible: !card.confirmDelete
                            id: saveButton
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            text: "Save"
                            foreground: ZzzStyle.ink
                            background: Rectangle { color: saveButton.hovered ? Qt.lighter(ZzzStyle.accent, 1.15) : ZzzStyle.accent; radius: 21 }
                            onClicked: card.submit()
                        }
                    }
                }
            }
            // Capture only after the activating click has finished. The modal
            // layer consumes the recorded event so it cannot activate a row.
            Rectangle {
                anchors.fill: parent
                visible: card.recording
                color: "#bc080809"
                Rectangle {
                    anchors.centerIn: parent
                    color: ZzzStyle.panel
                    radius: 22
                    border.color: ZzzStyle.accent
                    width: Math.min(parent.width - 32, 472); height: 166
                    Column {
                        anchors.centerIn: parent
                        spacing: 10
                        MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: "mouse"; iconSize: 32; color: ZzzStyle.accent }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Click a mouse button or scroll"; color: ZzzStyle.paper; font { family: ZzzStyle.body; pixelSize: 20; bold: true } }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Hold modifiers or keep the current ones   ·   Esc to cancel"; color: ZzzStyle.muted; font.pixelSize: 13 }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                    preventStealing: true
                    onReleased: event => {
                        const offset = Math.round(Math.log2(event.button))
                        if (offset >= 0 && offset <= 15)
                            card.recordMouse("mouse:" + (272 + offset), event.modifiers)
                    }
                    onWheel: event => {
                        const d = event.angleDelta
                        if (!d.y && !d.x) return
                        const direction = Math.abs(d.y) >= Math.abs(d.x)
                            ? (d.y > 0 ? "up" : "down") : (d.x > 0 ? "left" : "right")
                        event.accepted = true
                        card.recordMouse("mouse_" + direction, event.modifiers)
                    }
                }
            }
        }
    }
}
