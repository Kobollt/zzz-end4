#!/usr/bin/env bash
# Real hash-repair entrypoint in synthetic private mount namespace only.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d "${TMPDIR:-/tmp}/zenless-hash-qa.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
lib64=(); [[ ! -e /lib64 ]] || lib64=(--ro-bind /lib64 /lib64)
for mode in success idempotent wrong-pin wrong-image duplicate-config post-fail secureboot enrollment; do
  dir=$work/$mode
  mkdir -p "$dir"/{boot/efi/EFI/Linux,var/lib/omarchy,var/lib/zenless-uki-backup.fixture,efivars,bin,pe}
  backup=$dir/var/lib/zenless-uki-backup.fixture
  chmod 700 "$backup"
  python3 "$repo/tests/plymouth-zenless/uki-fixtures.py" "$dir/pe"
  cp "$dir/pe/old.efi" "$backup/original.efi"
  cp "$dir/pe/new.efi" "$backup/new.efi"
  image=new; [[ $mode != wrong-image ]] || image=wrong-kernel
  cp "$dir/pe/$image.efi" "$dir/boot/efi/EFI/Linux/omarchy_linux-aurora.efi"
  touch "$dir/var/lib/omarchy/limine.enabled"
  printf 'ENABLE_UKI=yes\n' > "$dir/limine-default"
  [[ $mode != enrollment ]] || printf 'ENABLE_ENROLL_LIMINE_CONFIG="yes"\n' >> "$dir/limine-default"
  python3 - "$dir" "$mode" <<'PY'
import hashlib,sys
from pathlib import Path
p=Path(sys.argv[1]);mode=sys.argv[2];e=p/'efivars'
for n,v in [('LoaderImageIdentifier','/\\EFI\\Linux\\omarchy_linux-aurora.efi'),('StubImageIdentifier','/\\EFI\\Linux\\omarchy_linux-aurora.efi'),('LoaderInfo','Limine fixture')]:
 (e/(n+'-fixture')).write_bytes(b'\0'*4+(v+'\0').encode('utf-16le'))
(e/'SecureBoot-fixture').write_bytes(b'\0'*4+(b'\1' if mode=='secureboot' else b'\0'))
old=hashlib.blake2b((p/'pe/old.efi').read_bytes()).hexdigest()
new=hashlib.blake2b((p/'pe/new.efi').read_bytes()).hexdigest()
pin=new if mode=='idempotent' else '0'*128 if mode=='wrong-pin' else old
config=f'/Omarchy\n  /linux-aurora\n    protocol: efi\n    path: boot():/EFI/Linux/omarchy_linux-aurora.efi#{pin}\n  /Snapshots\n    path: boot():/EFI/Linux/snapshot.efi#{old}\n'
(p/'boot/efi/limine.conf').write_text(config)
(p/'config-original').write_text(config)
(p/'config-expected').write_text(config.replace('#'+pin+'\n  /Snapshots','#'+new+'\n  /Snapshots'))
if mode=='duplicate-config': (p/'boot/efi/EFI/Linux/limine.conf').write_text(config)
PY
  cat > "$dir/bin/uname" <<'SH'
#!/bin/bash
echo aarch64
SH
  cat > "$dir/bin/findmnt" <<'SH'
#!/bin/bash
[[ "$*" == *TARGET* ]] && { echo /boot/efi; exit; }
echo vfat
SH
  cat > "$dir/bin/sync" <<'SH'
#!/bin/bash
if [[ $QA_MODE == post-fail && "$*" == '-f /boot/efi/limine.conf' && ! -e /qa/sync-failed ]]; then touch /qa/sync-failed; exit 19; fi
exit 0
SH
  chmod +x "$dir/bin/"*
  if bwrap --unshare-all --uid 0 --gid 0 --ro-bind /usr /usr --ro-bind /lib /lib "${lib64[@]}" --ro-bind /bin /bin --ro-bind /etc /etc --ro-bind "$dir/limine-default" /etc/default/limine --bind "$dir/boot" /boot --bind "$dir/var/lib" /var/lib --ro-bind "$dir/efivars" /sys/firmware/efi/efivars --ro-bind "$repo/scripts/plymouth-zenless" /theme --bind "$dir" /qa --ro-bind "$dir/bin/uname" /usr/bin/uname --ro-bind "$dir/bin/findmnt" /usr/bin/findmnt --ro-bind "$dir/bin/sync" /usr/bin/sync --proc /proc --dev /dev --tmpfs /tmp --tmpfs /run --setenv QA_MODE "$mode" -- /bin/bash /theme/repair-uki-hash-asahi.sh > "$dir/log" 2>&1; then
    [[ $mode == success || $mode == idempotent ]] || { cat "$dir/log"; echo "Unexpected success: $mode" >&2; exit 1; }
    cmp -s "$dir/config-expected" "$dir/boot/efi/limine.conf"
    grep -Eq 'LIMINE UKI HASH (VERIFIED AND UPDATED|ALREADY VERIFIED)' "$dir/log"
  else
    [[ $mode != success && $mode != idempotent ]] || { cat "$dir/log"; exit 1; }
    cmp -s "$dir/config-original" "$dir/boot/efi/limine.conf"
    if [[ $mode == post-fail ]]; then grep -q 'Original config restored' "$dir/log"; fi
  fi
  cmp -s "$dir/pe/$image.efi" "$dir/boot/efi/EFI/Linux/omarchy_linux-aurora.efi"
  [[ -z $(find "$dir/boot/efi" -name '.zenless-limine-*' -print) ]]
  echo "PASS $mode"
done
