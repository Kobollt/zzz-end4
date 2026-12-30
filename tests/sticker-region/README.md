# Local Sticker screenshot editor QA

LMB screenshot selection creates a document instead of copying immediately.
The original Rect/Circle selector glyphs, snap candidates, close and aim lines
remain native QML. The right-click shortcut still opens the configured external
annotation editor; other screenshot search/OCR/record actions retain their route.
The existing special capture-while-recording fallback remains unchanged.

The immutable grim PNG is used both for frozen preview and cropped document on
Niri and Hyprland. The inline document supports Pen, Arrow, Rectangle, Circle,
Text, Blur, colour palette, Undo/Ctrl+Z and Redo/Ctrl+Shift+Z. Copy/Ctrl+C and
Save/Ctrl+S are explicit. Save uses the configured local path or Pictures/Screenshots.
After selection, drag any corner or edge midpoint to resize, or the remaining
border to move the crop (cursor changes indicate the action). It is bounded to
this output and keeps exact physical pixel dimensions visible during the drag.
Marks stay fixed to the immutable screen; overlapping preview pixels are kept
while moving, clipped marks reappear if the region expands, and Undo/Redo
continues to change annotations without moving the crop. Circle/freehand
selection uses its bounding crop rectangle, as before.
R starts a new selection on the same frozen frame, Esc closes. Only the exact
physical crop and actual marks are exported; controls, Sticker frame, and the
brief outside-only CRT displacement are never included. Temporary previews are
private mode-0700/0600 and cleaned on close; only the chosen local screenshot or
clipboard persists. Python/Pillow and wl-copy are the existing local dependencies.

Run `python3 tests/sticker-region/test_export.py` and
`node tests/sticker-region/geometry.js` for document and geometry tests. The
actual Niri harness requires `NIRI_CROSS_ROOT`, `NIRI_ARM_BIN` and `QA_POINTER`
from a verified private nested-compositor fixture, and `QA_OUTPUT` to retain
synthetic screenshot evidence. All QML tests run with a private HOME, runtime,
/tmp, compositor and clipboard; no personal config, app windows, or clipboard
are used. `run-niri.sh` exercises real pointer/keyboard, full-output selection,
exact crop comparison, Undo/Redo, text, Ctrl+C, Save and close cleanup.

`run-hyprland.sh` uses a private nested KWin/Hyprland at scale 1.25,
with `QA_POINTER` and optional `QA_OUTPUT`. It verifies real stationary and
clicked-window targeting, the exact fractional physical snap crop, no implicit
clipboard copy, explicit Ctrl+C, and close.
