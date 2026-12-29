#!/usr/bin/env bash
# Repair the runtime-confirmed Limine UKI and its single config hash pin.
# --upgrade additionally stages an approved replacement theme and loose initrd.
# No entry-tool, bootloader install, LUKS/EFI-variable/PAM changes, or reboot.
set -euo pipefail
export PATH=/usr/bin:/bin
umask 077
[[ $EUID == 0 ]] || { echo 'Run explicitly with sudo.' >&2; exit 2; }
upgrade=0
if [[ $# == 1 && $1 == --upgrade ]]; then upgrade=1; elif [[ $# != 0 ]]; then echo 'Usage: sudo bash repair-uki-asahi.sh [--upgrade]' >&2; exit 2; fi
here=$(realpath "$(dirname "$0")")
esp=/boot/efi
uki=$esp/EFI/Linux/omarchy_linux-aurora.efi
config=$esp/limine.conf
loose=/boot/initramfs-linux-aurora.img
root_config=/etc/plymouth/plymouthd.conf
root_theme=/usr/share/plymouth/themes/zenless-unlock
files=(zenless-unlock.plymouth zenless-unlock.script setup.png brand.png caption.png panel.png bullet.png)
fail() { printf '%s\n' "$*" >&2; exit 1; }
valid_theme_dir() {
  local directory=$1 file
  [[ -d "$directory" && ! -L "$directory" ]] || return 1
  [[ $(find "$directory" -mindepth 1 -maxdepth 1 -printf '.' | wc -c) == ${#files[@]} ]] || return 1
  for file in "${files[@]}"; do [[ -f "$directory/$file" && ! -L "$directory/$file" ]] || return 1; done
}
[[ $(uname -m) == aarch64 ]] || fail 'Only inspected Asahi aarch64 layout is supported.'
for cmd in mkinitcpio lsinitcpio python3 zstd findmnt stat df cmp sync flock diff; do command -v "$cmd" >/dev/null || fail "Missing tool: $cmd"; done
[[ $(findmnt -nr -o TARGET -T "$esp") == "$esp" && $(findmnt -nr -o FSTYPE -T "$esp") == vfat ]] || fail 'Expected mounted vfat ESP at /boot/efi.'
for dir in /boot "$esp" "$esp/EFI" "$esp/EFI/Linux" /var/lib; do [[ -d "$dir" && ! -L "$dir" ]] || fail "Unsafe path: $dir"; done
[[ -f "$uki" && ! -L "$uki" && -f "$config" && ! -L "$config" ]] || fail 'Missing/unsafe selected UKI or config.'
mapfile -d '' -t configs < <(find "$esp" -xdev -iname limine.conf -type f -print0)
[[ ${#configs[@]} == 1 && ${configs[0]} == "$config" ]] || fail 'Multiple/alternate Limine configurations; inspect before modifying.'
if grep -Eiq "^[[:space:]]*ENABLE_ENROLL_LIMINE_CONFIG[[:space:]]*=[[:space:]]*['\"]?yes([[:space:]'\"]|$)" /etc/default/limine; then fail 'Config hash enrollment enabled; do not edit without vendor enrollment plan.'; fi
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
[[ $(plymouth-set-default-theme) == zenless-unlock ]] || fail 'Activate Zenless on the root filesystem first.'
valid_theme_dir "$here/theme" && valid_theme_dir "$root_theme" || fail 'Missing, unexpected or unsafe root/source theme assets.'
if (( ! upgrade )); then diff -qr "$here/theme" "$root_theme" >/dev/null || fail 'Theme differs from repository; use the approved upgrade-asahi.sh transaction.'; fi
version=$(uname -r)
[[ $(cat "/usr/lib/modules/$version/pkgbase") == linux-aurora ]] || fail 'Unexpected running kernel package.'
[[ -f "/usr/lib/modules/$version/vmlinuz" && -f /boot/vmlinuz-linux-aurora ]] && cmp -s "/usr/lib/modules/$version/vmlinuz" /boot/vmlinuz-linux-aurora || fail 'Boot kernel and running-version package differ.'
if (( upgrade )); then
  preset=/etc/mkinitcpio.d/linux-aurora.preset
  [[ $(findmnt -nr -o TARGET -T /boot) == /boot ]] || fail 'Expected mounted /boot.'
  for p in "$loose" "$root_config" "$preset"; do [[ -f "$p" && ! -L "$p" ]] || fail "Missing/unsafe file: $p"; done
  grep -Fxq "PRESETS=('default')" "$preset" && grep -Fxq 'ALL_kver="/boot/vmlinuz-linux-aurora"' "$preset" && grep -Fxq 'default_image="/boot/initramfs-linux-aurora.img"' "$preset" && [[ $(grep -cE '^[[:space:]]*[[:alnum:]_]+_(image|uki|kver)[[:space:]]*=' "$preset") == 2 ]] || fail 'Unexpected loose initramfs preset.'
fi
# Same lock used by vendor Limine and snapshot hooks, held through all writes.
mkdir -p /run/lock
[[ ! -L /run/lock/boot-partition.lock ]] || fail 'Unsafe vendor boot lock symlink.'
exec 200>/run/lock/boot-partition.lock
flock -w 15 200 || fail 'Another boot updater is running. Nothing changed.'
bytes=$(stat -c %s "$uki"); (( bytes > 0 )) || fail 'Original UKI empty.'
for mount in "$esp" /var/lib; do
  avail=$(df -B1 --output=avail "$mount" | tail -1 | tr -d '[:space:]')
  [[ "$avail" =~ ^[0-9]+$ ]] && (( avail > bytes * 2 + 32*1024*1024 )) || fail "Insufficient space on $mount. Nothing changed."
done
if (( upgrade )); then
  loose_bytes=$(stat -c %s "$loose"); (( loose_bytes > 0 )) || fail 'Original loose image is empty.'
  for mount in /boot /var/lib; do
    avail=$(df -B1 --output=avail "$mount" | tail -1 | tr -d '[:space:]')
    [[ "$avail" =~ ^[0-9]+$ ]] && (( avail > loose_bytes * 3 + bytes * 2 + 32*1024*1024 )) || fail "Insufficient upgrade staging/rollback space on $mount. Nothing changed."
  done
fi
backup=$(mktemp -d /var/lib/zenless-uki-backup.XXXXXXXX)
chmod 0700 "$backup"
cp -- "$uki" "$backup/original.efi"
cp -- "$config" "$backup/limine.conf.original"
cmp -s -- "$uki" "$backup/original.efi" && cmp -s -- "$config" "$backup/limine.conf.original" || fail 'Original UKI/config backup verification failed.'
# Match the currently pinned digest against the current image before ANY writes.
python3 "$here/limine-uki-hash.py" "$backup/limine.conf.original" "$backup/original.efi" "$backup/original.efi" "$backup/limine.conf.preflight" --require-old
cmp -s "$backup/limine.conf.original" "$backup/limine.conf.preflight" || fail 'Original Limine pin is not verified.'
printf 'Verified private backup: %s/{original.efi,limine.conf.original}\n' "$backup"
python3 "$here/uki-inspect.py" "$backup/original.efi" "$backup"
if (( upgrade )); then
  cp -a -- "$root_theme" "$backup/theme.original"
  cp -a -- "$root_config" "$backup/plymouthd.conf.original"
  cp -a -- "$loose" "$backup/loose.original.img"
  diff -qr "$root_theme" "$backup/theme.original" >/dev/null && cmp -s "$root_config" "$backup/plymouthd.conf.original" && cmp -s "$loose" "$backup/loose.original.img" || fail 'Theme/loose backup verification failed.'
  python3 "$here/uki-inspect.py" "$backup/original.efi" "$backup" --old-assets-dir "$backup/theme.original" --old-loose "$backup/loose.original.img"
  mkdir -m 0700 "$backup/theme.approved"
  for f in "${files[@]}"; do install -m 0644 "$here/theme/$f" "$backup/theme.approved/$f"; done
  diff -qr "$here/theme" "$backup/theme.approved" >/dev/null || fail 'Approved source changed while taking snapshot.'
  printf 'Verified theme, configuration and loose image backups: %s\n' "$backup"
fi
# All rollback state exists before any installed theme directory is touched.
uki_temp= config_temp= loose_temp= theme_stage= theme_displaced= installed=0 loose_installed=0 theme_changed=0
restore_one() {
  local original=$1 destination=$2 rescue
  rescue=$(mktemp --tmpdir="$(dirname "$destination")" .zenless-rescue.XXXXXXXX) || return 1
  if cp --preserve=mode,timestamps -- "$original" "$rescue" && cmp -s "$original" "$rescue" && sync -f "$rescue" && mv -fT -- "$rescue" "$destination" && sync -f "$destination" && cmp -s "$original" "$destination"; then return 0; fi
  rm -f -- "$rescue" || true
  return 1
}
restore_theme() {
  local discard_dir=
  if [[ -d "$theme_displaced" && ! -L "$theme_displaced" ]]; then
    if [[ -d "$root_theme" && ! -L "$root_theme" ]]; then
      discard_dir=$(mktemp -d --tmpdir="$(dirname "$root_theme")" .zenless-failed.XXXXXXXX) || return 1
      rmdir "$discard_dir" && mv -T -- "$root_theme" "$discard_dir" || return 1
    fi
    if ! mv -T -- "$theme_displaced" "$root_theme"; then return 1; fi
    [[ -z "$discard_dir" ]] || rm -rf -- "$discard_dir"
    theme_displaced=
  fi
  diff -qr "$backup/theme.original" "$root_theme" >/dev/null
}
rollback() {
  local rc=$? restored=1
  trap - EXIT INT TERM
  [[ -z "$uki_temp" ]] || rm -f -- "$uki_temp"
  [[ -z "$config_temp" ]] || rm -f -- "$config_temp"
  [[ -z "$loose_temp" ]] || rm -f -- "$loose_temp"
  [[ -z "$theme_stage" ]] || rm -rf -- "$theme_stage"
  if (( rc != 0 )); then
    if (( installed || loose_installed || theme_changed )); then
      echo 'Upgrade/verification failed. Restoring all changed files; do not reboot yet.' >&2
      if (( installed )); then
        restore_one "$backup/original.efi" "$uki" || restored=0
        restore_one "$backup/limine.conf.original" "$config" || restored=0
      fi
      if (( loose_installed )); then restore_one "$backup/loose.original.img" "$loose" || restored=0; fi
      if (( theme_changed )); then restore_theme || restored=0; fi
      if (( upgrade )); then cmp -s "$root_config" "$backup/plymouthd.conf.original" || restored=0; fi
      if (( restored )); then
        if (( upgrade )); then echo 'Original EFI image, Limine config, loose image and theme restored.' >&2; else echo 'Original EFI image and Limine config restored.' >&2; fi
      else
        echo "RESTORE FAILED. DO NOT REBOOT. Private backup: $backup" >&2
      fi
    fi
  fi
  exit "$rc"
}
trap rollback EXIT; trap 'exit 130' INT; trap 'exit 143' TERM
if (( upgrade )); then
  # Same-filesystem directory swap, preserving old directory until commit.
  theme_stage=$(mktemp -d --tmpdir="$(dirname "$root_theme")" .zenless-theme-stage.XXXXXXXX)
  chmod 0755 "$theme_stage"
  for f in "${files[@]}"; do install -m 0644 "$backup/theme.approved/$f" "$theme_stage/$f"; done
  diff -qr "$theme_stage" "$backup/theme.approved" >/dev/null || fail 'Theme staging mismatch.'
  diff -qr "$root_theme" "$backup/theme.original" >/dev/null || fail 'Installed theme changed concurrently.'
  theme_displaced=$(mktemp -d --tmpdir="$(dirname "$root_theme")" .zenless-theme-old.XXXXXXXX)
  rmdir "$theme_displaced"
  theme_changed=1
  mv -T -- "$root_theme" "$theme_displaced"
  mv -T -- "$theme_stage" "$root_theme"; theme_stage=
  diff -qr "$root_theme" "$backup/theme.approved" >/dev/null || fail 'Installed approved theme mismatch.'
  # Build a loose image privately using the same installed kernel/hooks.
  /usr/bin/mkinitcpio --kernel "$version" --generate "$backup/loose-new.img" --nopost
fi
args=(--kernel "$version" --uki "$backup/new.efi" --nopost)
if [[ -f "$backup/cmdline" ]]; then args+=(--cmdline "$backup/cmdline"); else args+=(--no-cmdline); fi
[[ ! -f "$backup/splash.bmp" ]] || args+=(--splash "$backup/splash.bmp")
[[ ! -f "$backup/os-release" ]] || args+=(--osrelease "$backup/os-release")
# Same official builder as limine-mkinitcpio, but never call limine-entry-tool.
/usr/bin/mkinitcpio "${args[@]}"
verify=(--new "$backup/new.efi" --assets-dir "$root_theme")
if (( upgrade )); then verify+=(--loose "$backup/loose-new.img"); fi
python3 "$here/uki-inspect.py" "$backup/original.efi" "$backup" "${verify[@]}"
old_listing=$(lsinitcpio -l "$backup/original.efi")
new_listing=$(lsinitcpio -l "$backup/new.efi")
if (( upgrade )); then loose_listing=$(lsinitcpio -l "$backup/loose-new.img"); fi
for f in script.so label-freetype.so text.so details.so; do
  grep -Eq "^/?usr/lib/plymouth/${f//./\\.}$" <<< "$new_listing" || fail "Missing embedded plugin: $f"
  if (( upgrade )); then grep -Eq "^/?usr/lib/plymouth/${f//./\\.}$" <<< "$loose_listing" || fail "Missing loose plugin: $f"; fi
done
for f in usr/lib/systemd/system-generators/systemd-cryptsetup-generator usr/lib/systemd/systemd-cryptsetup; do
  grep -Eq "^/?${f}$" <<< "$old_listing" && grep -Eq "^/?${f}$" <<< "$new_listing" || fail "Cannot verify preserved encryption component: $f"
  if (( upgrade )); then grep -Eq "^/?${f}$" <<< "$loose_listing" || fail "Missing loose encryption component: $f"; fi
done
python3 "$here/limine-uki-hash.py" "$backup/limine.conf.original" "$backup/original.efi" "$backup/new.efi" "$backup/limine.conf.new" --require-old
if (( ! upgrade )) && cmp -s "$backup/original.efi" "$backup/new.efi" && cmp -s "$backup/limine.conf.original" "$backup/limine.conf.new"; then
  echo 'UKI AND LIMINE HASH ALREADY VERIFIED. No changes.'; exit 0
fi
# Stage all validated images on their destination filesystems before writes.
cmp -s "$backup/original.efi" "$uki" && cmp -s "$backup/limine.conf.original" "$config" || fail 'Boot files changed concurrently; aborting.'
uki_temp=$(mktemp --tmpdir="$(dirname "$uki")" .zenless-staged.XXXXXXXX.efi)
config_temp=$(mktemp --tmpdir="$esp" .zenless-limine-staged.XXXXXXXX)
cp -- "$backup/new.efi" "$uki_temp"
cp -- "$backup/limine.conf.new" "$config_temp"
cmp -s "$backup/new.efi" "$uki_temp" && cmp -s "$backup/limine.conf.new" "$config_temp" || fail 'Staged UKI/config copy mismatch.'
sync -f "$uki_temp"; sync -f "$config_temp"
if (( upgrade )); then
  cmp -s "$loose" "$backup/loose.original.img" && cmp -s "$root_config" "$backup/plymouthd.conf.original" || fail 'Loose image or root config changed concurrently.'
  diff -qr "$root_theme" "$backup/theme.approved" >/dev/null && diff -qr "$here/theme" "$backup/theme.approved" >/dev/null || fail 'Theme assets changed concurrently.'
  loose_temp=$(mktemp --tmpdir=/boot .zenless-loose.XXXXXXXX)
  cp --preserve=mode,timestamps -- "$backup/loose-new.img" "$loose_temp"
  cmp -s "$backup/loose-new.img" "$loose_temp" || fail 'Loose staged image mismatch.'
  sync -f "$loose_temp"
  loose_installed=1
  mv -fT -- "$loose_temp" "$loose"; loose_temp=
  sync -f "$loose"
fi
cmp -s "$backup/original.efi" "$uki" && cmp -s "$backup/limine.conf.original" "$config" || fail 'Boot files changed concurrently; aborting.'
# Pair renames cannot be atomic as a unit across a hard power loss. Normal
# failure/interruption restores both; never deliberately power off mid-write.
installed=1
mv -fT -- "$uki_temp" "$uki"; uki_temp=
mv -fT -- "$config_temp" "$config"; config_temp=
sync -f "$uki"; sync -f "$config"
cmp -s "$backup/new.efi" "$uki" && cmp -s "$backup/limine.conf.new" "$config" || fail 'Installed UKI/config copy mismatch.'
python3 "$here/limine-uki-hash.py" "$config" "$backup/original.efi" "$uki" "$backup/limine.conf.final"
cmp -s "$config" "$backup/limine.conf.final" || fail 'Live UKI digest does not match installed Limine pin.'
verify=(--new "$uki" --assets-dir "$root_theme")
if (( upgrade )); then
  cmp -s "$loose" "$backup/loose-new.img" && cmp -s "$root_config" "$backup/plymouthd.conf.original" || fail 'Installed loose image or root config mismatch.'
  diff -qr "$root_theme" "$backup/theme.approved" >/dev/null && diff -qr "$here/theme" "$backup/theme.approved" >/dev/null || fail 'Final approved theme mismatch.'
  verify+=(--loose "$loose")
fi
python3 "$here/uki-inspect.py" "$backup/original.efi" "$backup" "${verify[@]}"
trap - EXIT INT TERM
if (( upgrade )); then
  [[ -z "$theme_displaced" ]] || rm -rf -- "$theme_displaced"
  printf 'ZENLESS THEME UPGRADE VERIFIED AND INSTALLED.\nBackup: %s\nRoot theme, loose initramfs, UKI and Limine pin verified. Reboot only when ready; kernel and encryption unchanged.\n' "$backup"
else
  printf 'UKI AND LIMINE HASH VERIFIED AND INSTALLED: %s\nBackup: %s/{original.efi,limine.conf.original}\nReboot only when ready. Boot entries, kernel and encryption parameters unchanged.\n' "$uki" "$backup"
fi
