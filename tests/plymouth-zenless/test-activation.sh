#!/usr/bin/env bash
# Never touch real boot files. Run activation against synthetic bind mounts and
# fake boot tools, testing exact success/failure rollback and refusing symlinks.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d "${TMPDIR:-/tmp}/zenless-activation-qa.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
for mode in success build-fail verify-fail symlink; do
  dir=$work/$mode
  mkdir -p "$dir"/{boot,etc/plymouth,etc/mkinitcpio.d,var/lib,plugins,themes,bin}
  printf '[Daemon]\nTheme=omarchy\n' > "$dir/etc/plymouth/plymouthd.conf"
  printf 'old initramfs fixture\n' > "$dir/boot/initramfs-linux-aurora.img"
  printf 'kernel placeholder\n' > "$dir/boot/vmlinuz-linux-aurora"
  printf '%s\n' 'ALL_kver="/boot/vmlinuz-linux-aurora"' "PRESETS=('default')" 'default_image="/boot/initramfs-linux-aurora.img"' > "$dir/etc/mkinitcpio.d/linux-aurora.preset"
  touch "$dir/plugins/script.so" "$dir/plugins/label-freetype.so"
  [[ $mode == symlink ]] && { mv "$dir/boot/initramfs-linux-aurora.img" "$dir/boot/real"; ln -s real "$dir/boot/initramfs-linux-aurora.img"; }
  cat > "$dir/bin/uname" <<'SH'
#!/bin/bash
printf 'aarch64\n'
SH
  cat > "$dir/bin/sudo" <<'SH'
#!/bin/bash
[[ ${1:-} == -v ]] && exit 0
exec "$@"
SH
  cat > "$dir/bin/plymouth-set-default-theme" <<'SH'
#!/bin/bash
if [[ $# == 0 ]]; then sed -n 's/^Theme=//p' /etc/plymouth/plymouthd.conf; else printf '[Daemon]\nTheme=%s\n' "$1" > /etc/plymouth/plymouthd.conf; fi
SH
  cat > "$dir/bin/mkinitcpio" <<'SH'
#!/bin/bash
[[ "$*" == '-p linux-aurora' ]] || exit 12
printf 'new initramfs fixture\n' > /boot/initramfs-linux-aurora.img
[[ $QA_MODE != build-fail ]]
SH
  cat > "$dir/bin/lsinitcpio" <<'SH'
#!/bin/bash
[[ "$*" == /boot/initramfs-linux-aurora.img ]] || exit 12
for f in zenless-unlock.plymouth zenless-unlock.script setup.png brand.png caption.png panel.png bullet.png; do [[ $QA_MODE == verify-fail && $f == bullet.png ]] && continue; printf 'usr/share/plymouth/themes/zenless-unlock/%s\n' "$f"; done
for f in script.so label-freetype.so text.so details.so; do printf 'usr/lib/plymouth/%s\n' "$f"; done
SH
  chmod +x "$dir/bin/"*
  if bwrap --unshare-all --ro-bind /usr /usr --overlay-src /usr/lib --tmp-overlay /usr/lib --ro-bind /lib /lib --ro-bind /lib64 /lib64 --ro-bind /bin /bin --ro-bind /etc /etc --overlay-src /etc --tmp-overlay /etc --bind "$dir/etc/plymouth" /etc/plymouth --bind "$dir/etc/mkinitcpio.d" /etc/mkinitcpio.d --bind "$dir/boot" /boot --bind "$dir/var/lib" /var/lib --ro-bind "$dir/plugins" /usr/lib/plymouth --bind "$dir/themes" /usr/share/plymouth/themes --ro-bind "$dir/bin" /qa-bin --ro-bind "$repo/scripts/plymouth-zenless" /theme --proc /proc --dev /dev --tmpfs /tmp --setenv QA_MODE "$mode" --setenv PATH /qa-bin:/usr/bin -- /bin/bash /theme/activate-asahi.sh > "$dir/log" 2>&1; then
    [[ $mode == success ]] || { cat "$dir/log"; echo "unexpected success: $mode" >&2; exit 1; }
    grep -q '^Theme=zenless-unlock$' "$dir/etc/plymouth/plymouthd.conf"
    grep -q '^new initramfs fixture$' "$dir/boot/initramfs-linux-aurora.img"
  else
    [[ $mode != success ]] || { cat "$dir/log"; exit 1; }
    grep -q '^Theme=omarchy$' "$dir/etc/plymouth/plymouthd.conf"
    grep -q '^old initramfs fixture$' "$dir/boot/initramfs-linux-aurora.img"
    [[ $mode == symlink ]] || grep -q 'Original files restored' "$dir/log"
  fi
  echo "PASS $mode"
done
