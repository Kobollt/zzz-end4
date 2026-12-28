#!/usr/bin/env bash
set -euo pipefail
if (( EUID == 0 )); then
    echo "Run without sudo." >&2
    exit 1
fi
cd "$(dirname "$(realpath "$0")")"
venv="$HOME/.local/state/quickshell/.venv"
if [[ ! -x "$venv/bin/python" ]]; then
    mkdir -p "$(dirname "$venv")"
    uv venv --python 3.12 "$venv"
fi
check_colors() {
    "$venv/bin/python" -c 'import cv2, numpy, PIL; from materialyoucolor.quantize import QuantizeCelebi; from materialyoucolor.dynamiccolor.material_dynamic_colors import MaterialDynamicColors'
}
if ! check_colors 2>/dev/null; then
    uv pip install --python "$venv/bin/python" -r colors.txt
    check_colors
fi
echo "Color tools ready in $venv"
