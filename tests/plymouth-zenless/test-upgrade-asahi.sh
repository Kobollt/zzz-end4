#!/usr/bin/env bash
# Complete approved-theme transaction in a fake private root. No host boot writes.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d "${TMPDIR:-/tmp}/zenless-upgrade-qa.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
lib64=(); [[ ! -e /lib64 ]] || lib64=(--ro-bind /lib64 /lib64)
for mode in success loose-build-fail uki-build-fail wrong-loose wrong-uki loose-post-fail uki-post-fail config-post-fail wrong-pin old-asset-mismatch; do
  dir=$work/$mode
  mkdir -p "$dir"/{boot/efi/EFI/Linux,var/lib/omarchy,efivars,modules,bin,pe,themes}
  python3 "$repo/tests/plymouth-zenless/uki-fixtures.py" "$dir/pe"
  cp -a "$dir/pe/old-theme" "$dir/themes/zenless-unlock"
  [[ $mode != old-asset-mismatch ]] || printf 'unexpected old bytes' >> "$dir/themes/zenless-unlock/panel.png"
  cp -a "$dir/themes/zenless-unlock" "$dir/theme-original"
  cp "$dir/pe/old-zenless.efi" "$dir/boot/efi/EFI/Linux/omarchy_linux-aurora.efi"
  cp "$dir/pe/loose-old.img" "$dir/boot/initramfs-linux-aurora.img"
  printf 'kernel placeholder\n' > "$dir/modules/vmlinuz"
  cp "$dir/modules/vmlinuz" "$dir/boot/vmlinuz-linux-aurora"
  printf 'linux-aurora\n' > "$dir/modules/pkgbase"
  printf '[Daemon]\nTheme=zenless-unlock\n' > "$dir/plymouthd.conf"
  printf '%s\n' 'ALL_kver="/boot/vmlinuz-linux-aurora"' "PRESETS=('default')" 'default_image="/boot/initramfs-linux-aurora.img"' > "$dir/preset"
  printf 'ENABLE_UKI=yes\n' > "$dir/limine-default"
  touch "$dir/var/lib/omarchy/limine.enabled"
  python3 - "$dir" "$mode" <<'PY'
import hashlib,sys
from pathlib import Path
p=Path(sys.argv[1]);mode=sys.argv[2];e=p/'efivars'
for n,v in [('LoaderImageIdentifier','/\\EFI\\Linux\\omarchy_linux-aurora.efi'),('StubImageIdentifier','/\\EFI\\Linux\\omarchy_linux-aurora.efi'),('LoaderInfo','Limine fixture')]:
 (e/(n+'-fixture')).write_bytes(b'\0'*4+(v+'\0').encode('utf-16le'))
(e/'SecureBoot-fixture').write_bytes(b'\0'*5)
old=hashlib.blake2b((p/'pe/old-zenless.efi').read_bytes()).hexdigest()
new=hashlib.blake2b((p/'pe/new.efi').read_bytes()).hexdigest()
pin='0'*128 if mode=='wrong-pin' else old
config=f'/Omarchy\n  /linux-aurora\n    protocol: efi\n    path: boot():/EFI/Linux/omarchy_linux-aurora.efi#{pin}\n  /Snapshots\n    path: boot():/EFI/Linux/snapshot.efi#{old}\n'
(p/'boot/efi/limine.conf').write_text(config)
(p/'config-original').write_text(config)
(p/'config-expected').write_text(config.replace('#'+pin+'\n  /Snapshots','#'+new+'\n  /Snapshots'))
PY
  actual_version=$(uname -r)
  cat > "$dir/bin/uname" <<SH
#!/bin/bash
[[ \$1 == -m ]] && { echo aarch64; exit; }
echo '$actual_version'
SH
  cat > "$dir/bin/findmnt" <<'SH'
#!/bin/bash
if [[ "$*" == *TARGET* ]]; then echo "${@: -1}"; else echo vfat; fi
SH
  cat > "$dir/bin/plymouth-set-default-theme" <<'SH'
#!/bin/bash
echo zenless-unlock
SH
  cat > "$dir/bin/mkinitcpio" <<'SH'
