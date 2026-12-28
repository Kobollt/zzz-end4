#!/usr/bin/env bash
# Managed by zzz-end4: only the Dolphin process receives these Qt styles.
set -euo pipefail
style="${XDG_CONFIG_HOME:-$HOME/.config}/zzz-end4/dolphin/dolphin.qss"
# Explicit caller styling wins; an absent style falls back to native Dolphin.
for arg in "$@"; do
    case "$arg" in -stylesheet|--stylesheet|-stylesheet=*|--stylesheet=*) exec /usr/bin/dolphin "$@" ;; esac
done
if [[ -r "$style" ]]; then
    exec /usr/bin/dolphin -stylesheet "$style" "$@"
fi
exec /usr/bin/dolphin "$@"
