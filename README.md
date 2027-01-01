# Zenless Zone Zero Shell for Hyprland

## Установка и обновление на Arch Linux

Запустите команду в терминале от обычного пользователя.

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/Kobollt/zzz-end4/main/bootstrap.sh)"
```

Скрипт скачает или обновит zzz-end4 в `~/.config/quickshell/zzz-end4`, проверит зависимости Arch и установит недостающие файлы профиля Hyprland, Kitty, Zsh, Fastfetch (пресеты и случайные логотипы), Matugen и темы SDDM.

Существующие конфиги, сочетания клавиш и обои сохраняются. Установщик меняет их только в рамках точечных миграций, таких как перенос `shellOverrides` в `custom/general.lua`, и сохраняет исходные файлы в `~/.local/state/zzz-end4/backups/`. При обновлении сохраняется выбранный менеджер входа и тема SDDM.

После установки перезагрузите компьютер и выберите **Hyprland**. [Подробности и список пакетов](requires/README.md) · [Скрипт запуска](bootstrap.sh)

## Niri (отдельный минимальный профиль)

Если Niri 26.04, Quickshell и зависимости оболочки уже установлены, можно использовать zzz-end4 без установки профиля Hyprland. После клонирования репозитория в `~/.config/quickshell/zzz-end4` запустите:

```bash
python3 "$HOME/.config/quickshell/zzz-end4/scripts/install-dotfiles.py" --niri-only
python3 "$HOME/.config/quickshell/zzz-end4/scripts/install-dotfiles.py" --niri-only --apply
niri validate --config "${XDG_CONFIG_HOME:-$HOME/.config}/niri/config.kdl"
```

Первая команда показывает, какие файлы будут созданы, вторая устанавливает их, третья проверяет синтаксис без запуска новой сессии. Профиль предназначен для штатного Niri; патч Mission Control не требуется. Запускать обычный `bootstrap.sh` для этого не нужно: он устанавливает Hyprland.

На чистой установке `config.kdl` запускает zzz-end4 и подключает только базовые сочетания клавиш, общие правила окон и пустые локальные файлы. Никаких пользовательских приложений в автозапуске, привязки окон к персональным воркспейсам, устройств, раскладок или абсолютных домашних путей. Добавляйте свои настройки в `~/.config/niri/zzz-end4-local/` (либо соответствующий `$XDG_CONFIG_HOME/niri/`):

- `keybinds.kdl` — собственные сочетания клавиш;
- `window-rules.kdl` — правила окон, размеры колонок и воркспейсы;
- `autostart.kdl` — свои команды автозапуска.

Options может создавать дополнительные файлы `qssettings/*.kdl`, которые также подключены в конце базового конфига. Изменять любой из файлов вручную можно; повторный запуск установщика **не перезаписывает существующие конфиги**, включая файлы базовых и локальных правил. Если `config.kdl` уже существует, установщик не меняет его и не подключает фрагменты автоматически: проверьте содержимое шаблона `dotfiles/.config/niri/config.kdl` и добавьте нужные include в свой файл вручную. Не запускайте второй экземпляр оболочки, если он уже настроен.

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

### Lock Screen clock panel

In **Options → Login and lock → Lock Screen**, Week, Stickers and Time of day
are shared with the existing Hyprlock provider when **Use Hyprlock** is enabled.
The built-in QML lock uses the original artwork. Stock Hyprlock uses a
compatible layout of its own labels and shapes (including the current week
day or sun/moon), not a copy of the full QML lock screen. Date labels update
once a minute and use the selected installed locale, with system fallback.
The existing 12/24-hour Hyprlock setting, authentication, keyboard layout
behavior and all non-clock widgets remain unchanged.

On the next lock request, only the recognizable shipped Clock/Date labels
are replaced in a private temporary config. A manually edited/custom clock
is left alone; `~/.config/hypr/hyprlock.conf` is never rewritten by this
helper. If a derived config cannot be prepared or the provider fails, the
existing ordinary Hyprlock command is retained as a fallback.

## Using an existing end4 profile

Run the [install and update command](#установка-и-обновление-на-arch-linux) at the top of this README. It preserves your current Hyprland configuration. If it already starts a different Quickshell profile, update the startup setting below.

### Configure startup

In `~/.config/hypr/hyprland/variables.lua`, set the shell name used by end4’s startup command.

```lua
hl.env("qsConfig", "zzz-end4")
```

### Check the key bindings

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

### Launch and verify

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

## Restarting the shell after an update

Quickshell watches its configuration. To restart just this shell after an update, run the following while unlocked.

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

Apply changes the theme for SDDM and leaves the active display manager and session running. The install and update command at the top also installs the required packages.

### Fingerprint prompts

The lock screen uses its existing fprintd PAM service. Polkit displays the authentication service's instructions. For terminal sudo the centered notice is informational and appears when fprintd emits a sensor request. The shell never reads the terminal password. Check which application requested authentication before touching the reader. Register a finger with fprintd and configure sudo and Polkit through your distribution's PAM setup if needed. Installing or updating the shell does not change PAM.

### Optional surface materials

In Options → Quick → Wallpaper & Colors, select **Frosted**, **ZZZ Native** or
**Liquid** to preview and apply the shell-wide surface material. Existing
installations keep their exact previous appearance until a style is selected;
the restore button returns to that look. The persisted
`appearance.surfaceStyle` is separate from `appearance.palette`, wallpaper,
fonts and transparency. When wallpaper theming is disabled, explicit styles
also support a built-in light/dark choice (`appearance.surfaceMode`, inherited
until changed); with Matugen enabled its original colors/mode remain the
source of truth.

Liquid reveals actual live pixels beneath the Options and Launchpad/Storage
layers. This is transparency, not a wallpaper copy or simulated blur. If your
compositor has live layer blur enabled, you may opt those existing namespaces
into blur. For Niri builds that support background effects, the optional rule is:

```kdl
layer-rule {
    match namespace="^quickshell:(settings|launchpad)$"
    background-effect {
        blur true
        xray false
    }
}
```

For current Hyprland Lua configurations, with global blur enabled:

```lua
hl.layer_rule({match={namespace="^quickshell:(settings|launchpad)$"},
               blur=true, ignore_alpha=0.02, xray=false})
```

These rules are optional examples, not applied by the style picker. Without
compositor support or the layer rule, Liquid still renders translucent surfaces
and does not claim that they are blurred. Attached bar/frame/sidebar geometry
and their user transparency settings are unchanged.

### Native-inspired overview and search (optional)

- Options → Interface → Overview → Style → **Mission Control** adds the left, scrollable four-slot filmstrip, a full-size `+` at its end, live wallpaper, local workspace preview, Enter to confirm and Escape to cancel; existing `Default` and `Niri Like` styles are unchanged. Hyprland cannot persist a truly empty numeric workspace without a workspace rule: the new pending slot materializes on explicit Enter or window drop. On Niri the actual trailing empty workspace is promoted without activating it. Real compositor thumbnail availability follows the existing backend protocols; there is no screen-scraping workaround.
- Click the magnifying-glass badge in the ordinary search, or invoke `qs -c zzz-end4 ipc call search spotlightToggle`, to show the movable **Spotlight** view. Drag its magnifier; the text input and existing calculation, app, help/prefix actions remain unchanged. The trailing overview button returns to the previous style. The position is transient, not written to the personal config.
- The new appearance material selector is opt-in. The existing config values, keyboard bindings, autostart, compositor and lock settings are not migrated or replaced by this source update.
