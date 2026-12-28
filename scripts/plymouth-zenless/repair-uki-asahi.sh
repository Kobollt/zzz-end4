#!/usr/bin/env bash
# Repair only the runtime-confirmed Limine UKI. Run explicitly with sudo.
# No entry-tool, bootloader install, LUKS/EFI-variable/PAM changes, or reboot.
set -euo pipefail
export PATH=/usr/bin:/bin
umask 077
[[ $# == 0 && $EUID == 0 ]] || { echo 'Run explicitly with sudo bash repair-uki-asahi.sh' >&2; exit 2; }
here=$(realpath "$(dirname "$0")")
uki=/boot/efi/EFI/Linux/omarchy_linux-aurora.efi
fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $(uname -m) == aarch64 ]] || fail 'Only inspected Asahi aarch64 layout is supported.'
for cmd in mkinitcpio lsinitcpio python3 zstd bsdtar findmnt stat df cmp sync flock; do command -v "$cmd" >/dev/null || fail "Missing tool: $cmd"; done
[[ $(findmnt -nr -o TARGET -T /boot/efi) == /boot/efi && $(findmnt -nr -o FSTYPE -T /boot/efi) == vfat ]] || fail 'Expected mounted vfat ESP at /boot/efi.'
for dir in /boot /boot/efi /boot/efi/EFI /boot/efi/EFI/Linux /var/lib; do [[ -d "$dir" && ! -L "$dir" ]] || fail "Unsafe path: $dir"; done
[[ -f "$uki" && ! -L "$uki" ]] || fail 'Missing/unsafe selected UKI.'
# Verify the runtime firmware variables read-only. Never update EFI NVRAM.
python3 - <<'PY'
from pathlib import Path
p=Path('/sys/firmware/efi/efivars')
def value(name):
    matches=list(p.glob(name+'-*'))
    if len(matches)!=1: raise SystemExit('Missing/ambiguous EFI variable: '+name)
    return matches[0].read_bytes()[4:]
def text(name): return value(name).decode('utf-16le').rstrip('\0').replace('\\','/').lstrip('/')
if text('LoaderImageIdentifier')!='EFI/Linux/omarchy_linux-aurora.efi' or text('StubImageIdentifier')!='EFI/Linux/omarchy_linux-aurora.efi':
    raise SystemExit('Current boot uses a different image; refusing replacement.')
if not text('LoaderInfo').startswith('Limine '): raise SystemExit('Bootloader is not Limine.')
if value('SecureBoot')!=b'\0': raise SystemExit('Secure Boot is enabled: do not replace UKI.')
PY
[[ -e /var/lib/omarchy/limine.enabled ]] || fail 'Limine activation flag absent.'
[[ $(plymouth-set-default-theme) == zenless-unlock ]] || fail 'Stage/activate Zenless on the root filesystem first.'
for f in zenless-unlock.plymouth zenless-unlock.script setup.png brand.png caption.png panel.png bullet.png; do
  [[ -f "/usr/share/plymouth/themes/zenless-unlock/$f" && ! -L "/usr/share/plymouth/themes/zenless-unlock/$f" ]] || fail "Missing/unsafe theme asset: $f"
  cmp -s -- "$here/theme/$f" "/usr/share/plymouth/themes/zenless-unlock/$f" || fail "Theme asset differs from repository: $f"
done
version=$(uname -r)
[[ $(cat "/usr/lib/modules/$version/pkgbase") == linux-aurora ]] || fail 'Unexpected running kernel package.'
[[ -f "/usr/lib/modules/$version/vmlinuz" && -f /boot/vmlinuz-linux-aurora ]] && cmp -s "/usr/lib/modules/$version/vmlinuz" /boot/vmlinuz-linux-aurora || fail 'Boot kernel and running-version package differ.'
# Coordinate with the vendor Limine updater and its snapshot hooks.
mkdir -p /run/lock
[[ ! -L /run/lock/boot-partition.lock ]] || fail 'Unsafe vendor boot lock symlink.'
exec 200>/run/lock/boot-partition.lock
flock -w 15 200 || fail 'Another boot updater is running. Nothing changed.'
bytes=$(stat -c %s "$uki"); (( bytes > 0 )) || fail 'Original UKI empty.'
for mount in /boot/efi /var/lib; do
  avail=$(df -B1 --output=avail "$mount" | tail -1 | tr -d '[:space:]')
  [[ "$avail" =~ ^[0-9]+$ ]] && (( avail > bytes * 2 + 32*1024*1024 )) || fail "Insufficient space on $mount. Nothing changed."
