# Zenless Zone Zero Shell for Hyprland

## Preview

![Desktop with the framed bar, clock, and dock](screenshots/desktop.png)

| Lock screen | Wallpapers |
| --- | --- |
| [![Lock screen with the gear dial](screenshots/lock.png)](screenshots/lock.png) | [![Wallpaper selector](screenshots/wallpapers.png)](screenshots/wallpapers.png) |
| **Options** | **Shortcuts** |
| [![Quick settings](screenshots/options.png)](screenshots/options.png) | [![Shortcut browser](screenshots/shortcuts.png)](screenshots/shortcuts.png) |

These previews use the shell’s QML components with a sample profile. The desktop preview hides the media widget, tray, and window title. Personal wallpapers and the separate SDDM theme are not bundled.

## What changed

**zzz-end4** builds on [end4-pC](https://github.com/pctrade/end4-pC) and [illogical-impulse](https://github.com/end-4/dots-hyprland).

- A framed bar, a hover-reveal dock, redesigned Options, and a lock screen with a gear dial.
- A wallpaper picker that follows changes made from the desktop or a keyboard shortcut.
- **Win + /** opens a searchable shortcut browser. Try `WIN /` or `WIN + /`. Click a pencil to edit a keyboard binding. The editor saves the previous file with a `.zzz-backup` suffix.
- **Win + Tab** opens the overview with improved app icons. Type `?`, choose a command, and press **Enter** to insert its prefix. Use `?query` for web search, `!URL` for YouTube or Pinterest, or `!` to use the clipboard.

<details>
<summary>Application search and command help</summary>

<img src="screenshots/apps.png" alt="Application search" width="48%" align="top"> <img src="screenshots/commands.png" alt="Command prefixes" width="48%" align="top">

</details>

## Installation

This repository contains the Quickshell configuration. It runs directly from QML and requires no compilation. Tested on Arch Linux with Hyprland 0.57.2 and Quickshell 0.3.2.

### 1. Prepare the desktop

Start with a working [end4 Hyprland setup](https://github.com/end-4/dots-hyprland) using Lua. Keep its shell dependencies, scripts, and Material Symbols Rounded font. Install Git, Python 3, Quickshell, and Papirus icons. For downloads, also install yt-dlp, FFmpeg, Node.js, and gallery-dl.

### 2. Install the shell

Stop your current shell. Back up any existing `~/.config/quickshell/zzz-end4` directory and your Hyprland configuration before proceeding.

```sh
mkdir -p ~/.config/quickshell
git clone https://github.com/Kobollt/zzz-end4.git ~/.config/quickshell/zzz-end4
```

### 3. Configure startup

In `~/.config/hypr/hyprland/variables.lua`, set the shell name used by end4’s startup command.

```lua
hl.env("qsConfig", "zzz-end4")
```

### 4. Check the key bindings

In `~/.config/hypr/hyprland/keybinds.lua`, add any missing bindings below. The shortcut editor reads literal keyboard bindings from this file and `~/.config/hypr/custom/keybinds.lua`.

```lua
hl.bind("SUPER + Tab", hl.dsp.global("quickshell:overviewWorkspacesToggle"), { description = "Toggle overview" })
hl.bind("SUPER + Slash", hl.dsp.global("quickshell:cheatsheetToggle"), { description = "Toggle cheatsheet" })
hl.bind("SUPER + Escape", hl.dsp.global("quickshell:settingsToggle"), { description = "Toggle settings" })
```

In `~/.config/hypr/hyprland/rules.lua`, replace any existing animation rule for the shortcut overlay with the following rule. The shell handles the opening animation so it only plays once when moving between displays.

```lua
hl.layer_rule({
    match = { namespace = "quickshell:cheatsheet" },
    no_anim = true
})
```

### 5. Launch and verify

```sh
hyprctl reload
hyprctl configerrors
qs -c zzz-end4
```

Press **Win + Escape** to open Options and choose your wallpaper. On subsequent logins, end4 starts the configured shell automatically.

For weather, set `OPENWEATHER_API_KEY` or store your key in `~/.config/illogical-impulse/openweather.key`. If SyncSound lacks an icon, install its Linux icon at `~/.local/share/icons/hicolor/512x512/apps/syncsound.png`.

[GPLv3](LICENSE) covers the code. Third-party artwork and fonts belong to their respective owners.

> [!WARNING]
> AI tools assisted with the interface design, code, documentation, and tests. Review the scripts and back up your configuration before installing, especially before changing lock-screen or login settings.
