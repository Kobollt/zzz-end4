# Zenless Zone Zero Shell for Hyprland

## Установка и обновление на Arch Linux

Запустите команду в терминале от обычного пользователя.

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/Kobollt/zzz-end4/main/bootstrap.sh)"
```

Скрипт скачает zzz-end4 или обновит существующую копию в `~/.config/quickshell/zzz-end4`, затем запустит [полную установку](install.sh). Она обновляет пакеты Arch, сохраняет резервные копии заменяемых настроек и устанавливает профиль Hyprland, Kitty, Zsh, Matugen и тему SDDM.

При обновлении установщик добавляет недостающие файлы и заменяет отличающиеся файлы профиля с резервной копией в `~/.local/state/zzz-end4/backups/`. Существующие обои, `~/.config/illogical-impulse/config.json` и пользовательский `~/.config/hypr/custom/general.lua` сохраняются. При переходе со старой версии установщик переносит настройки из отдельного файла Hyprland в `custom/general.lua` и сохраняет старые файлы в той же резервной копии.

После установки перезагрузите компьютер и выберите **Hyprland**. [Подробности и список пакетов](requires/README.md) · [Скрипт запуска](bootstrap.sh)

## Preview

![Desktop with the framed bar, clock, and dock](screenshots/desktop.png)

| Lock screen | Wallpapers |
| --- | --- |
| [![Lock screen with the gear dial](screenshots/lock.png)](screenshots/lock.png) | [![Wallpaper selector](screenshots/wallpapers.png)](screenshots/wallpapers.png) |
| **Options** | **Shortcuts** |
| [![Quick settings](screenshots/options.png)](screenshots/options.png) | [![Shortcut browser](screenshots/shortcuts.png)](screenshots/shortcuts.png) |

These previews use the shell’s QML components with a sample profile. The desktop preview hides the media widget, tray, and window title. Four wallpapers and a static SDDM installer are included.

## What changed

**zzz-end4** builds on [end4-pC](https://github.com/pctrade/end4-pC) and [illogical-impulse](https://github.com/end-4/dots-hyprland).

- A framed bar, a dock with optional hover reveal, redesigned Options, and a lock screen with a gear dial.
- A wallpaper picker that follows changes made from the desktop or a keyboard shortcut.
- **Win + /** opens a searchable shortcut browser. Try `WIN /` or `WIN + /`. The overlay stays on the display where you opened it. Use **+ New shortcut** or **Ctrl + N** to bind a command, or click a pencil to change a keyboard or mouse shortcut. Click the trash icon beside any standalone shortcut and confirm to delete it. Use the pencil in any category to edit the name, keys and action. Switch between **Shell** and **Lua** to enter a terminal command or a Hyprland dispatcher such as `hl.dsp.window.close()`. After a change, the reset arrow restores the original name, action and keys together. Older edits only stored the keys.
- **Win + Tab** opens the overview with improved app icons. Type `?`, choose a command, and press **Enter** to insert its prefix. Use `?query` for web search, `!URL` for YouTube or Pinterest, or `!` to use the clipboard.

<details>
<summary>Application search and command help</summary>

<img src="screenshots/apps.png" alt="Application search" width="48%" align="top"> <img src="screenshots/commands.png" alt="Command prefixes" width="48%" align="top">

</details>

## Installation

For the complete Arch desktop, follow the [installation and requirements guide](requires/README.md). It includes Hyprland Lua, key bindings, Firefox, Kitty, Zsh, Matugen, the Python color tools and wallpapers. Run `bash install.sh` from the clone as your desktop user. The installer upgrades Arch packages, backs up matching profile files, installs and selects the ZZZ SDDM theme and enables SDDM on the next boot. It asks before switching from another display manager.

The steps below are for a **shell-only** installation on an existing end4 desktop. Skip them if you installed the complete profile.

### 1. Prepare the desktop

Keep your existing Hyprland Lua configuration and check [dependencies](requires/arch.txt). The shell uses the Material Symbols Rounded font.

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

In `~/.config/hypr/hyprland/keybinds.lua`, add any missing bindings below. The editor reads literal `hl.bind("…", …)` entries in this file and `~/.config/hypr/custom/keybinds.lua`. Make sure your end4 configuration loads the custom file when present. New commands go there. Both files support editing and deletion. The editor preserves binding options and checks Lua syntax with `luac` before saving. The editor keeps the previous file as `.lua.zzz-backup` and stores the original binding in a Lua comment above each edited action. Previous commands remain visible in that file until reset or deletion.

Use `WIN + SHIFT + F8` or click **Record mouse** and press a mouse button or scroll. Hold modifiers during capture or keep the ones in the shortcut field. Press **Esc** to cancel recording. You can also enter a code such as `WIN + mouse:277`. Left and right clicks require a modifier to preserve normal desktop input. Drag and resize actions require a button. Saving reloads Hyprland. The command runs when you press the shortcut.

```lua
hl.bind("SUPER + Tab", hl.dsp.global("quickshell:overviewWorkspacesToggle"), { description = "Toggle overview" })
hl.bind("SUPER + Slash", hl.dsp.global("quickshell:cheatsheetToggle"), { description = "Toggle cheatsheet" })
hl.bind("SUPER + Escape", hl.dsp.global("quickshell:settingsToggle"), { description = "Toggle settings" })
```

In `~/.config/hypr/hyprland/rules.lua`, replace any existing animation rule for the shortcut overlay with the following rule. The shell handles the opening animation and keeps the overlay on its original monitor until closed.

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

## Updating only the shell

Run these commands from your desktop session. Close Options first. If Git reports a conflict or a divergent branch, stop and preserve local changes before updating.

```sh
cd ~/.config/quickshell/zzz-end4 && git pull --ff-only origin main
```

Quickshell watches its configuration. To restart just this shell after a successful pull, run the following while unlocked.

```sh
qs -c zzz-end4 kill
qs -c zzz-end4 -d
```

To add the four backgrounds without overwriting existing files, use

```sh
pictures="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")"
mkdir -p "$pictures/Wallpapers"
cp -n ~/.config/quickshell/zzz-end4/Wallpapers/* "$pictures/Wallpapers/"
```

The wallpaper browser falls back to Home if Wallpapers is missing. **Ctrl+F** searches Options. For a camera cutout, open **Bar → Bar layout** and move the center group left or right. Dragging reorders items within a group. Dock hover reveal defaults to off for new profiles. Existing preferences remain under **Interface → Dock**.

### Login screen on a second machine

The full installer includes SDDM. With SDDM, Kitty and Pillow already installed, **Options → Login and lock → SDDM → Apply** will also install a missing ZZZ theme and select it before saving your changes. Confirm sudo in Kitty. Preview runs without sudo and closes with Ctrl+Q. The theme includes the silent TV intro. Apply also installs it on older static themes.

Apply changes the theme for SDDM and leaves the active display manager and session running. Use `bash install.sh` for package installation and service setup.

### Fingerprint prompts

The lock screen uses its existing fprintd PAM service. Polkit displays the authentication service's instructions. For terminal sudo the centered notice is informational and appears when fprintd emits a sensor request. The shell never reads the terminal password. Check which application requested authentication before touching the reader. Register a finger with fprintd and configure sudo and Polkit through your distribution's PAM setup if needed. Installing or updating the shell does not change PAM.
