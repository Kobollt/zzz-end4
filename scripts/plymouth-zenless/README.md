# Zenless disk unlock — Plymouth

A quiet early-boot theme separate from the CRT SDDM greeter. It uses the shell's mint, orange and warm-white palette, Inter lettering and existing Japanese secondary caption. The 7 theme files use under 50 KiB on disk, no video, audio, SDDM/Qt, external network, or animation decoder. Static branding is rasterized to work in initramfs without CJK fonts. All prompts are drawn by Plymouth's native callback; the theme sees only the number of password bullets, never the entered password, and never handles authentication or disk keys. It shows the native prompt (including volume name or token instructions), masks input, bounds the number of dots, forwards error/retry messages, and leaves Escape/Enter/keyboard layout to Plymouth. Escape is the native details/text fallback. English UI label: `Unlock encrypted disk`.

## Activate on the inspected MacBook (one command)

The observed aarch64 Omarchy/Asahi laptop has a single `linux-aurora` default preset, `/boot/initramfs-linux-aurora.img` (29.3 MB), separate ext4 `/boot` with 1.8 GiB free, and Plymouth 26.134.222-3. For that exact layout, after pulling this repository:

```bash
bash ~/.config/quickshell/zzz-end4/scripts/plymouth-zenless/activate-asahi.sh
```

This owner-run command checks architecture, mounted boot partition, expected preset and paths, symlinks, required plugins and free space; stages the theme, makes and verifies private root-only backups, selects the theme, rebuilds **only** `linux-aurora`, and verifies every theme file plus Plymouth script/FreeType/native text plugins in the actual initramfs listing. It restores the exact former config and boot image from the verified backup if rebuild/validation fails. It never reboots automatically. On Limine UKI installations do not reboot until the second-phase repair below reports its own verified success. Otherwise reboot only after the explicit success message, with a working recovery option available. If activation fails, follow the error/backup path instead of rebooting. Do not copy a previous-kernel backup over a newer kernel.


## Required second phase for the enabled Limine UKI

On this Asahi Mac, the firmware runtime `LoaderImageIdentifier` and `StubImageIdentifier` identify **`/boot/efi/EFI/Linux/omarchy_linux-aurora.efi`**. Omarchy's Apple-specific mkinitcpio wrapper deliberately rebuilds the loose `/boot/initramfs-linux-aurora.img` without rebuilding the active UKI. Therefore, a successful loose-initramfs activation alone will not change the LUKS screen.

After the root filesystem theme is `zenless-unlock` and the installed assets have been staged by the initial activation, run:

```bash
sudo bash ~/.config/quickshell/zzz-end4/scripts/plymouth-zenless/repair-uki-asahi.sh
```

This targets the exact observed Limine UKI and **its one existing BLAKE2b digest pin** in `/boot/efi/limine.conf`. It refuses a different boot path, a missing ESP mount, insufficient space, ambiguous configuration, different kernel, signed UKI, Secure Boot or enrolled configuration, mismatched original hash, unknown original theme, missing assets or changed embedded command line. It locks the same vendor boot-partition mutex, saves and verifies exact copies of the old UKI and config under a root-only `/var/lib/zenless-uki-backup.*` directory, uses the official `mkinitcpio` UKI builder directed to a private stage, and verifies the new embedded initramfs actually selects `zenless-unlock`, contains every theme asset and keeps cryptsetup components. It compares old/new embedded kernel bytes, command line, uname, OS release and optional UEFI splash; it calculates the new BLAKE2b-512 digest and prepares a byte-for-byte config diff containing only that digest. Both files are staged and verified before replacing their exact existing paths. Normal failures or interrupts restore both original files. The two renames are not a single atomic operation across a hard loss of power: do not deliberately power off during the transaction, and maintain working recovery access. No Limine entry rewrite, loader reinstall, key changes, fallback deletion, disabled verification, or reboot. Reboot only after `UKI AND LIMINE HASH VERIFIED AND INSTALLED`. Keep the old image/config backup until successful boot. If validation fails, do not bypass it or reboot for a test; report the exact failure instead.

### Repair the hash after earlier UKI-only activation

An earlier version replaced the UKI without updating Limine's hash pin. If this exact known `linux-aurora` entry reported a file-hash mismatch and you continued once to the normal desktop, **do not rebuild again**. Run the separate checksum-only repair:

```bash
sudo bash ~/.config/quickshell/zzz-end4/scripts/plymouth-zenless/repair-uki-hash-asahi.sh
```

It requires the live UKI to be byte-identical to `new.efi` in exactly one private root-owned earlier backup directory, verifies the old/new UKI sections and themes, and requires the pinned digest to equal the BLAKE2b-512 of the corresponding `original.efi`. It backs up `limine.conf` under `/var/lib/zenless-limine-hash-backup.*`, changes only the matching 128-character digest, checks that the actual UKI is unchanged, and restores the original config on write/verification error. If it finds no unique trusted match, it stops without changes. Success is `LIMINE UKI HASH VERIFIED AND UPDATED` or `LIMINE UKI HASH ALREADY VERIFIED`; only then reboot. Never remove the hash or turn off verification to silence a mismatch.

