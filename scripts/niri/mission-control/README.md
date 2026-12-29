# Mission Control for Niri laptops

This is Niri's **native** animated overview with real compositor-rendered
windows and workspaces, not a second QML thumbnail overlay, screenshot
poller or external gesture daemon. It works independently of the shell's
existing search/workspace picker; the latter remains unchanged.

Stock Niri 26.04 opens its native overview with four fingers. Three fingers
already control the scrollable layout, with vertical swipes switching
workspaces. A second gesture daemon conflicts with those built-in actions,
so this optional feature extends Niri's own gesture router.

On the patched build, add the following to the laptop's active Niri
configuration (inside its existing `gestures` block, if present; alternatively
include `mission-control.kdl` once after the base config). It is **off by default**
and only enabled on the laptops where explicitly selected:

```kdl
gestures {
    three-finger-overview true
}
```

- Swipe three fingers up to enter Mission Control, down to leave it.
  The native animation follows the touchpad; clicking on a visible window
  activates it. Swipes are based on physical direction regardless of the
  natural-scrolling setting.
- Horizontal three-finger gestures still scroll the layout; four-finger
  native overview gestures, normal scroll, and magnifier pinch are unchanged.
- Wrong-direction vertical gestures at the fully open/closed state are
  ignored, and a cancelled overview gesture returns to its prior state.
- With this laptop option enabled, vertical three-finger workspace switching
  is intentionally replaced; switch workspaces from the overview or with the
  existing keyboard shortcuts instead. All real compositor workspaces are shown,
  including an internal scratchpad/minimize workspace if present. To restore stock gestures, set
  `three-finger-overview false`.

## Build and installation

The patches target the exact native magnifier fork snapshot
[`6253a42509bae3f16d86357e7a870fc955f29636`](https://github.com/Atan-D-RP4/niri/tree/6253a42509bae3f16d86357e7a870fc955f29636)
(GPL-3.0-or-later). Apply both in order to retain the previously installed
momentary touchpad magnifier and optional pointer refocus behavior.
The first patch is the previously tested momentary-focus change; the second
adds the opt-in gesture. The upstream source and its license are not copied
into this shell repository.

Build from a local Git checkout which contains that revision, with the
normal Niri development dependencies installed. The helper creates a new
checkout and does not change the supplied source, installed binaries,
configuration, or running compositor:

```sh
bash scripts/niri/mission-control/build.sh /path/to/niri /path/to/new-build --offline
```

For cross-compilation, provide the corresponding ARM64 Rust toolchain,
sysroot, linker and pkg-config settings and pass
`--target aarch64-unknown-linux-gnu`. The output is the Niri executable in
Cargo's release target directory. Do not use the fragment on a stock Niri
build: it does not recognize this option.

Stage the patched executable **side by side** with the existing known-good
session binary. Copy the active configuration to a separate file, preserving
its location-relative includes; add the single opt-in setting to the copy and
validate the **new** binary with
`/path/to/new/niri validate --config /path/to/candidate.kdl`.
Only when both validate should the user choose the corresponding new session
after saving work (or intentionally restart Niri). Keep the previous binary,
unmodified configuration and session available for rollback. Never overwrite
`/usr/bin/niri` or change the running session's active config to a
patched-only option before changing its binary.

## Tests

The build helper runs the production direction/axis state machine tests.
Niri's config tests additionally cover the default, explicit enable and
explicit disable. For native-layout tests see `qa-layout.rs`. Hardware
validation requires a real touchpad: in a separate test session verify
up/down, short cancelled swipes, three-finger horizontal scroll, four-finger
overview, and existing three-finger pinch-to-magnify. No screenshot service
or new background process is required.
