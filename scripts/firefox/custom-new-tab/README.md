# Custom New Tab 1.1.0 · local update overlay

The signed original extension is Custom New Tab `custom_new_tab@example.com`, v1.0. This source overlay retains its original Classic layout and five links, clock, date, quotes, weather implementation and default wallpaper. A small gear opens the customization panel; Classic stays the default. Zenless is an opt-in angular editorial layout, with an editable mint accent (not a live Matugen sync).

- Add, edit, remove and reorder up to 24 shortcuts by drag or arrows. HTTP(S) only; credentials in URLs are rejected.
- Card blur (0–40 px), background dimming (0–80%) and card transparency (0–100%), with exact original appearance defaults.
- Six existing built-in wallpapers, solid color and up to 16 imported local images. Images are validated, decoded and resized to at most 2560px on the longest side; per-file input <=20MB, optimized image <=2.5MB, gallery <=32MB. Files remain local in IndexedDB; metadata and preferences use `browser.storage.local`. No new remote endpoint or host permission. Delete the selected imported image to fall back to the last built-in wallpaper.
- Preferences initialize to the original defaults because 1.0's shortcut and backdrop selection were hard-coded and ephemeral; there was no stored settings schema. Future 1.1.x updates with the same extension identity retain the `customNewTab.settings.v1` key and gallery.

## Build locally (no signing or install)

```sh
python3 scripts/firefox/custom-new-tab/build.py /path/to/original-signed-v1.0.xpi /path/to/CustomNewTab-1.1.0-unsigned-test.xpi
```

The recipe verifies the exact original signed XPI hash, extracts only six known built-in resources plus the original weather/time code, then overlays versioned UI code. It intentionally excludes the original XPI, imagery, service configuration, any imported files or user data from Git. The resulting development XPI is **unsigned**. Do not copy it over your installed signed extension: standard Firefox requires a valid Mozilla-signed update. Obtain ordinary signing for this same extension ID through its authorized owner account before installing on a real profile. No AMO submission or signing is performed by the builder.

## Native regression

```sh
bash scripts/firefox/custom-new-tab/qa/run-native.sh /path/to/original-signed-v1.0.xpi /path/to/CustomNewTab-1.1.0-unsigned-test.xpi /tmp/newtab-screenshots
```

Requires Linux Firefox, Weston, bubblewrap and Python. Creates a fresh, isolated Firefox profile and network namespace; installs the original signed v1.0 and temporarily installs the development update in the fixture only. Tests the Classic baseline, shortcut validation/add/edit/reorder/remove, both layouts, three controls, imported synthetic image decode, persistence and active-wallpaper deletion fallback; copies optional screenshots into the supplied output directory. No real profile or external network access.

Repeat with a fourth argument `compact` for a 700×800 responsive-window check.