The digest format follows [Limine v12's official configuration documentation](https://github.com/Limine-Bootloader/Limine/blob/v12.x/CONFIG.md#paths). The vendor `limine-entry-tool --add-uki` and `limine-mkinitcpio` update/rewrite entries and may touch fallback/legacy entries, so the narrowly scoped theme installer uses the same official image builder but does not invoke those entry-changing operations.

`tests/plymouth-zenless/test-uki-repair.sh`, `test-hash-repair.sh`, and `test-limine-hash.py` exercise the combined and separate owner entrypoints with synthetic EFI variables and intentionally non-bootable PE fixtures in a private root: successful pair replacement, redesign of an already installed Zenless theme, build failure, kernel mismatch, missing file, old-hash mismatch, post-replacement rollback of each file, unsigned-image checks, idempotent hash repair and duplicate-config refusal. They do not write host EFI or read actual secrets.

## Manual stage and activation on Omarchy / Asahi Arch

Prerequisites: the existing Plymouth and mkinitcpio installation already successfully unlocks LUKS. Do **not** disable encryption, change LUKS keyslots, PAM, boot arguments, SDDM, or keyboard hooks for this theme. SDDM remains the later, separate login and CRT screen.

Run the following as the desktop user after fetching the repository update. This installs only the theme's own files and doesn't change boot configuration or reboot:

```bash
bash ~/.config/quickshell/zzz-end4/scripts/plymouth-zenless/install.sh
```

Before activating, verify the existing selected theme and the `/boot` mount, inspect the existing mkinitcpio presets and ensure space for rebuilding. Keep a working boot/recovery option accessible. Example for the observed Omarchy setup:

```bash
plymouth-set-default-theme
findmnt /boot
ls -lh /boot/initramfs-linux-aurora.img
ls /etc/mkinitcpio.d/linux-aurora.preset
df -h /boot /
```

Save the original config and boot images (root-only archive so it never exposes initramfs contents to other users). If this layout has changed, do not run the Mac-specific helper and review the new preset and boot output paths first. The original theme on the inspected MacBook was `omarchy`.

```bash
backup="/var/lib/zenless-unlock-backup-$(date +%Y%m%d-%H%M%S)"
sudo install -d -m 0700 "$backup"
sudo cp -a /etc/plymouth/plymouthd.conf /boot/initramfs-linux-aurora.img "$backup/"
printf 'Backup: %s\n' "$backup"
```

Only after staging and making the backup, explicitly activate the theme and rebuild existing presets using the current system's mkinitcpio hooks; this does not change encryption, settings or session. Avoid `-R` (which can select another initramfs tool) and avoid `systemctl restart sddm`.

```bash
sudo plymouth-set-default-theme zenless-unlock
sudo mkinitcpio -p linux-aurora
```

If the build fails, restore the original theme config and boot image(s) from the exact backup before rebooting. Do **not** reboot on a failed build or missing theme. For every initramfs that the bootloader actually uses, verify contents with e.g.:

```bash
sudo lsinitcpio /boot/initramfs-linux-aurora.img | grep -E 'zenless-unlock/(zenless-unlock\.(script|plymouth)|setup\.png|brand\.png|caption\.png|panel\.png|bullet\.png)|plymouth/script\.so|label-freetype\.so'
```

All seven assets plus script and font renderer must be present. Keep the saved original boot image until a real successful boot. On the first reboot, use the usual disk passphrase (not a new password). After unlocking, SDDM asks the normal user-login password separately. If the graphics misbehave, press **Esc** for the native text prompt; its visible behavior was exercised at 1280×720 using the real Plymouth daemon and initramfs-style FreeType. A larger nested Xwayland display did not visibly update the details screen; physical Retina fallback remains unverified. If a graphical prompt can't be recovered, use the existing boot/recovery editor to remove `splash` and (if necessary) temporarily add `plymouth.enable=0` for one boot. Keep the existing root-encryption parameters intact. That bootloader workflow depends on the laptop, so don't blindly rewrite its config.

## Rollback

After a successful login, restore the old theme (normally Omarchy) and rebuild:

```bash
sudo plymouth-set-default-theme omarchy
sudo mkinitcpio -p linux-aurora
```

Alternatively restore the exact original `plymouthd.conf` and initramfs/UKI outputs from the private backup if the rebuild failed. Do not copy over a newer kernel's image with an older one after unrelated system upgrades. The new files can remain installed harmlessly; staging never touches existing theme files.

## Reproducible visual regression

`tests/plymouth-zenless/run.sh` accepts the extracted official Arch Plymouth package (not installed), optional framebuffer resolution. It runs the package's real daemon with a fake root namespace/private Plymouth sockets, isolated Weston/Xwayland software display, no host devices/session/authentication, and synthetic input only. It checks boot -> native request -> masked input -> backspace -> Escape text console -> graphical return -> fake backend retry message -> submit. Remove label-pango in the temporary staging directory to emulate Arch initramfs's label-freetype. The test does not boot the actual Mac or use cryptsetup, real credentials or disk keys. 1280×720 native Escape and graphical return passed; the 2560×1664 native details visual transition could not be confirmed in Xwayland, even though graphics/input/retry/submit all worked there. Physical ARM/DRM and actual initramfs activation remain to be verified by the owner after applying the safe steps above.

`tests/plymouth-zenless/test-activation.sh` verifies the exact owner activation helper against isolated synthetic boot paths: success, rebuild failure and rollback, missing theme asset/validation failure and rollback, preflight symlink refusal. It never runs actual sudo or touches real boot files.
