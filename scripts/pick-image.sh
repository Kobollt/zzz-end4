#!/usr/bin/env bash
# Keep the existing shell/QML entry point. The helper chooses the user's
# native file-manager picker and returns exactly one selected local path.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/pick-image.py" "$@"
