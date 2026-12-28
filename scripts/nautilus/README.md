# ZZZ Nautilus V2

The existing ZZZ Nautilus 51 scoped stylesheet is shipped intact. Every selector
is confined to `window.nautilus-window`. The installer appends or replaces only
its marked block in the native GTK 4 user stylesheet; existing unrelated GTK
rules, settings and applications are preserved. No new packages or sudo.

Run `python3 scripts/nautilus/install.py --apply` to install separately. Without
`--apply` the command only previews. Existing stylesheets are backed up in
`$XDG_STATE_HOME/zzz-end4/backups` (defaults to ~/.local/state). Existing Nautilus
processes are never restarted automatically.
