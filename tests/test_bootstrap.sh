#!/usr/bin/env bash
# Execute the README command offline. Use a disposable upstream and installer.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home" PATH="$tmp/bin:$PATH" BOOTSTRAP="$PWD/bootstrap.sh"
mkdir -p "$HOME" "$tmp/bin"
printf '%s\n' '#!/bin/sh' 'cat "$BOOTSTRAP"' > "$tmp/bin/curl"
printf '%s\n' '#!/bin/sh' 'exit 1' > "$tmp/bin/sudo"
chmod +x "$tmp/bin/"*
up="$tmp/upstream"
dir="$HOME/.config/quickshell/zzz-end4"
git init -q -b main "$up"
git config --global user.name Test
git config --global user.email test@example.invalid
git config --global url."file://$up".insteadOf https://github.com/Kobollt/zzz-end4.git
cmd=$(grep -m1 '^bash -c ' README.md)
test "$(rg -c '^bash -c .*bootstrap\.sh' README.md)" = 1
publish() {
    cat > "$up/install.sh" <<EOF
printf '%s|%s\n' '$1' "\$*" >> "\$HOME/runs"
EOF
    git -C "$up" add install.sh
    git -C "$up" commit -qm "$1"
}
publish first
bash -c "$cmd"
publish second
bash -c "$cmd"
bash -c "$cmd"
echo local > "$dir/local-file"
if bash -c "$cmd"; then exit 1; fi
test "$(cat "$dir/local-file")" = local
mv "$dir/local-file" "$tmp/local-file"
git -C "$dir" remote set-url origin https://example.invalid/another.git
if bash -c "$cmd"; then exit 1; fi
test "$(cat "$HOME/runs")" = $'first|\nsecond|--update\nsecond|--update'
