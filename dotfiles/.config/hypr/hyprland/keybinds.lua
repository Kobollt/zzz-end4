require("hyprland.lib")
require("hyprland.variables")
if is_file_exists(HOME .. "/.config/hypr/custom/variables.lua") then
    require("custom.variables")
end

local qsScripts = "$HOME/.config/quickshell/$qsConfig/scripts"
local hyprScripts = "$HOME/.config/hypr/hyprland/scripts"
local qsIpcCall = "qs -c $qsConfig ipc call"
local qsIsAlive = qsIpcCall .. " TEST_ALIVE"

hl.bind("SUPER + escape", hl.dsp.global("quickshell:settingsToggle"), {description = "Toggle settings"})

-- ## !
-- # Shell
-- Interrupts (quickshell)
local interrupts = {
    "CTRL + SUPER_R",
    "SUPER + mouse:272", "SUPER + mouse:273", "SUPER + mouse:274",
    "SUPER + mouse:275", "SUPER + mouse:276", "SUPER + mouse:277",
    "SUPER + mouse_up", "SUPER + mouse_down"
}

for _, key in ipairs(interrupts) do
    hl.bind(key, hl.dsp.global("quickshell:searchToggleReleaseInterrupt"))
end

-- Toggles & Overview
hl.bind("SUPER + Tab", hl.dsp.global("quickshell:overviewWorkspacesToggle"), { description = "Toggle overview" })
hl.bind("ALT + Tab", hl.dsp.global("quickshell:overviewWorkspacesToggle"))
hl.bind("SUPER + V", hl.dsp.global("quickshell:overviewClipboardToggle"), { description = "Clipboard history" })
hl.bind("SUPER + Period", hl.dsp.global("quickshell:overviewEmojiToggle"), { description = "Emoji picker" })
hl.bind("SUPER + SHIFT + A", hl.dsp.global("quickshell:sidebarLeftToggle"), { description = "Toggle left sidebar" })
hl.bind("SUPER + B", hl.dsp.global("quickshell:sidebarRightToggle"), { description = "Toggle right sidebar" })
hl.bind("SUPER + Slash", hl.dsp.global("quickshell:cheatsheetToggle"), { description = "Toggle cheatsheet" })
hl.bind("SUPER + G", hl.dsp.global("quickshell:overlayToggle"), { description = "Toggle overlay" })
hl.bind("SUPER + J", hl.dsp.global("quickshell:barToggle"), { description = "Toggle bar" })

