#!/usr/bin/env bash
# Complete a previously verified UKI replacement by refreshing only its pin.
# User must boot the known changed entry once, then run explicitly with sudo.
set -euo pipefail
export PATH=/usr/bin:/bin
umask 077
[[ $# == 0 && $EUID == 0 ]] || { echo 'Run explicitly with sudo bash repair-uki-hash-asahi.sh' >&2; exit 2; }
here=$(realpath "$(dirname "$0")")
esp=/boot/efi
uki=$esp/EFI/Linux/omarchy_linux-aurora.efi
config=$esp/limine.conf
fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $(uname -m) == aarch64 ]] || fail 'Only inspected Asahi aarch64 installation supported.'
[[ $(findmnt -nr -o TARGET -T "$esp") == "$esp" && $(findmnt -nr -o FSTYPE -T "$esp") == vfat ]] || fail 'Expected mounted vfat ESP at /boot/efi.'
for p in "$esp" "$esp/EFI" "$esp/EFI/Linux" /var/lib; do [[ -d "$p" && ! -L "$p" ]] || fail "Unsafe path: $p"; done
for p in "$uki" "$config"; do [[ -f "$p" && ! -L "$p" ]] || fail "Missing/unsafe path: $p"; done
# Refuse ambiguous alternate configs; vendor installs the root ESP limine.conf.
mapfile -d '' -t configs < <(find "$esp" -xdev -iname limine.conf -type f -print0)
[[ ${#configs[@]} == 1 && ${configs[0]} == "$config" ]] || fail 'Multiple/alternate Limine configurations; inspect before modifying.'
python3 - <<'PY'
from pathlib import Path
p=Path('/sys/firmware/efi/efivars')
def value(name):
    files=list(p.glob(name+'-*'))
    if len(files)!=1: raise SystemExit('Missing/ambiguous EFI variable: '+name)
    return files[0].read_bytes()[4:]
def text(name): return value(name).decode('utf-16le').rstrip('\0').replace('\\','/').lstrip('/')
if text('LoaderImageIdentifier')!='EFI/Linux/omarchy_linux-aurora.efi' or text('StubImageIdentifier')!='EFI/Linux/omarchy_linux-aurora.efi':
    raise SystemExit('Current boot uses a different image; refusing.')
if not text('LoaderInfo').startswith('Limine '): raise SystemExit('Bootloader is not Limine.')
if value('SecureBoot')!=b'\0': raise SystemExit('Secure Boot is enabled: do not edit config without enrollment plan.')
PY
[[ -e /var/lib/omarchy/limine.enabled ]] || fail 'Limine activation flag absent.'
if grep -Eiq "^[[:space:]]*ENABLE_ENROLL_LIMINE_CONFIG[[:space:]]*=[[:space:]]*['\"]?yes([[:space:]'\"]|$)" /etc/default/limine; then fail 'Config hash enrollment enabled; do not edit without vendor enrollment plan.'; fi
mkdir -p /run/lock
[[ ! -L /run/lock/boot-partition.lock ]] || fail 'Unsafe vendor boot lock symlink.'
exec 200>/run/lock/boot-partition.lock
flock -w 15 200 || fail 'Another boot updater is running. Nothing changed.'
shopt -s nullglob
matching=()
for candidate in /var/lib/zenless-uki-backup.*; do
  [[ -d "$candidate" && ! -L "$candidate" && $(stat -c '%u:%a' "$candidate") == 0:700 ]] || continue
  [[ -f "$candidate/original.efi" && ! -L "$candidate/original.efi" && -f "$candidate/new.efi" && ! -L "$candidate/new.efi" ]] || continue
  [[ $(stat -c %u "$candidate/original.efi") == 0 && $(stat -c %u "$candidate/new.efi") == 0 ]] || continue
  cmp -s -- "$candidate/new.efi" "$uki" || continue
  matching+=("$candidate")
done
[[ ${#matching[@]} == 1 ]] || fail 'No unique verified original/new UKI backup matches the installed image. Nothing changed.'
backup=${matching[0]}
work=$(mktemp -d /var/lib/zenless-limine-hash-backup.XXXXXXXX)
chmod 0700 "$work"
# Revalidate the exact old and live image before changing any checksum.
python3 "$here/uki-inspect.py" "$backup/original.efi" "$work" --new "$uki"
cp -- "$config" "$work/limine.conf.original"
cmp -s -- "$config" "$work/limine.conf.original" || fail 'Config backup verification failed.'
python3 "$here/limine-uki-hash.py" "$work/limine.conf.original" "$backup/original.efi" "$backup/new.efi" "$work/limine.conf.new"
if cmp -s "$work/limine.conf.original" "$work/limine.conf.new"; then
  echo 'LIMINE UKI HASH ALREADY VERIFIED. No config modification.'; exit 0
fi
# Protect against an external updater while preserving every unrelated config byte.
cmp -s -- "$config" "$work/limine.conf.original" && cmp -s -- "$uki" "$backup/new.efi" || fail 'Boot files changed concurrently. Nothing changed.'
temp= installed=0
rollback() {
  rc=$?; trap - EXIT INT TERM
  [[ -z "$temp" ]] || rm -f -- "$temp"
  if (( rc != 0 && installed )); then
    echo 'Hash update failed. Restoring original config; do not reboot yet.' >&2
    rescue=$(mktemp --tmpdir="$esp" .zenless-limine-rescue.XXXXXXXX)
    if cp -- "$work/limine.conf.original" "$rescue" && cmp -s "$work/limine.conf.original" "$rescue" && sync -f "$rescue" && mv -fT -- "$rescue" "$config" && sync -f "$config" && cmp -s "$work/limine.conf.original" "$config"; then
      echo 'Original config restored.' >&2
    else
      echo "RESTORE FAILED. DO NOT REBOOT. Backup: $work/limine.conf.original" >&2
    fi
  fi
  exit "$rc"
}
trap rollback EXIT; trap 'exit 130' INT; trap 'exit 143' TERM
temp=$(mktemp --tmpdir="$esp" .zenless-limine-staged.XXXXXXXX)
cp -- "$work/limine.conf.new" "$temp"
cmp -s "$work/limine.conf.new" "$temp" || fail 'Staged config mismatch.'
sync -f "$temp"
installed=1
mv -fT -- "$temp" "$config"; temp=
sync -f "$config"
cmp -s "$work/limine.conf.new" "$config" && cmp -s "$backup/new.efi" "$uki" || fail 'Post-install verification failed.'
trap - EXIT INT TERM
printf 'LIMINE UKI HASH VERIFIED AND UPDATED.\nBackup: %s/limine.conf.original\nOnly the chosen entry digest changed. Reboot when ready.\n' "$work"
