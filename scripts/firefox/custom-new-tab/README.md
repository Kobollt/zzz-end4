# Custom New Tab 1.2.0 · local update overlay

The signed original extension is Custom New Tab `custom_new_tab@example.com`, v1.0. This source overlay retains the original Classic layout and five links, clock, date, quotes, weather configuration and default wallpaper. A small gear opens the customization sheet. Classic stays the default; Zenless and Editorial are separate opt-in compositions.

## Features and migration

- Existing 1.1 user settings stay on `customNewTab.settings.v1` and the same IndexedDB wallpaper database. Normalization supplies only new fields; it does not reset shortcuts, uploaded images or the chosen wallpaper.
- Add, edit, remove and reorder up to 24 shortcuts by drag or arrows. HTTP(S) only; credentials in URLs are rejected.
- Card blur (0–40 px), wallpaper blur (0–32 px), dimming (0–80%) and card transparency (0–100%). The actual page remains visible beside the customization sheet on wide screens; a miniature uses the same appearance controls at every size. Changes preview on slider input and store on change.
- The first canvas is neutral until the selected bundled or uploaded wallpaper is decoded. It never uses the default image as an intermediate loading placeholder; an unavailable image stays neutral. Explicit deletion of the selected imported image falls back to the last built-in wallpaper.
- Six existing built-in wallpapers, solid color and up to 16 imported images. Images remain local in IndexedDB and are validated, decoded and resized to at most 2560px on the longest side; input <=20MB, optimized image <=2.5MB, gallery <=32MB.
- Optional original clock/date, weather, local month calendar, local notes (up to 2000 characters), and editable lower banner. Notes never leave this browser through the extension. Calendar uses local dates; no calendar service integration. No duplicate page clock is added.
- Weather retains the existing default configuration and endpoint. Manual city sends the chosen city only to the same existing provider; optional Automatic uses its IP-based location. No browser geolocation permission or new host access. Hiding weather skips its request and cancels an in-flight one.
- Zenless no longer has decorative lower-right stripes. Editorial is a split clock/index composition; both optional styles have an editable accent (not live Matugen sync). A new original SVG extension icon is included.

## Build locally (no signing or install)

```sh
python3 scripts/firefox/custom-new-tab/build.py /path/to/original-signed-v1.0.xpi /path/to/CustomNewTab-1.2.0-unsigned-test.xpi
```

The recipe verifies the exact original signed v1.0 XPI hash, extracts only six known built-in resources plus the unchanged original clock/quote code and existing local weather configuration, and overlays versioned UI code. It intentionally excludes the original XPI, imagery, service configuration, any imported files or user data from Git. The resulting development XPI is **unsigned**. Do not copy it over your installed signed extension: standard Firefox requires a valid Mozilla-signed update. Obtain ordinary signing for this same extension ID through its authorized owner account before installing on a real profile. No AMO submission or signing is performed by the builder.

## Native regression

```sh
bash scripts/firefox/custom-new-tab/qa/run-native.sh /path/to/signed-v1.1.0.xpi /path/to/CustomNewTab-1.2.0-unsigned-test.xpi /tmp/newtab-screenshots desktop
```

Requires Linux Firefox, Weston, bubblewrap and Python. Creates a fresh, isolated Firefox profile and network namespace; installs the signed v1.1 release, creates only synthetic settings/gallery data, then temporarily installs the same-ID v1.2 development update. A separate disposable test-only package delays uploaded-image decoding and measures the initial neutral/selected image frames; the weather stub intercepts the provider request and never logs its key/default location. Tests migration, input-before-change live previews, all layouts/widgets, weather options and hidden-weather no-request behavior, shortcuts, decoded gallery and new-tab/reload persistence. The production package contains no stub or test data.

Repeat with a fourth argument `compact` for a 700×800 responsive-window check using the unmodified production development package. Screenshots are written only to the explicit local output path. No real profile or external network access.
