#!/usr/bin/env bash
# Stage the new theme only; never modify current theme, initramfs or bootloader.
set -euo pipefail
here=$(realpath "$(dirname "$0")")
[[ $# == 0 ]] || { echo 'Usage: bash install.sh (stage theme only)' >&2; exit 2; }
[[ -f /usr/lib/plymouth/script.so ]] || { echo 'Plymouth script plugin not installed. Aborting.' >&2; exit 1; }
files=(zenless-unlock.plymouth zenless-unlock.script setup.png brand.png caption.png panel.png bullet.png)
for file in "${files[@]}"; do [[ -f "$here/theme/$file" && ! -L "$here/theme/$file" ]] || { echo "Missing/nonregular theme asset: $file" >&2; exit 1; }; done
dest=/usr/share/plymouth/themes/zenless-unlock
# Do not follow a custom symlink or change an existing user-modified install.
if [[ -L "$dest" || ( -e "$dest" && ! -d "$dest" ) ]]; then echo "Unsafe theme destination: $dest" >&2; exit 1; fi
for file in "${files[@]}"; do
  if [[ -L "$dest/$file" || ( -e "$dest/$file" && ! -f "$dest/$file" ) ]]; then echo "Unsafe theme asset: $dest/$file" >&2; exit 1; fi
  if [[ -f "$dest/$file" ]] && ! cmp -s "$here/theme/$file" "$dest/$file"; then echo "Existing different theme asset: $dest/$file (preserve or back up manually)" >&2; exit 1; fi
done
sudo install -d -m 0755 "$dest"
for file in "${files[@]}"; do sudo install -m 0644 "$here/theme/$file" "$dest/$file"; done
printf 'Staged %s only. Current boot theme is unchanged. Read README.md before activation.\n' "$dest"
