#!/bin/sh
# Existing Super+W binding. Use configured/local folders and the active shell.
exec python3 "$(dirname -- "$0")/random-wallpaper.py" "$@"
