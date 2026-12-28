#!/usr/bin/env bash
# Downloaded as a single command. Keep stdin attached for sudo and pacman.
set -euo pipefail

fail() {
    printf 'zzz-end4: %s\n' "$*" >&2
    exit 1
}

main() {
    local dir="$HOME/.config/quickshell/zzz-end4"
    local repo=https://github.com/Kobollt/zzz-end4.git
    local origin status
    local args=()
    (( EUID != 0 )) || fail 'Run as your desktop user without sudo.'
    command -v pacman >/dev/null || fail 'Arch Linux with pacman is required.'
    command -v git >/dev/null || sudo pacman -Syu --needed git

    if [[ -d "$dir/.git" ]]; then
        cd "$dir"
        origin=$(git config --get remote.origin.url) || fail 'Missing origin remote.'
        case "${origin%.git}" in
            https://github.com/Kobollt/zzz-end4|git@github.com:Kobollt/zzz-end4|ssh://git@github.com/Kobollt/zzz-end4) ;;
            *) fail "Unexpected origin in $dir. No files changed." ;;
        esac
        [[ $(git branch --show-current) == main ]] || fail 'Switch to main first.'
        status=$(git status --porcelain)
        [[ -z "$status" ]] || fail "Save your local changes in $dir first. Check git status."
        git fetch origin refs/heads/main
        git merge-base --is-ancestor HEAD FETCH_HEAD || fail 'Local commits differ from origin/main. Resolve them before updating.'
        git merge --ff-only FETCH_HEAD
        args+=(--update)
    else
        mkdir -p "$(dirname "$dir")"
        # Git refuses an occupied directory and leaves its contents intact.
        git clone --branch main --single-branch "$repo" "$dir"
        cd "$dir"
    fi
    exec bash ./install.sh "${args[@]}"
}

main
