#!/usr/bin/env bash
# Repair the runtime-confirmed Limine UKI and its single config hash pin.
# No entry-tool, bootloader install, LUKS/EFI-variable/PAM changes, or reboot.
set -euo pipefail
export PATH=/usr/bin:/bin
umask 077
[[ $# == 0 && $EUID == 0 ]] || { echo 'Run explicitly with sudo bash repair-uki-asahi.sh' >&2; exit 2; }
here=$(realpath "$(dirname "$0")")
esp=/boot/efi
uki=$esp/EFI/Linux/omarchy_linux-aurora.efi
config=$esp/limine.conf
fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $(uname -m) == aarch64 ]] || fail 'Only inspected Asahi aarch64 layout is supported.'
for cmd in mkinitcpio lsinitcpio python3 zstd bsdtar findmnt stat df cmp sync flock; do command -v "$cmd" >/dev/null || fail "Missing tool: $cmd"; done
[[ $(findmnt -nr -o TARGET -T /boot/efi) == /boot/efi && $(findmnt -nr -o FSTYPE -T /boot/efi) == vfat ]] || fail 'Expected mounted vfat ESP at /boot/efi.'
for dir in /boot /boot/efi /boot/efi/EFI /boot/efi/EFI/Linux /var/lib; do [[ -d "$dir" && ! -L "$dir" ]] || fail "Unsafe path: $dir"; done
[[ -f "$uki" && ! -L "$uki" && -f "$config" && ! -L "$config" ]] || fail 'Missing/unsafe selected UKI or config.'
mapfile -d '' -t configs < <(find "$esp" -xdev -iname limine.conf -type f -print0)
[[ ${#configs[@]} == 1 && ${configs[0]} == "$config" ]] || fail 'Multiple/alternate Limine configurations; inspect before modifying.'
if grep -Eiq "^[[:space:]]*ENABLE_ENROLL_LIMINE_CONFIG[[:space:]]*=[[:space:]]*['\"]?yes([[:space:]'\"]|$)" /etc/default/limine; then fail 'Config hash enrollment enabled; do not edit without vendor enrollment plan.'; fi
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
cp -- "$config" "$backup/limine.conf.original"
cmp -s -- "$uki" "$backup/original.efi" && cmp -s -- "$config" "$backup/limine.conf.original" || fail 'Original UKI/config backup verification failed.'
printf 'Verified private backup: %s/{original.efi,limine.conf.original}\n' "$backup"
# Compare embedded settings exactly; old selector must be a known theme.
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
# Validate that the original pin matches the verified original image and
# prepare an exact byte-for-byte config diff containing only the new digest.
python3 "$here/limine-uki-hash.py" "$backup/limine.conf.original" "$backup/original.efi" "$backup/new.efi" "$backup/limine.conf.new" --require-old
if cmp -s "$backup/original.efi" "$backup/new.efi" && cmp -s "$backup/limine.conf.original" "$backup/limine.conf.new"; then
  echo 'UKI AND LIMINE HASH ALREADY VERIFIED. No changes.'; exit 0
fi
# Stage BOTH validated files on the same ESP and restore BOTH original files
# on any normal failure/interruption. No entry-tool or bootloader replacement.
# Pair renames cannot be atomic as a unit across a hard power loss; keep the
# original root-only backup, and never deliberately power off mid-transaction.
uki_temp= config_temp= installed=0
restore_one() {
  local original=$1 destination=$2 rescue
  rescue=$(mktemp --tmpdir="$(dirname "$destination")" .zenless-rescue.XXXXXXXX)
  if cp -- "$original" "$rescue" && cmp -s "$original" "$rescue" && sync -f "$rescue" && mv -fT -- "$rescue" "$destination" && sync -f "$destination" && cmp -s "$original" "$destination"; then
    return 0
  fi
  rm -f -- "$rescue" || true
  return 1
}
rollback() {
  local rc=$? uki_restored=0 config_restored=0
  trap - EXIT INT TERM
  [[ -z "$uki_temp" ]] || rm -f -- "$uki_temp"
  [[ -z "$config_temp" ]] || rm -f -- "$config_temp"
  if (( rc != 0 && installed )); then
    echo 'Verification failed during pair replacement. Restoring original UKI and config; do not reboot yet.' >&2
    restore_one "$backup/original.efi" "$uki" && uki_restored=1
    restore_one "$backup/limine.conf.original" "$config" && config_restored=1
    if (( uki_restored && config_restored )); then
      echo 'Original EFI image and Limine config restored.' >&2
    else
      echo "RESTORE FAILED. DO NOT REBOOT. Both originals secured at $backup" >&2
    fi
  fi
  exit "$rc"
}
trap rollback EXIT; trap 'exit 130' INT; trap 'exit 143' TERM
# Refuse if another updater changed either input since our backup.
cmp -s "$backup/original.efi" "$uki" && cmp -s "$backup/limine.conf.original" "$config" || fail 'Boot files changed concurrently; aborting.'
uki_temp=$(mktemp --tmpdir="$(dirname "$uki")" .zenless-staged.XXXXXXXX.efi)
config_temp=$(mktemp --tmpdir="$esp" .zenless-limine-staged.XXXXXXXX)
cp -- "$backup/new.efi" "$uki_temp"
cp -- "$backup/limine.conf.new" "$config_temp"
cmp -s "$backup/new.efi" "$uki_temp" && cmp -s "$backup/limine.conf.new" "$config_temp" || fail 'Staged UKI/config copy mismatch.'
sync -f "$uki_temp"; sync -f "$config_temp"
cmp -s "$backup/original.efi" "$uki" && cmp -s "$backup/limine.conf.original" "$config" || fail 'Boot files changed concurrently; aborting.'
installed=1
mv -fT -- "$uki_temp" "$uki"; uki_temp=
mv -fT -- "$config_temp" "$config"; config_temp=
sync -f "$uki"; sync -f "$config"
cmp -s "$backup/new.efi" "$uki" && cmp -s "$backup/limine.conf.new" "$config" || fail 'Installed UKI/config copy mismatch.'
# Recheck the live pin against live bytes after both replacements.
python3 "$here/limine-uki-hash.py" "$config" "$backup/original.efi" "$uki" "$backup/limine.conf.final"
cmp -s "$config" "$backup/limine.conf.final" || fail 'Live UKI digest does not match installed Limine pin.'
trap - EXIT INT TERM
printf 'UKI AND LIMINE HASH VERIFIED AND INSTALLED: %s\nBackup: %s/{original.efi,limine.conf.original}\nReboot only when ready. Boot entries, kernel and encryption parameters unchanged.\n' "$uki" "$backup"
