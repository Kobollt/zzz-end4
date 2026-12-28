#!/usr/bin/env bash
# One data-control watcher per MIME kind and Wayland session. The lock is
# owned by wl-paste itself, so stopping the shell releases it automatically.
set -euo pipefail
kind=${1:?clipboard MIME kind required}
history_binary=${2:-cliphist}
case "$kind" in text|image) ;; *) exit 2 ;; esac
: "${XDG_RUNTIME_DIR:?Wayland runtime directory required}"
: "${WAYLAND_DISPLAY:?Wayland socket required}"
if [[ "$WAYLAND_DISPLAY" = /* ]]; then
    socket=$WAYLAND_DISPLAY
else
    socket="$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY"
fi
socket=$(realpath -m -- "$socket")
key=$(printf '%s' "$socket" | sha256sum)
key=${key%% *}
lock="$XDG_RUNTIME_DIR/zzz-clipboard-$key-$kind.lock"
# On shell reload or another zzz-end4 instance, exit with 75 instead of
# duplicating listeners. Neither the lock nor this script touches other apps.
exec flock --exclusive --nonblock --conflict-exit-code 75 --no-fork "$lock" \
    wl-paste --type "$kind" --watch bash -c '
        case "${CLIPBOARD_STATE:-data}" in
            data) "$1" store && printf "stored\n" ;;
            *) cat > /dev/null ;; # Do not persist cleared/sensitive selections.
        esac
    ' _ "$history_binary"
