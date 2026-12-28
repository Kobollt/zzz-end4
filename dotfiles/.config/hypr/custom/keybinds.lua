--##! Wallpapers
hl.bind("SUPER + SHIFT + W", hl.dsp.global("quickshell:wallpaperSelectorToggle"), { description = "Wallpapers: Toggle wallpaper selector" })
hl.bind("SUPER + W", hl.dsp.exec_cmd("~/.config/hypr/custom/scripts/Wallpaper.sh"), { description = "Wallpapers: Random wallpaper" })


--##! Pyprland
hl.bind("SUPER + A", hl.dsp.exec_cmd("pypr toggle term"), { description = "Pyprland: Toggle 'term' scratchpad visibility" })
hl.bind("SUPER + X", hl.dsp.exec_cmd("pypr toggle_special minimized"), { description = "Pyprland: Toggle window from/to 'minimized' special workspace" })

hl.bind("SUPER + SHIFT + X", hl.dsp.exec_cmd("hyprctl dispatch togglespecialworkspace minimized"), { description = "Pyprland: Toggle 'minimized' special workspace visibility" })

hl.bind("SUPER + SHIFT + Z", hl.dsp.exec_cmd("pypr zoom ++0.5"), { description = "Pyprland: Zooms in the focused workspace" })
hl.bind("SUPER + Z", hl.dsp.exec_cmd("pypr zoom"), { description = "Pyprland: Toggle zooming" })
