# ZZZ Dolphin (optional)

The native KDE color scheme and per-process stylesheet follow the compact ZZZ
Nautilus V2 palette: graphite surfaces, restrained lime focus/selection and
Inter Display, with native Dolphin controls, icons, menus and file operations.
No global `kdeglobals`, Qt theme, GTK CSS, KDE service or default-file-manager
settings are changed.

The normal ZZZ installer applies this optional style when Dolphin is installed.
You can also preview or apply only the file-manager style without sudo:

```sh
python3 ~/.config/quickshell/zzz-end4/scripts/dolphin/install.py
python3 ~/.config/quickshell/zzz-end4/scripts/dolphin/install.py --apply
```

The application menu keeps the canonical `org.kde.dolphin.desktop` ID and uses
`~/.local/bin/zzz-dolphin`, forwarding all URL/CLI arguments. Use that command
for custom keybindings. Dolphin's native per-app color scheme applies even if
you launch `/usr/bin/dolphin` directly. The stylesheet is loaded only by the
styled launcher; explicit `-stylesheet` arguments take precedence. Existing
running Dolphin windows are not restarted. Open a new process after closing
Dolphin normally to see all changes.

The installer updates only its owned style/launcher, the Dolphin desktop entry
and `[UiSettings] ColorScheme` in `dolphinrc`. Previous versions of files it
replaces are backed up under `${XDG_STATE_HOME:-~/.local/state}/zzz-end4/backups`.
The original system desktop entry stays untouched. To undo, restore any backed
up files and remove the installed user override/launcher/style only if they did
not exist previously. The native color scheme can also be reset in Dolphin's
Window Color Scheme menu.