-- Media & System
hl.bind("F3", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%+ -l 1.5"))
hl.bind("F2", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%-"))
hl.bind("F4", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SINK@ toggle"))
hl.bind("F7", hl.dsp.exec_cmd("playerctl play-pause"))

-- headphones keybinds
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"))
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"))
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"))

-- Fallback/Session
hl.bind("CTRL + ALT + Delete", hl.dsp.exec_cmd(qsIpcCall .. " TEST_ALIVE || pkill wlogout || wlogout -p layer-shell"))

-- Maintenance
hl.bind("CTRL + SUPER + R", hl.dsp.exec_cmd("qs -c zzz-end4 kill; qs -c zzz-end4 -d"))
hl.bind("CTRL + SUPER + P", hl.dsp.global("quickshell:panelFamilyCycle"))

-- Screen snip (Region)
hl.bind("PRINT", hl.dsp.global("quickshell:regionScreenshot"))

-- Color picker
hl.bind("SUPER + SHIFT + C", hl.dsp.exec_cmd("hyprpicker -a"),
    { description = "Utilities: Pick color #RRGGBB >> clipboard" })

-- Screen Recording
-- Fullscreen (no sound)
hl.bind("SUPER + SHIFT + ALT + PRINT", hl.dsp.exec_cmd(qsScripts .. "/videos/record.sh --fullscreen"),
    { locked = true, description = "Utilities: Record screen (no sound)" })

-- Fullscreen (with sound)
hl.bind("SUPER + SHIFT + PRINT", hl.dsp.exec_cmd(qsScripts .. "/videos/record.sh --fullscreen --sound"),
    { locked = true, description = "Utilities: Record screen (with sound)" })

-- ## !
-- # Window
-- Mouse actions
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind("SUPER + mouse:274", hl.dsp.window.drag(), { mouse = true })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Focus
hl.bind("SUPER + LEFT", hl.dsp.focus({ direction = "l" }))
hl.bind("SUPER + RIGHT", hl.dsp.focus({ direction = "r" }))
hl.bind("SUPER + UP", hl.dsp.focus({ direction = "u" }))
hl.bind("SUPER + DOWN", hl.dsp.focus({ direction = "d" }))
hl.bind("SUPER + BRACKETLEFT", hl.dsp.focus({ direction = "l" }))
hl.bind("SUPER + BRACKETRIGHT", hl.dsp.focus({ direction = "r" }))

-- Move window
hl.bind("SUPER + SHIFT + LEFT", hl.dsp.window.move({ direction = "l" }))
hl.bind("SUPER + SHIFT + RIGHT", hl.dsp.window.move({ direction = "r" }))
hl.bind("SUPER + SHIFT + UP", hl.dsp.window.move({ direction = "u" }))
hl.bind("SUPER + SHIFT + DOWN", hl.dsp.window.move({ direction = "d" }))

-- Close/Kill
hl.bind("ALT + F4", hl.dsp.window.close())
hl.bind("SUPER + Q", hl.dsp.window.close())
hl.bind("ALT + Q", hl.dsp.window.close())
hl.bind("SUPER + SHIFT + Q", hl.dsp.exec_cmd("hyprctl kill"))

-- -- Resize active (Broken rn)
-- hl.bind("ALT + LEFT",  hl.dispatch("resizeactive", "-30 0"), { repeating = true })
-- hl.bind("ALT + RIGHT", hl.dispatch("resizeactive", "30 0"),  { repeating = true })
-- hl.bind("ALT + UP",    hl.dispatch("resizeactive", "0 -30"), { repeating = true })
-- hl.bind("ALT + DOWN",  hl.dispatch("resizeactive", "0 30"),  { repeating = true })

-- Fullscreen/Maximize
hl.bind("SUPER + SHIFT + D", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
hl.bind("SUPER + SHIFT + F", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
hl.bind("ALT + F", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
hl.bind("ALT + SHIFT + F", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
hl.bind("ALT + D", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))

-- Move to workspace (using code)
for i = 1, 10 do
    hl.bind("SUPER + SHIFT + " .. (i % 10), function()
        hl.dispatch(hl.dsp.window.move({ workspace = workspace_in_group(i), follow = false }))
    end, { description = "Window: Send to workspace " .. i })
end

-- Workspace scrolling
hl.bind("SUPER + SHIFT + mouse_down", hl.dsp.window.move({ workspace = "r-1" }))
hl.bind("SUPER + SHIFT + mouse_up", hl.dsp.window.move({ workspace = "r+1" }))
hl.bind("SUPER + ALT + mouse_down", hl.dsp.window.move({ workspace = "-1" }))
hl.bind("SUPER + ALT + mouse_up", hl.dsp.window.move({ workspace = "+1" }))

-- ##! Workspace
-- # Switching
for i = 1, 10 do
    hl.bind("SUPER + " .. (i % 10), function()
        hl.dispatch(hl.dsp.focus({ workspace = workspace_in_group(i) }))
    end, { description = "Workspace: Focus " .. i })
end

-- Focus left/right (CTRL + SUPER)
hl.bind("CTRL + SUPER + RIGHT", hl.dsp.focus({ workspace = "r+1" }))
hl.bind("CTRL + SUPER + LEFT", hl.dsp.focus({ workspace = "r-1" }))

-- Workspace scrolling (Mouse)
hl.bind("SUPER + mouse_up", hl.dsp.focus({ workspace = "+1" }))
hl.bind("SUPER + mouse_down", hl.dsp.focus({ workspace = "-1" }))
hl.bind("CTRL + SUPER + mouse_up", hl.dsp.focus({ workspace = "r+1" }))
hl.bind("CTRL + SUPER + mouse_down", hl.dsp.focus({ workspace = "r-1" }))

-- Special workspace
hl.bind("SUPER + mouse:275", hl.dsp.workspace.toggle_special("special"), { description = "Workspace: Toggle special" })

-- ##! Session
hl.bind("SUPER + L", hl.dsp.exec_cmd(" qs -c zzz-end4 ipc call lock activate"), { description = "Session: Lock" })

-- Suspend system
hl.bind("SUPER + SHIFT + L", hl.dsp.exec_cmd("systemctl suspend || loginctl suspend"),
    { description = "Session: Suspend system" })


-- ##! Apps
hl.bind("SUPER + T", hl.dsp.exec_cmd("kitty -1"), { description = "Apps: Launch Terminal" })

-- File manager
hl.bind("SUPER + E", hl.dsp.exec_cmd(hyprScripts .. "/launch_first_available.sh 'nautilus' 'dolphin' 'nemo' 'thunar' '${TERMINAL}' 'kitty -1 zsh -c yazi'"), { description = "Apps: Launch File Manager" })

-- Messaging & Media
hl.bind("SUPER + F1", function()
    dofile(os.getenv("HOME") .. "/.config/hypr/hyprland/scripts/apps/telegram.lua")
end)
hl.bind("SUPER + F2", function()
    dofile(os.getenv("HOME") .. "/.config/hypr/hyprland/scripts/apps/meowsic.lua")
end)

-- Web & Dev
hl.bind("SUPER + F", function()
    dofile(os.getenv("HOME") .. "/.config/hypr/hyprland/scripts/apps/firefox.lua")
end)
hl.bind("SUPER + C", function()
    dofile(os.getenv("HOME") .. "/.config/hypr/hyprland/scripts/apps/code.lua")
end)
hl.bind("SUPER + D", function()
    dofile(os.getenv("HOME") .. "/.config/hypr/hyprland/scripts/apps/discord.lua")
end)

-- Office
hl.bind("CTRL + SUPER + SHIFT + ALT + W", hl.dsp.exec_cmd(hyprScripts .. "/launch_first_available.sh 'wps' 'onlyoffice-desktopeditors' 'libreoffice'"), { description = "Apps: Office Suite" })

-- System Tools
hl.bind("CTRL + SUPER + V", hl.dsp.exec_cmd(hyprScripts .. "/launch_first_available.sh 'pavucontrol-qt' 'pavucontrol'"), { description = "Apps: Volume Mixer" })

-- Settings
hl.bind("SUPER + I", hl.dsp.global("quickshell:settingsToggle"), { description = "Apps: Settings" })

-- Task Manager
hl.bind("CTRL + SHIFT + ESCAPE", hl.dsp.exec_cmd(hyprScripts .. "/launch_first_available.sh 'gnome-system-monitor' 'plasma-systemmonitor --page-name Processes' 'command -v btop && kitty -1 zsh -c btop'"), { description = "Apps: Task Manager" })
