import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.settings
import Quickshell
import Quickshell.Hyprland

ContentPage {
    id: page
    forceWidth: true
    stickyPreviewItem: barPreviewPane
    ColumnLayout {
        id: barPreviewPane
        parent: page.stickyPreviewContainer
        anchors { top: parent.top; left: parent.left; right: parent.right }
        spacing: 8
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: page.stickyCompact ? 110 : Config.options.bar.vertical ? Math.min(390,page.height - 18) : 223
            radius: ZzzStyle.options.menuRadius
            color: ZzzStyle.options.menuCard
            BarSettingsPreview {
                id: preview
                anchors.fill: parent
                viewport: page
                stickyDetail: page.stickySplit
            }
        }
        StyledText {
            Layout.fillWidth: true
            visible: !preview.bar && !page.stickyCompact
            text: Translation.tr("Bar preview is unavailable on the selected screen")
            wrapMode: Text.Wrap
            color: ZzzStyle.options.muted
        }
    }

    function goTo(term) {
        const t = term.toLowerCase().trim()

        function findTarget(rootItem) {
            for (let i = 0; i < rootItem.children.length; i++) {
                let child = rootItem.children[i]
                if (child.title && child.title.toLowerCase().includes(t)) {
                    return child
                }
            }

            for (let i = 0; i < rootItem.children.length; i++) {
                let found = findTarget(rootItem.children[i])
                if (found) return found
            }
            return null
        }

        let target = findTarget(mainLayout)
        if (target) {
            let pos = target.mapToItem(mainLayout, 0, 0)
            page.contentY = Math.max(0, pos.y - 0)
        }
    }

    component FrameSlider: RowLayout {
        required property string label
        required property string icon
        required property int current
        required property int minimum
        required property int maximum
        signal edited(int pixels)
        spacing: 10
        MaterialSymbol { text: parent.icon; color: ZzzStyle.options.paper }
        Text {
            text: parent.label
            color: ZzzStyle.options.paper
            font { family: ZzzStyle.options.body; pixelSize: 15; bold: true }
        }
        StyledSlider {
            id: control
            Layout.fillWidth: true
            configuration: StyledSlider.Configuration.XS
            from: parent.minimum
            to: parent.maximum
            stepSize: 1
            value: parent.current
            onMoved: parent.edited(Math.round(value))
            usePercentTooltip: false
            highlightColor: ZzzStyle.options.accent
            trackColor: ZzzStyle.options.controlSurface
            handleColor: ZzzStyle.options.accent
            Accessible.name: parent.label
        }
        Text {
            Layout.preferredWidth: 55
            text: Math.round(control.value) + " px"
            color: ZzzStyle.options.paper
            font { family: ZzzStyle.options.body; pixelSize: 15; bold: true }
        }
    }

    property var allWidgets: [
        { id: "leftSidebarButton", name: Translation.tr("Left Sidebar Button"),  icon: "left_panel_open" },
        { id: "workspaces",        name: Translation.tr("Workspaces"),           icon: "steppers" },
        { id: "weatherBar",        name: Translation.tr("Weather"),              icon: "flare" },
        { id: "media",             name: Translation.tr("Media"),                icon: "music_note" },

        { id: "systemIcons",       name: Translation.tr("System Icons"),         icon: "info" },
        { id: "networkSpeed",      name: Translation.tr("Network Speed"),        icon: "network_check" },
        { id: "clockWidget",       name: Translation.tr("Clock"),                icon: "schedule" },
        { id: "utilButtons",       name: Translation.tr("Util Buttons"),         icon: "toggle_on" },
        { id: "sysTray",           name: Translation.tr("Tray"),                 icon: "inbox" },
        { id: "batteryIndicator",  name: Translation.tr("Battery"),              icon: "battery_android_frame_full" },
        { id: "activeWindow",      name: Translation.tr("Active Window"),        icon: "subtitles" },
        { id: "powerButton",       name: Translation.tr("Power Button"),         icon: "power_settings_new" },
        { id: "updatesCount",      name: Translation.tr("Updates"),              icon: "deployed_code_update" },
        { id: "docktoPanel",       name: Translation.tr("Dock to Panel"),        icon: "apps" },
        { id: "visualizer",        name: Translation.tr("Visualizer"),           icon: "graphic_eq" },
        { id: "hyprlandXkbIndicator",   name: Translation.tr("Keyboard Layout"), icon: "keyboard" },
        { id: "divisor",            name: Translation.tr("Divider"),             icon: "horizontal_distribute" },
    ]

    function availableFor() {
        let used = [
            ...Config.options.bar.layouts.leftLayout,
            ...Config.options.bar.layouts.middleLayout,
            ...Config.options.bar.layouts.rightLayout
        ]
        const multipleAllowed = ["visualizer", "divisor"]
        return allWidgets.filter(w => {
            if (w.id === "divisor" && Config.options.bar.borderless !== "transparent") return false
            return !used.includes(w.id) || multipleAllowed.includes(w.id)
        })
    }

    readonly property var screenNames: Quickshell.screens.map(s => s.name).filter(name => !!name)
    readonly property var shownScreenNames: screenNames.filter(name => Config.options.bar.screenList.length === 0 || Config.options.bar.screenList.includes(name))
    function toggleBarScreen(name) {
        if (!screenNames.includes(name)) return
        const configured = Config.options.bar.screenList.slice()
        let next = configured.length === 0 ? screenNames.slice() : configured
        if (shownScreenNames.includes(name)) {
            if (shownScreenNames.length <= 1) return
            next = next.filter(value => value !== name)
        } else if (!next.includes(name)) next.push(name)
        Config.options.bar.screenList = screenNames.every(name => next.includes(name)) && next.every(name => screenNames.includes(name)) ? [] : next
    }
    function moveLaneWidget(source, index, x, y) {
        const lanes = [leftLane, middleLane, rightLane]
        if (index < 0 || index >= source.layout.length) return false
        for (const target of lanes) {
            if (target === source || !target.contains(target.mapFromItem(null,x,y))) continue
            const from = source.layout.slice(), to = target.layout.slice()
            const item = from.splice(index, 1)[0]
            // Duplicate IDs are intentional only for visualizer and divider.
            if (to.includes(item) && !["visualizer", "divisor"].includes(item)) return false
            to.push(item)
            source.onUpdate(from)
            target.onUpdate(to)
            return true
        }
        return false
    }
    function getWidgetIcon(id) { return allWidgets.find(w => w.id === id)?.icon ?? "widgets" }
    function getWidgetName(id) {
        const w = allWidgets.find(w => w.id === id)
        return w ? w.name : id
    }

    ColumnLayout {
        id: mainLayout
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 20

        ContentSection {
            icon: "monitor"
            shape: MaterialShape.Shape.ClamShell
            visible: Quickshell.screens.length > 0
            title: Translation.tr("Screens")
            ContentSubsection {
                title: Translation.tr("Show bar on")

                ColumnLayout {
                    id: monitorsCol
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        id: allRow
                        Layout.fillWidth: true
                        implicitHeight: allSwitchItem.implicitHeight + 16 + 8
                        color: ZzzStyle.options.menuCard
                        topLeftRadius: Appearance.rounding.normal
                        topRightRadius: Appearance.rounding.normal
                        bottomLeftRadius: Appearance.rounding.unsharpenmore
                        bottomRightRadius: Appearance.rounding.unsharpenmore

                        ConfigSwitch {
                            optionsStyle: true
                            id: allSwitchItem
                            anchors { fill: parent; margins: 8 }
                            buttonIcon: "tv_displays"
                            text: Translation.tr("All")
                            enabled: Config.options.bar.screenList.length !== 0
                            onClicked: { Config.options.bar.screenList = [] }

                            Binding {
                                target: allSwitchItem
                                property: "checked"
                                value: Config.options.bar.screenList.length === 0
                                restoreMode: Binding.RestoreBinding
                            }
                        }
                    }

                    Repeater {
                        model: Quickshell.screens
                        delegate: Rectangle {
                            id: monitorRow
                            required property var modelData
                            required property int index
                            readonly property bool isLast: index === Quickshell.screens.length - 1

                            Layout.fillWidth: true
                            implicitHeight: switchItem.implicitHeight + 16 + 8
                            color: ZzzStyle.options.menuCard
                            topLeftRadius:     Appearance.rounding.unsharpenmore
                            topRightRadius:    Appearance.rounding.unsharpenmore
                            bottomLeftRadius:  isLast ? Appearance.rounding.normal : Appearance.rounding.unsharpenmore
                            bottomRightRadius: isLast ? Appearance.rounding.normal : Appearance.rounding.unsharpenmore

                            ConfigSwitch {
                                optionsStyle: true
                                id: switchItem
                                anchors { fill: parent; margins: 8 }
                                buttonIcon: "monitor"
                                text: monitorRow.modelData.name || Translation.tr("Screen") + " " + (monitorRow.index + 1)
                                enabled: !!monitorRow.modelData.name && (!page.shownScreenNames.includes(monitorRow.modelData.name) || page.shownScreenNames.length > 1)
                                onClicked: page.toggleBarScreen(monitorRow.modelData.name)

                                Binding {
                                    target: switchItem
                                    property: "checked"
                                    value: Config.options.bar.screenList.length === 0 || Config.options.bar.screenList.includes(monitorRow.modelData.name)
                                    restoreMode: Binding.RestoreBinding
                                }
                            }
                        }
                    }
                }
            }
        }

        ContentSection {
            icon: "splitscreen_add"
            shape: MaterialShape.Shape.Cookie6Sided
            title: Translation.tr("Bar layout")

            ConfigSelectionArray {
                optionsStyle: true
                visible: !Config.options.bar.vertical
                readonly property bool canMove: Config.options.bar.layouts.middleLayout.some(id => id !== "resources")
                enabled: canMove
                opacity: enabled ? 1 : .72
                Layout.fillWidth: true
                text: canMove ? Translation.tr("Move all center widgets") : Translation.tr("Center is empty")
                options: [{ displayName: Translation.tr("Left"), value: 0 },{ displayName: Translation.tr("Right"), value: 1 }]
                onSelected: side => {
                    const groups=Config.options.bar.layouts
                    const middle=groups.middleLayout.filter(id => id !== "resources")
                    if(side===0)groups.leftLayout=groups.leftLayout.slice().concat(middle)
                    else groups.rightLayout=middle.concat(groups.rightLayout.slice())
                    groups.middleLayout=[]
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 9
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: leftLane.implicitHeight + 24
                    radius: ZzzStyle.options.menuRadius
                    color: ZzzStyle.options.menuCard
                    LayoutSection {
                        id: leftLane
                        anchors.fill: parent; anchors.margins: 12
                        tryCrossLaneDrop: (index,x,y) => page.moveLaneWidget(leftLane, index,x,y)
                        getWidgetIcon: page.getWidgetIcon
                        sectionTitle: Config.options.bar.vertical ? Translation.tr("Top") : Translation.tr("Left")
                        layout: Config.options.bar.layouts.leftLayout.filter(id => id !== "resources")
                        availableWidgets: page.availableFor()
                        getWidgetName: page.getWidgetName
                        onUpdate: list => Config.options.bar.layouts.leftLayout = list
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: middleLane.implicitHeight + 24
                    radius: ZzzStyle.options.menuRadius
                    color: ZzzStyle.options.menuCard
                    LayoutSection {
                        id: middleLane
                        anchors.fill: parent; anchors.margins: 12
                        tryCrossLaneDrop: (index,x,y) => page.moveLaneWidget(middleLane, index,x,y)
                        getWidgetIcon: page.getWidgetIcon
                        sectionTitle: Translation.tr("Center")
                        layout: Config.options.bar.layouts.middleLayout.filter(id => id !== "resources")
                        availableWidgets: page.availableFor()
                        getWidgetName: page.getWidgetName
                        onUpdate: list => Config.options.bar.layouts.middleLayout = list
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: rightLane.implicitHeight + 24
                    radius: ZzzStyle.options.menuRadius
                    color: ZzzStyle.options.menuCard
                    LayoutSection {
                        id: rightLane
                        anchors.fill: parent; anchors.margins: 12
                        tryCrossLaneDrop: (index,x,y) => page.moveLaneWidget(rightLane, index,x,y)
                        getWidgetIcon: page.getWidgetIcon
                        sectionTitle: Config.options.bar.vertical ? Translation.tr("Bottom") : Translation.tr("Right")
                        layout: Config.options.bar.layouts.rightLayout.filter(id => id !== "resources")
                        availableWidgets: page.availableFor()
                        getWidgetName: page.getWidgetName
                        onUpdate: list => Config.options.bar.layouts.rightLayout = list
                    }
                }
            }
        }

        ContentSection {
            icon: "info"
            shape: MaterialShape.Shape.Square
            title: Translation.tr("System Icons")

            GroupedList {
                optionsStyle: true
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "volume_up"
                        text: Translation.tr("Volume")
                        readonly property bool configured: Config.options.bar.indicators.showVolume
                        checked: configured
                        onConfiguredChanged: if (checked !== configured) checked = configured
                        onCheckedChanged: Config.options.bar.indicators.showVolume = checked
                    }
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "mic_off"
                        text: Translation.tr("Muted microphone")
                        readonly property bool configured: Config.options.bar.indicators.showMutedMicrophone
                        checked: configured
                        onConfiguredChanged: if (checked !== configured) checked = configured
                        onCheckedChanged: Config.options.bar.indicators.showMutedMicrophone = checked
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "keyboard"
                        text: Translation.tr("Keyboard Layout")
                        readonly property bool configured: Config.options.bar.indicators.showKeyboardLayout
                        checked: configured
                        onConfiguredChanged: if (checked !== configured) checked = configured
                        onCheckedChanged: Config.options.bar.indicators.showKeyboardLayout = checked
                    }
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "wifi"
                        text: Translation.tr("Network")
                        readonly property bool configured: Config.options.bar.indicators.showNetwork
                        checked: configured
                        onConfiguredChanged: if (checked !== configured) checked = configured
                        onCheckedChanged: Config.options.bar.indicators.showNetwork = checked
                    }
                }
                ConfigSwitch {
                    optionsStyle: true
                    buttonIcon: "bluetooth"
                    text: Translation.tr("Bluetooth")
                    readonly property bool configured: Config.options.bar.indicators.showBluetooth
                    checked: configured
                    onConfiguredChanged: if (checked !== configured) checked = configured
                    onCheckedChanged: Config.options.bar.indicators.showBluetooth = checked
                }
            }
        }

        ContentSection {
            shape: MaterialShape.Shape.Cookie12Sided
            icon: "steppers"; title: Translation.tr("Workspaces")
            GroupedList {
                optionsStyle: true
                ConfigSwitch {
                    optionsStyle: true
                    buttonIcon: "counter_1"; text: Translation.tr("Always show numbers")
                    checked: Config.options.bar.workspaces.alwaysShowNumbers
                    onCheckedChanged: { Config.options.bar.workspaces.alwaysShowNumbers = checked; }
                }
                ConfigSelectionArray {
                    optionsStyle: true
                    text: Translation.tr("Numbers style")
                    icon: "looks_3"
                    currentValue: JSON.stringify(Config.options.bar.workspaces.numberMap)
                    onSelected: newValue => {
                        Config.options.bar.workspaces.numberMap = JSON.parse(newValue)
                    }
                    options: [
                        { displayName: Translation.tr("Normal"),    icon: "timer_10",        value: '[]' },
                        { displayName: Translation.tr("Han chars"), icon: "glyphs",          value: '["一","二","三","四","五","六","七","八","九","十","十一","十二","十三","十四","十五","十六","十七","十八","十九","二十"]' },
                        { displayName: Translation.tr("Roman"),     icon: "account_balance", value: '["I","II","III","IV","V","VI","VII","VIII","IX","X","XI","XII","XIII","XIV","XV","XVI","XVII","XVIII","XIX","XX"]' }
                    ]
                }
                ConfigSwitch {
                    optionsStyle: true
                    buttonIcon: "award_star"; text: Translation.tr("Show app icons")
                    checked: Config.options.bar.workspaces.showAppIcons
                    onCheckedChanged: { Config.options.bar.workspaces.showAppIcons = checked; }
                }
                ConfigSpinBox {
                    optionsStyle: true
                    icon: "view_column"; text: Translation.tr("Workspaces shown")
                    value: Config.options.bar.workspaces.shown
                    from: 1; to: 30
                    onValueChanged: { Config.options.bar.workspaces.shown = value; }
                }
                ConfigSelectionArray {
                    optionsStyle: true
                    text: Translation.tr("Indicator style")
                    icon: "page_control"
                    currentValue: Config.options.bar.workspaces.indicatorStyle ?? "icon"
                    onSelected: newValue => {
                        Config.options.bar.workspaces.indicatorStyle = newValue
                    }
                    options: [
                        { displayName: Translation.tr("Dots"),  icon: "radio_button_checked",   value: "dot" },
                        { displayName: Translation.tr("Icons"), icon: "interests",              value: "icon" },
                    ]
                }
            }
        }

        ContentSection {
            icon: "pivot_table_chart"
            shape: MaterialShape.Shape.Gem
            title: Translation.tr("Positioning & Styles")
            GroupedList {
                optionsStyle: true
                ConfigSelectionArray {
                    compactLabels: true
                    optionsStyle: true
                    text: Translation.tr("Bar position")
                    icon: "swap_vert"
                    currentValue: (Config.options.bar.bottom ? 1 : 0) | (Config.options.bar.vertical ? 2 : 0)
                    onSelected: newValue => Config.selectBarPosition(newValue)
                    options: [
                        { displayName: Translation.tr("Top"),    icon: "arrow_upward",   value: 0 },
                        { displayName: Translation.tr("Left"),   icon: "arrow_back",     value: 2 },
                        { displayName: Translation.tr("Bottom"), icon: "arrow_downward", value: 1 },
                        { displayName: Translation.tr("Right"),  icon: "arrow_forward",  value: 3 }
                    ]
                }
                ConfigSelectionArray {
                    compactLabels: true
                    optionsStyle: true
                    text: Translation.tr("Bar style")
                    icon: "style"
                    currentValue: Config.options.bar.cornerStyle
                    onSelected: newValue => { Config.options.bar.cornerStyle = newValue; }
                    options: [
                        { displayName: Translation.tr("Hug"),     icon: "line_curve", value: 0 },
                        { displayName: Translation.tr("Float"),   icon: "view_day",   value: 1 },
                        { displayName: Translation.tr("Islands"), icon: "crop_3_2",   value: 2 },
                        { displayName: Translation.tr("M3"), icon: "interests",   value: 3 },
                        { displayName: Translation.tr("Frame"), icon: "border_outer", value: 4 }
                    ]
                }
                ConfigSelectionArray {
                    compactLabels: true
                    optionsStyle: true
                    text: Translation.tr("Group style")
                    icon: "tab_group"
                    currentValue: Config.options.bar.borderless
                    onSelected: newValue => { Config.options.bar.borderless = newValue; }
                    options: [
                        { displayName: Translation.tr(""),          icon: "block",          value: "transparent" },
                        { displayName: Translation.tr("Pills"),     icon: "pill",           value: "pills" },
                        { displayName: Translation.tr("Separated"), icon: "view_column_2",  value: "separated" }
                    ]
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "variable_insert"
                        text: Translation.tr("Show Background")
                        enabled: Config.options.bar.cornerStyle === 0 || Config.options.bar.cornerStyle === 1
                        checked: Config.options.bar.cornerStyle === 4 || Config.options.bar.showBackground
                        onCheckedChanged: {
                            if (enabled) Config.options.bar.showBackground = checked;
                        }
                    }
                    ConfigSelectionArray {
                        compactLabels: true
                        Layout.fillWidth: true
                        optionsStyle: true
                        text: Translation.tr("Autohide")
                        icon: "preview_off"
                        currentValue: Config.options.bar.autoHide.enable
                        onSelected: newValue => { Config.options.bar.autoHide.enable = newValue; }
                        options: [
                            { displayName: Translation.tr("No"),  icon: "close", value: false },
                            { displayName: Translation.tr("Yes"), icon: "check", value: true }
                        ]
                    }
                }
            }
            GroupedList {
                optionsStyle: true
                visible: Config.options.bar.cornerStyle === 4
                FrameSlider {
                    icon: "border_outer"
                    label: Translation.tr("Frame thickness")
                    minimum: 1
                    maximum: 32
                    current: Config.options.bar.frameThickness
                    onEdited: pixels => Config.options.bar.frameThickness = pixels
                }
                FrameSlider {
                    icon: "rounded_corner"
                    label: Translation.tr("Corner radius")
                    minimum: 0
                    maximum: 64
                    current: Config.options.bar.frameRadius
                    onEdited: pixels => Config.options.bar.frameRadius = pixels
                }
            }

        }

        ContentSection {
            icon: "notifications"
            shape: MaterialShape.Shape.Bun
            title: Translation.tr("Notifications")

            GroupedList {
                optionsStyle: true
                ConfigSwitch {
                    optionsStyle: true
                    buttonIcon: "notifications"
                    text: Translation.tr("Notifications")
                    readonly property bool configured: Config.options.bar.indicators.showNotifications
                    checked: configured
                    onConfiguredChanged: if (checked !== configured) checked = configured
                    onCheckedChanged: Config.options.bar.indicators.showNotifications = checked
                }
                ConfigComboBox { // too much items for configselectionarray - I know it's not the best place to put this but I can change it later
                    text: Translation.tr("Popup position")
                    buttonIcon: "my_location"
                    currentValue: Config.options.notifications.position
                    fieldWidth: 50
                    onSelected: newValue => {
                        Config.options.notifications.position = newValue;
                    }
                    model: [
                        {
                            displayName: Translation.tr("Top left"),
                            value: "top_left"
                        },
                        {
                            displayName: Translation.tr("Top center"),
                            value: "top_center"
                        },
                        {
                            displayName: Translation.tr("Top right"),
                            value: "top_right"
                        },
                        {
                            displayName: Translation.tr("Bottom left"),
                            value: "bottom_left"
                        },
                        {
                            displayName: Translation.tr("Bottom center"),
                            value: "bottom_center"
                        },
                        {
                            displayName: Translation.tr("Bottom right"),
                            value: "bottom_right"
                        }
                    ]
                }
                ConfigSwitch {
                    optionsStyle: true
                    buttonIcon: "counter_2"
                    text: Translation.tr("Unread indicator: show count")
                    checked: Config.options.bar.indicators.notifications.showUnreadCount
                    onCheckedChanged: { Config.options.bar.indicators.notifications.showUnreadCount = checked; }
                }
                ConfigSpinBox {
                    optionsStyle: true
                    icon: "av_timer"
                    text: Translation.tr("Timeout duration (if not defined by notification) (ms)")
                    value: Config.options.notifications.timeout
                    from: 1000
                    to: 60000
                    stepSize: 1000
                    onValueChanged: {
                        Config.options.notifications.timeout = value;
                    }
                }
            }
        }

        ContentSection {
            shape: MaterialShape.Shape.Square
            icon: "inbox_customize"
            title: Translation.tr("Tray")
            GroupedList {
                optionsStyle: true
                ConfigSwitch {
                    optionsStyle: true
                    buttonIcon: "keep"; text: Translation.tr("Make icons pinned by default")
                    checked: Config.options.tray.invertPinnedItems
                    onCheckedChanged: { Config.options.tray.invertPinnedItems = checked; }
                }
                ConfigSwitch {
                    optionsStyle: true
                    buttonIcon: "colors"; text: Translation.tr("Tint icons")
                    checked: Config.options.tray.monochromeIcons
                    onCheckedChanged: { Config.options.tray.monochromeIcons = checked; }
                }
            }
        }

        ContentSection {
            icon: "vertical_align_center"
            shape: MaterialShape.Shape.Diamond
            title: Translation.tr("Divider")

            GroupedList {
                optionsStyle: true
                ConfigSelectionArray {
                    optionsStyle: true
                    text: Translation.tr("Style")
                    icon: "style"
                    currentValue: Config.options.bar.divider.style
                    onSelected: newValue => { Config.options.bar.divider.style = newValue; }
                    options: [
                        { displayName: Translation.tr("Line"),  icon: "more_vert",       value: "rect" },
                        { displayName: Translation.tr("Dot"),   icon: "fiber_manual_record", value: "dot" },
                        { displayName: Translation.tr("Space"), icon: "space_bar",       value: "space" }
                    ]
                }
                ConfigSpinBox {
                    optionsStyle: true
                    icon: "width"
                    enabled: Config.options.bar.divider.style === "space"
                    text: Translation.tr("Space width (px)")
                    value: Config.options.bar.divider.spacing
                    from: 4
                    to: 100
                    stepSize: 2
                    onValueChanged: {
                        Config.options.bar.divider.spacing = value;
                    }
                }
            }
        }

        ContentSection {
            icon: "buttons_alt"
            shape: MaterialShape.Shape.SoftBurst
            title: Translation.tr("Utility buttons")

            GroupedList {
                optionsStyle: true
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "screenshot_region"
                        text: Translation.tr("Screen snip")
                        checked: Config.options.bar.utilButtons.showScreenSnip
                        onCheckedChanged: { Config.options.bar.utilButtons.showScreenSnip = checked }
                    }
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "colorize"
                        text: Translation.tr("Color picker")
                        checked: Config.options.bar.utilButtons.showColorPicker
                        onCheckedChanged: { Config.options.bar.utilButtons.showColorPicker = checked }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "keyboard"
                        text: Translation.tr("Keyboard toggle")
                        checked: Config.options.bar.utilButtons.showKeyboardToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showKeyboardToggle = checked }
                    }
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "mic"
                        text: Translation.tr("Mic toggle")
                        checked: Config.options.bar.utilButtons.showMicToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showMicToggle = checked }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "dark_mode"
                        text: Translation.tr("Dark/Light toggle")
                        checked: Config.options.bar.utilButtons.showDarkModeToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showDarkModeToggle = checked }
                    }
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "speed"
                        text: Translation.tr("Performance Profile")
                        checked: Config.options.bar.utilButtons.showPerformanceProfileToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showPerformanceProfileToggle = checked }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "screen_record"
                        text: Translation.tr("Record Screen")
                        checked: Config.options.bar.utilButtons.showScreenRecord
                        onCheckedChanged: { Config.options.bar.utilButtons.showScreenRecord = checked }
                    }
                    ConfigSwitch {
                        optionsStyle: true
                        buttonIcon: "imagesmode"
                        text: Translation.tr("Wallpapers Toggle")
                        checked: Config.options.bar.utilButtons.showWallpaperToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showWallpaperToggle = checked }
                    }
                }
            }
        }

        ContentSection {
            icon: "music_note"
            shape: MaterialShape.Shape.Sunny
            title: Translation.tr("Media")

            GroupedList {
                optionsStyle: true
                ConfigTextArea {
                    id: preferredPlayerField
                    Layout.fillWidth: true
                    buttonIcon: "play_circle"
                    text: Translation.tr("Preferred Player")
                    placeholderText: Translation.tr("e.g. spotify, firefox")
                    value: Config.options.bar.media.preferredPlayer
                    onValueChanged: {
                        mediaDebounceTimer.restart();
                    }

                    Timer {
                        id: mediaDebounceTimer
                        interval: 600
                        repeat: false
                        onTriggered: {
                            Config.options.bar.media.preferredPlayer = preferredPlayerField.value;
                        }
                    }
                }
                ConfigSwitch {
                    optionsStyle: true
                    buttonIcon: "keep"; text: Translation.tr("Pin media controls")
                    checked: Config.options.bar.media.alwaysVisible
                    onCheckedChanged: { Config.options.bar.media.alwaysVisible = checked; }
                }
                ConfigSwitch {
                    optionsStyle: true
                    buttonIcon: "titlecase"; text: Translation.tr("Show only title")
                    checked: Config.options.bar.media.onlyTitle
                    onCheckedChanged: { Config.options.bar.media.onlyTitle = checked; }
                }
                ConfigSpinBox {
                    optionsStyle: true
                    icon: "width"
                    text: Translation.tr("Max media width")
                    value: Config.options.bar.media.maxWidth
                    from: 100
                    to: 500
                    stepSize: 10
                    onValueChanged: {
                        Config.options.bar.media.maxWidth = value;
                    }
                }
            }
        }

        ContentSection {
            shape: MaterialShape.Shape.Puffy
            icon: "tooltip"; title: Translation.tr("Tooltips")
            GroupedList {
                optionsStyle: true
                ConfigSwitch {
                    optionsStyle: true
                    buttonIcon: "ads_click"; text: Translation.tr("Click to show")
                    checked: Config.options.bar.tooltips.clickToShow
                    onCheckedChanged: { Config.options.bar.tooltips.clickToShow = checked; }
                }
            }
        }
    }
}
