#!/usr/bin/env bash
# Full desktop installation for Arch. Run from a terminal as the desktop user.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
if (( EUID == 0 )); then echo 'Run bash install.sh without sudo.' >&2; exit 1; fi
if ! command -v pacman >/dev/null; then echo 'This installer requires Arch Linux and pacman.' >&2; exit 1; fi
if [[ ! -f shell.qml || ! -d .git ]]; then echo 'Run from a git clone of zzz-end4.' >&2; exit 1; fi
if [[ "$PWD" != "$(realpath -m "$HOME/.config/quickshell/zzz-end4")" ]]; then
    echo 'Clone the project into ~/.config/quickshell/zzz-end4 first.' >&2
    exit 1
fi

sddm_args=()
if [[ ${1:-} == --update ]]; then
    sddm_args+=(--preserve-selection)
fi

echo '1/4  Arch packages, including SDDM'
mapfile -t packages < requires/arch.txt
if ! pacman -T ttf-material-symbols-variable >/dev/null; then
    packages+=(ttf-material-symbols-variable)
fi
sudo pacman -Syu --needed "${packages[@]}"
if [[ ! -e "${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs" && ! -L "${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs" ]]; then
    xdg-user-dirs-update
fi

echo '2/4  Color tools'
bash requires/setup-colors.sh

echo '3/4  Hyprland, Kitty, Zsh, Fastfetch, Matugen and wallpapers'
python3 scripts/install-dotfiles.py --apply
python3 scripts/dolphin/install.py --apply
python3 scripts/nautilus/install.py --apply
Hyprland --verify-config -c "$HOME/.config/hypr/hyprland.lua"

echo '4/4  SDDM login screen'
bash scripts/sddm-presentation/bootstrap.sh "${sddm_args[@]}"
if [[ ${1:-} == --update ]]; then
    echo 'Update complete.'
    exit 0
fi
manager=/etc/systemd/system/display-manager.service
if [[ ! -L "$manager" && ! -e "$manager" ]]; then
    sudo systemctl enable sddm.service
elif [[ "$(basename "$(readlink -f "$manager")")" != sddm.service ]]; then
    echo "Current display manager: $(readlink -f "$manager")"
    read -r -p 'Use SDDM instead at next boot? [y/N] ' choice || choice=n
    if [[ "$choice" =~ ^[Yy]([Ee][Ss])?$ ]]; then
        sudo systemctl enable --force sddm.service
    else
        echo 'ZZZ theme installed. Your current display manager remains enabled.'
    fi
fi
echo 'Done. Save your work, reboot and select Hyprland at login.'
