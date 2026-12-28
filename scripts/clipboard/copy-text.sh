#!/usr/bin/env bash
# Copy the exact UTF-8 bytes from stdin, then record them in the configured
# history. Quickshell's native clipboard setter needs surface focus on some
# Wayland sessions; wl-copy supports Niri's data-control protocol instead.
set -euo pipefail
history_binary=${1:-cliphist}
work=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/zzz-copy-text.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
cat > "$work/text"
[[ -s "$work/text" ]]

# Keep the owner running after this shell exits (wl-copy's default behavior).
timeout 4 wl-copy --type 'text/plain;charset=utf-8' < "$work/text"

# Don't show a successful copy icon just because the setter was dispatched.
# Give the compositor a short chance to publish the data-control selection.
for attempt in 1 2 3; do
    if timeout 2 wl-paste --type text --no-newline > "$work/readback" 2>/dev/null && cmp -s "$work/text" "$work/readback"; then
        # Watchers normally store the same payload. Cliphist deduplicates it;
        # explicit storage also works when a watcher is delayed or unavailable.
        "$history_binary" store < "$work/text"
        exit 0
    fi
    sleep .05
done
exit 1
