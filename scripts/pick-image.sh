#!/bin/bash
dir=$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")
if [[ $1 == avatar && -d "$dir/avatars" ]]; then dir="$dir/avatars"; fi
[[ -d "$dir" ]] || dir=$HOME
if [[ $2 == /* && -d $2 ]]; then dir=$2; fi
formats='*.jpg *.jpeg *.png *.webp *.JPG *.JPEG *.PNG *.WEBP'
if command -v kdialog >/dev/null; then
    exec kdialog --getopenfilename "$dir/" "Images ($formats)"
elif command -v zenity >/dev/null; then
    exec zenity --file-selection --filename="$dir/" --file-filter="Images | $formats"
fi
exit 127