done
backup=$(mktemp -d /var/lib/zenless-uki-backup.XXXXXXXX)
chmod 0700 "$backup"
cp -- "$uki" "$backup/original.efi"
cmp -s -- "$uki" "$backup/original.efi" || fail 'Original UKI backup verification failed.'
printf 'Verified private backup: %s/original.efi\n' "$backup"
# Compare embedded settings exactly; this first check proves old selector is Omarchy.
python3 "$here/uki-inspect.py" "$backup/original.efi" "$backup"
args=(--kernel "$version" --uki "$backup/new.efi" --nopost)
if [[ -f "$backup/cmdline" ]]; then args+=(--cmdline "$backup/cmdline"); else args+=(--no-cmdline); fi
[[ ! -f "$backup/splash.bmp" ]] || args+=(--splash "$backup/splash.bmp")
[[ ! -f "$backup/os-release" ]] || args+=(--osrelease "$backup/os-release")
# Same official builder as limine-mkinitcpio, but never call limine-entry-tool.
/usr/bin/mkinitcpio "${args[@]}"
python3 "$here/uki-inspect.py" "$backup/original.efi" "$backup" --new "$backup/new.efi"
old_listing=$(lsinitcpio -l "$backup/original.efi")
new_listing=$(lsinitcpio -l "$backup/new.efi")
for f in zenless-unlock.plymouth zenless-unlock.script setup.png brand.png caption.png panel.png bullet.png; do
  grep -Eq "^/?usr/share/plymouth/themes/zenless-unlock/${f//./\\.}$" <<< "$new_listing" || fail "Missing embedded asset: $f"
done
for f in script.so label-freetype.so text.so details.so; do
  grep -Eq "^/?usr/lib/plymouth/${f//./\\.}$" <<< "$new_listing" || fail "Missing embedded plugin: $f"
done
for f in usr/lib/systemd/system-generators/systemd-cryptsetup-generator usr/lib/systemd/systemd-cryptsetup; do
  grep -Eq "^/?${f}$" <<< "$old_listing" && grep -Eq "^/?${f}$" <<< "$new_listing" || fail "Cannot verify preserved encryption component: $f"
done
# All checks precede any ESP writes. Preserve the old image on root filesystem.
# The only on-ESP write is a staged sibling then rename over the same file.
temp= installed=0
rollback() {
  rc=$?; trap - EXIT INT TERM
  [[ -z "$temp" ]] || rm -f -- "$temp"
  if (( rc != 0 && installed )); then
    echo 'Verification failed after replacement. Restoring original UKI; do not reboot yet.' >&2
    rescue=$(mktemp --tmpdir="$(dirname "$uki")" .zenless-rescue.XXXXXXXX.efi)
    if cp -- "$backup/original.efi" "$rescue" && cmp -s "$backup/original.efi" "$rescue" && sync -f "$rescue" && mv -fT -- "$rescue" "$uki" && sync -f "$uki" && cmp -s "$backup/original.efi" "$uki"; then
      echo 'Original EFI image restored.' >&2
    else
      echo "RESTORE FAILED. DO NOT REBOOT. Original secured at $backup/original.efi" >&2
    fi
  fi
  exit "$rc"
}
trap rollback EXIT; trap 'exit 130' INT; trap 'exit 143' TERM
# Refuse if another updater changed original since our backup.
cmp -s "$backup/original.efi" "$uki" || fail 'UKI changed concurrently; aborting.'
temp=$(mktemp --tmpdir="$(dirname "$uki")" .zenless-staged.XXXXXXXX.efi)
cp -- "$backup/new.efi" "$temp"
cmp -s "$backup/new.efi" "$temp" || fail 'Staged UKI copy mismatch.'
sync -f "$temp"
installed=1
mv -fT -- "$temp" "$uki"; temp=
sync -f "$uki"
cmp -s "$backup/new.efi" "$uki" || fail 'Installed UKI copy mismatch.'
trap - EXIT INT TERM
printf 'UKI VERIFIED AND INSTALLED: %s\nBackup: %s/original.efi\nReboot only when ready. Boot entries, kernel and encryption parameters unchanged.\n' "$uki" "$backup"
