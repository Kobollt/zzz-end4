# Panel opening performance regression

Run from the checkout:

```sh
tests/panel-performance/run-fixture.sh /tmp/zzz-panel-captures
tests/panel-performance/run-entrypoint.sh
```

The first fixture mounts actual SidebarRightContent, SettingsContent,
WallpaperSelectorContent and SearchWidget in a 1180×780 Quickshell window,
loads 120 synthetic notifications, 1,200 synthetic history entries, 100 synthetic
favorites and 24 generated wallpaper PNGs, captures each settled panel and logs
GUI frame intervals, synchronous mount time, clipboard result time and peak
process RSS/parallel ImageMagick workers. The second fixture exercises actual
SidebarRight, Settings, WallpaperSelector and Overview entry points, cold open,
reversal, full close and clipboard reopen with the Niri branch selected.

Everything runs under isolated headless Weston and bubblewrap, with separate
HOME, XDG data/config/cache/runtime, no live DBus/Hyprland/Niri or clipboard.
Software rendering is deliberate for reproducibility; it does not benchmark
the physical MacBook GPU/compositor or an actual browser workload.

Example baseline a22c822 vs optimized run on x86_64 (ms unless noted):

| Metric | Baseline | Optimized |
|---|---:|---:|
| Options synchronous mount | 83 | 24 |
| Options longest GUI-frame interval | 147.23 | 85.59 |
| Clipboard 1,200 results | 74 | 6 |
| Clipboard longest GUI-frame interval | 202.28 | 140.68 |
| Wallpapers ImageMagick workers | 21 | 2 |
| Wallpapers longest GUI-frame interval | 135.60 | 122.11 |
| Whole-fixture process peak RSS (KiB) | 428168 | 406352 |

Absolute timings vary with system load; the fixtures are functional
regressions and measurements, not fixed FPS assertions. Pixel captures were
99.972% identical for settled Options and 99.954% for Wallpapers; the software
fallback explicitly restores visible notification and clipboard content
instead of relying on unsupported shader masks. Native GPU masks stay enabled.
