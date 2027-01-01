# Opt-in Mission Control

Settings → Interface → Overview → Style → Mission Control. The existing Default and Niri Like values, shortcut/IPC entry points, and ordinary search remain unchanged. No compositor configuration or autostart is written by this implementation.

The rail scrolls through the existing output's workspace records with four fixed visible slots. A selected workspace is local preview state only. Enter confirms it; Escape closes without changing actual focus (cancels a held drag first). Window cards show only the selected real WM records; Hyprland requests actual screencopy for a matched toplevel, with truthful icon/title metadata fallback where capture is unavailable. Niri uses real IPC window metadata, not fake window content. Configured wallpaper (or video thumbnail) is displayed on empty and occupied previews. Drop to an eligible same-output rail entry after the dwell selects the target, then moves exactly the held window without following it. Invalid releases do nothing.

Niri IPC `set-workspace-name` promotes its existing trailing empty workspace without changing focus; Niri replenishes its dynamic trailing slot. On Hyprland an inactive empty numeric workspace cannot be made persistent without changing compositor workspace rules. The + creates a clearly labelled temporary preview slot, materialized only upon explicit Enter or a window drop. Pending slots are not written to config and disappear if dismissed without use.

Private nested regression:

```
NIRI_TEST_BIN=/absolute/path/to/niri bash tests/mission-control/run.sh niri /tmp/mission-niri
bash tests/mission-control/run.sh hyprland /tmp/mission-hypr
bash tests/niri-overview/run-entrypoint.sh
```

Synthetic foot windows on isolated compositor sockets. Tests verify actual WM snapshots before/after selection, plus, empty wallpaper, rail hit, dwell without premature move, completed non-follow drop and Enter dispatch. Screenshots are taken from the actual QML component. Nested screen capture may be unavailable and uses the metadata fallback; physical touchpad and multi-monitor user session were not touched.