#!/bin/bash
[[ "$*" == *'--nopost'* ]] || exit 12
out=''; kind=''
while (($#)); do if [[ $1 == --uki || $1 == --generate ]]; then kind=$1;out=$2; break; fi; shift; done
[[ -n $out ]] || exit 14
if [[ $kind == --generate ]]; then
 [[ $QA_MODE != loose-build-fail ]] || exit 13
 image=loose-new.img; [[ $QA_MODE != wrong-loose ]] || image=loose-wrong.img
else
 [[ $QA_MODE != uki-build-fail ]] || exit 13
 image=new.efi; [[ $QA_MODE != wrong-uki ]] || image=wrong-asset.efi
fi
cp "/qa/pe/$image" "$out"
SH
  cat > "$dir/bin/lsinitcpio" <<'SH'
#!/bin/bash
printf '%s\n' usr/lib/systemd/system-generators/systemd-cryptsetup-generator usr/lib/systemd/systemd-cryptsetup
for f in script.so label-freetype.so text.so details.so; do printf 'usr/lib/plymouth/%s\n' "$f"; done
SH
  cat > "$dir/bin/sync" <<'SH'
#!/bin/bash
if [[ ! -e /qa/sync-failed && ( $QA_MODE == loose-post-fail && "$*" == '-f /boot/initramfs-linux-aurora.img' || $QA_MODE == uki-post-fail && "$*" == '-f /boot/efi/EFI/Linux/omarchy_linux-aurora.efi' || $QA_MODE == config-post-fail && "$*" == '-f /boot/efi/limine.conf' ) ]]; then touch /qa/sync-failed; exit 19; fi
exit 0
SH
  chmod +x "$dir/bin/"*
  if bwrap --unshare-all --uid 0 --gid 0 --ro-bind /usr /usr --ro-bind /lib /lib "${lib64[@]}" --ro-bind /bin /bin --ro-bind /etc /etc --ro-bind "$dir/plymouthd.conf" /etc/plymouth/plymouthd.conf --ro-bind "$dir/preset" /etc/mkinitcpio.d/linux-aurora.preset --ro-bind "$dir/limine-default" /etc/default/limine --bind "$dir/boot" /boot --bind "$dir/var/lib" /var/lib --ro-bind "$dir/efivars" /sys/firmware/efi/efivars --ro-bind "$dir/modules" "/usr/lib/modules/$actual_version" --bind "$dir/themes" /usr/share/plymouth/themes --ro-bind "$repo/scripts/plymouth-zenless" /theme --bind "$dir" /qa --ro-bind "$dir/bin/uname" /usr/bin/uname --ro-bind "$dir/bin/findmnt" /usr/bin/findmnt --ro-bind "$dir/bin/plymouth-set-default-theme" /usr/bin/plymouth-set-default-theme --ro-bind "$dir/bin/mkinitcpio" /usr/bin/mkinitcpio --ro-bind "$dir/bin/lsinitcpio" /usr/bin/lsinitcpio --ro-bind "$dir/bin/sync" /usr/bin/sync --proc /proc --dev /dev --tmpfs /tmp --tmpfs /run --setenv QA_MODE "$mode" -- /bin/bash /theme/upgrade-asahi.sh > "$dir/log" 2>&1; then
    [[ $mode == success ]] || { cat "$dir/log"; echo "Unexpected success: $mode" >&2; exit 1; }
    cmp -s "$dir/pe/new.efi" "$dir/boot/efi/EFI/Linux/omarchy_linux-aurora.efi"
    cmp -s "$dir/pe/loose-new.img" "$dir/boot/initramfs-linux-aurora.img"
    cmp -s "$dir/config-expected" "$dir/boot/efi/limine.conf"
    diff -qr "$dir/themes/zenless-unlock" "$repo/scripts/plymouth-zenless/theme" >/dev/null
    grep -q 'ZENLESS THEME UPGRADE VERIFIED AND INSTALLED' "$dir/log"
  else
    [[ $mode != success ]] || { cat "$dir/log"; exit 1; }
    cmp -s "$dir/pe/old-zenless.efi" "$dir/boot/efi/EFI/Linux/omarchy_linux-aurora.efi"
    cmp -s "$dir/pe/loose-old.img" "$dir/boot/initramfs-linux-aurora.img"
    cmp -s "$dir/config-original" "$dir/boot/efi/limine.conf"
    diff -qr "$dir/themes/zenless-unlock" "$dir/theme-original" >/dev/null
    if [[ $mode != wrong-pin && $mode != old-asset-mismatch ]]; then grep -q 'Original EFI image, Limine config, loose image and theme restored' "$dir/log"; fi
  fi
  [[ -z $(find "$dir/boot" "$dir/themes" -name '.zenless-*' -print) ]]
  echo "PASS $mode"
done
