#!/usr/bin/env bash
# Owner-only explicit activation on the inspected Omarchy Asahi linux-aurora layout.
# No reboot, session restart, encryption/key/PAM/bootloader changes.
set -euo pipefail
[[ $# == 0 && $EUID != 0 ]] || { echo 'Run as your desktop user: bash activate-asahi.sh' >&2; exit 2; }
here=$(realpath "$(dirname "$0")")
preset=/etc/mkinitcpio.d/linux-aurora.preset
config=/etc/plymouth/plymouthd.conf
image=/boot/initramfs-linux-aurora.img
kernel=/boot/vmlinuz-linux-aurora
fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $(uname -m) == aarch64 ]] || fail 'This activation is only for the inspected aarch64 Asahi layout.'
for cmd in sudo mkinitcpio lsinitcpio plymouth-set-default-theme findmnt df stat cmp; do command -v "$cmd" >/dev/null || fail "Missing command: $cmd"; done
[[ $(findmnt -nr -o TARGET -T /boot) == /boot ]] || fail '/boot is not separately mounted.'
[[ ! -L /boot && ! -L /etc/plymouth && ! -L /var/lib ]] || fail 'Unsafe system directory symlink.'
for file in "$preset" "$config" "$image" "$kernel"; do [[ -f "$file" && ! -L "$file" ]] || fail "Unsafe or missing: $file"; done
# Whitelist the observed single default preset, no UKI or alternate output.
grep -Fxq "PRESETS=('default')" "$preset" || fail 'Unexpected preset list. Use manual instructions.'
grep -Fxq 'ALL_kver="/boot/vmlinuz-linux-aurora"' "$preset" || fail 'Unexpected kernel path.'
grep -Fxq 'default_image="/boot/initramfs-linux-aurora.img"' "$preset" || fail 'Unexpected initramfs path.'
[[ $(grep -cE '^[[:space:]]*[[:alnum:]_]+_(image|uki|kver)[[:space:]]*=' "$preset") == 2 ]] || fail 'Additional preset outputs/overrides present. Use manual instructions.'
[[ $(grep -cE '^Theme[[:blank:]]*=' "$config") == 1 ]] || fail 'Expected one active Theme entry in Plymouth configuration.'
[[ -f /usr/lib/plymouth/script.so && -f /usr/lib/plymouth/label-freetype.so ]] || fail 'Required Plymouth plugins missing.'
bytes=$(stat -c %s "$image"); (( bytes > 0 )) || fail 'Existing initramfs is empty.'
for mount in /boot /var/lib; do
  avail=$(df -B1 --output=avail "$mount" | tail -1 | tr -d '[:space:]')
  [[ "$avail" =~ ^[0-9]+$ ]] && (( avail > bytes * 3 + 32*1024*1024 )) || fail "Not enough free space for backup and rebuild: $mount"
done
# Some PAM fingerprint modules on Asahi write authentication notices to
# stdout, even after mktemp has printed its path. Accept exactly one expected
# filename, not the entire mixed output; never use a prompt as part of a path.
privileged_temp() {
  local prefix=$1 output line suffix path= count=0
  shift
  output=$(sudo mktemp "$@" "${prefix}XXXXXXXX") || return 1
  while IFS= read -r line; do
    suffix=${line#"$prefix"}
    if [[ "$line" == "$prefix"* && "$suffix" =~ ^[[:alnum:]]{8}$ ]]; then
      path=$line
      count=$((count + 1))
    elif [[ -n "$line" ]]; then
      printf '%s\n' "$line" >&2
    fi
  done <<< "$output"
  [[ $count == 1 ]] || { echo 'Unable to identify unique temporary path.' >&2; return 1; }
  printf '%s\n' "$path"
}
sudo -v
# Stage known theme files only; this does not set the active theme.
bash "$here/install.sh"
backup=$(privileged_temp /var/lib/zenless-unlock-backup. -d)
sudo chmod 0700 "$backup"
sudo cp -a -- "$config" "$image" "$backup/"
sudo cmp -s -- "$config" "$backup/plymouthd.conf" || fail 'Configuration backup verification failed.'
sudo cmp -s -- "$image" "$backup/initramfs-linux-aurora.img" || fail 'Initramfs backup verification failed.'
printf 'Verified private backup: %s\n' "$backup"

restore_one() {
  local original=$1 destination=$2 temp
  [[ ! -L "$destination" ]] || return 1
  temp=$(privileged_temp "$(dirname "$destination")/.zenless-rollback.") || return 1
  # Copy into a temporary sibling first, verify, then atomically replace.
  if sudo cp --preserve=all -- "$original" "$temp" && sudo cmp -s -- "$original" "$temp" && sudo mv -T -- "$temp" "$destination"; then
    return 0
  fi
  sudo rm -f -- "$temp" || true
  return 1
}
restore_on_exit() {
  local rc=$?
  trap - EXIT INT TERM
  (( rc == 0 )) && return 0
  echo 'Activation failed/interrupted. Restoring verified old configuration and initramfs. Do NOT reboot yet.' >&2
  if restore_one "$backup/plymouthd.conf" "$config" && restore_one "$backup/initramfs-linux-aurora.img" "$image"; then
    echo "Original files restored. Backup retained at $backup" >&2
  else
    echo "RESTORE FAILED. DO NOT REBOOT. Restore files manually from $backup" >&2
  fi
  exit "$rc"
}
trap restore_on_exit EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
# Upstream plymouth-set-default-theme removes an existing default.plymouth
# symlink during writes. Preserve it: update only the verified Theme entry.
sudo sed -i -E 's/^Theme[[:blank:]]*=.*/Theme=zenless-unlock/' "$config"
[[ $(plymouth-set-default-theme) == zenless-unlock ]] || fail 'Theme selection did not take effect.'
sudo mkinitcpio -p linux-aurora
# Listing filenames only, never extract or read initramfs contents.
listing=$(sudo lsinitcpio "$image")
for f in zenless-unlock.plymouth zenless-unlock.script setup.png brand.png caption.png panel.png bullet.png; do
  grep -Eq "^/?usr/share/plymouth/themes/zenless-unlock/${f//./\\.}$" <<< "$listing" || fail "Missing theme asset in initramfs: $f"
done
for f in script.so label-freetype.so text.so details.so; do
  grep -Eq "^/?usr/lib/plymouth/${f//./\\.}$" <<< "$listing" || fail "Missing Plymouth plugin in initramfs: $f"
done
trap - EXIT INT TERM
# On this Mac Limine's active UKI contains another initrd. Never claim the
# loose /boot image controls the disk-unlock screen if a UKI is selected.
if [[ -e /var/lib/omarchy/limine.enabled ]] && grep -Fxq 'ENABLE_UKI=yes' /etc/default/limine 2>/dev/null; then
  printf 'Root theme and loose initramfs verified. Backup: %s\n' "$backup"
  printf 'Active Limine UKI is not updated by this command. Before reboot, run:\n  sudo bash %q\n' "$here/repair-uki-asahi.sh"
else
  printf 'Activated and verified. Backup: %s\nNo reboot performed. Reboot when ready; ordinary LUKS and SDDM passwords are unchanged.\n' "$backup"
fi
