#!/usr/bin/env bash
# Complete owner-entrypoint test with synthetic EFI variables, images and tools.
# No actual EFI partition, crypto keys, boot files or root permissions involved.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d "${TMPDIR:-/tmp}/zenless-uki-qa.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
lib64=(); [[ ! -e /lib64 ]] || lib64=(--ro-bind /lib64 /lib64)
for mode in success build-fail mismatch verify-fail post-fail signed; do
  dir=$work/$mode
  mkdir -p "$dir"/{boot/efi/EFI/Linux,var/lib/omarchy,efivars,modules,bin,pe}
  python3 "$repo/tests/plymouth-zenless/uki-fixtures.py" "$dir/pe"
  original=old; [[ $mode != signed ]] || original=signed
  cp "$dir/pe/$original.efi" "$dir/boot/efi/EFI/Linux/omarchy_linux-aurora.efi"
  printf 'kernel placeholder\n' > "$dir/modules/vmlinuz"
  cp "$dir/modules/vmlinuz" "$dir/boot/vmlinuz-linux-aurora"
  printf 'linux-aurora\n' > "$dir/modules/pkgbase"
  touch "$dir/var/lib/omarchy/limine.enabled"
  python3 - "$dir/efivars" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1])
for n,v in [('LoaderImageIdentifier','/\\EFI\\Linux\\omarchy_linux-aurora.efi'),('StubImageIdentifier','/\\EFI\\Linux\\omarchy_linux-aurora.efi'),('LoaderInfo','Limine fixture')]:
 (p/(n+'-fixture')).write_bytes(b'\0'*4+(v+'\0').encode('utf-16le'))
(p/'SecureBoot-fixture').write_bytes(b'\0'*5)
PY
  cat > "$dir/bin/uname" <<'SH'
#!/bin/bash
[[ $1 == -m ]] && { echo aarch64; exit; }
echo 7.3.0-synthetic
SH
  cat > "$dir/bin/findmnt" <<'SH'
#!/bin/bash
[[ "$*" == *TARGET* ]] && { echo /boot/efi; exit; }
echo vfat
SH
  cat > "$dir/bin/plymouth-set-default-theme" <<'SH'
#!/bin/bash
echo zenless-unlock
SH
  cat > "$dir/bin/mkinitcpio" <<'SH'
#!/bin/bash
[[ "$*" == *'--kernel 7.3.0-synthetic'* && "$*" == *'--nopost'* ]] || exit 12
[[ $QA_MODE != build-fail ]] || exit 13
out=''; while (($#)); do if [[ $1 == --uki ]]; then out=$2; break; fi; shift; done
[[ -n $out ]] || exit 14
image=new; [[ $QA_MODE != mismatch ]] || image=wrong-kernel
cp "/qa/pe/$image.efi" "$out"
SH
  cat > "$dir/bin/lsinitcpio" <<'SH'
#!/bin/bash
printf '%s\n' usr/lib/systemd/system-generators/systemd-cryptsetup-generator usr/lib/systemd/systemd-cryptsetup
if [[ "$*" == *new.efi ]]; then
 for f in zenless-unlock.plymouth zenless-unlock.script setup.png brand.png caption.png panel.png bullet.png; do [[ $QA_MODE == verify-fail && $f == bullet.png ]] && continue; printf 'usr/share/plymouth/themes/zenless-unlock/%s\n' "$f"; done
 for f in script.so label-freetype.so text.so details.so; do printf 'usr/lib/plymouth/%s\n' "$f"; done
fi
SH
  cat > "$dir/bin/sync" <<'SH'
#!/bin/bash
if [[ $QA_MODE == post-fail && "$*" == '-f /boot/efi/EFI/Linux/omarchy_linux-aurora.efi' && ! -e /qa/sync-failed ]]; then touch /qa/sync-failed; exit 19; fi
exit 0
SH
  chmod +x "$dir/bin/"*
  # Bind synthetic module directory over an existing host directory; mock uname
  # and path specific binaries without writing to /usr, /sys, or /boot on host.
  modules_target=/usr/lib/modules/7.3.0-synthetic
  modules_overlay=()
  [[ -d $modules_target ]] || modules_overlay=(--overlay-src /usr/lib/modules --tmp-overlay /usr/lib/modules)
  # On current Asahi btrfs, user overlays are unavailable. Use existing module
  # directory as the test's dummy version pathname instead.
  actual_version=$(uname -r); modules_target=/usr/lib/modules/$actual_version
  if [[ -d $modules_target ]]; then
    modules_overlay=()
    sed -i "s/7.3.0-synthetic/$actual_version/g" "$dir/bin/uname" "$dir/bin/mkinitcpio"
  fi
  if bwrap --unshare-all --uid 0 --gid 0 --ro-bind /usr /usr --ro-bind /lib /lib "${lib64[@]}" --ro-bind /bin /bin --ro-bind /etc /etc --bind "$dir/boot" /boot --bind "$dir/var/lib" /var/lib --ro-bind "$dir/efivars" /sys/firmware/efi/efivars "${modules_overlay[@]}" --ro-bind "$dir/modules" "$modules_target" --ro-bind "$repo/scripts/plymouth-zenless/theme" /usr/share/plymouth/themes/zenless-unlock --ro-bind "$repo/scripts/plymouth-zenless" /theme --bind "$dir" /qa --ro-bind "$dir/bin/uname" /usr/bin/uname --ro-bind "$dir/bin/findmnt" /usr/bin/findmnt --ro-bind "$dir/bin/plymouth-set-default-theme" /usr/bin/plymouth-set-default-theme --ro-bind "$dir/bin/mkinitcpio" /usr/bin/mkinitcpio --ro-bind "$dir/bin/lsinitcpio" /usr/bin/lsinitcpio --ro-bind "$dir/bin/sync" /usr/bin/sync --proc /proc --dev /dev --tmpfs /tmp --tmpfs /run --setenv QA_MODE "$mode" -- /bin/bash /theme/repair-uki-asahi.sh > "$dir/log" 2>&1; then
    [[ $mode == success ]] || { cat "$dir/log"; echo "Unexpected success: $mode" >&2; exit 1; }
    cmp -s "$dir/pe/new.efi" "$dir/boot/efi/EFI/Linux/omarchy_linux-aurora.efi"
    grep -q 'UKI VERIFIED AND INSTALLED' "$dir/log"
  else
    [[ $mode != success ]] || { cat "$dir/log"; exit 1; }
    cmp -s "$dir/pe/$original.efi" "$dir/boot/efi/EFI/Linux/omarchy_linux-aurora.efi"
    if [[ $mode == post-fail ]]; then grep -q 'Original EFI image restored' "$dir/log"; fi
  fi
  [[ -z $(find "$dir/boot/efi/EFI/Linux" -name '.zenless-*.efi' -print) ]]
  echo "PASS $mode"
done
