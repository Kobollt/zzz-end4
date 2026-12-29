#!/usr/bin/env bash
# Build in a new disposable checkout. No install or running-session changes.
set -euo pipefail

if (( $# < 2 )); then
    echo "Usage: $0 LOCAL_NIRI_GIT_CHECKOUT NEW_BUILD_DIRECTORY [cargo build flags...]" >&2
    exit 2
fi
root="$(realpath "$(dirname "$0")")"
source="$(realpath "$1")"
destination="$(realpath -m "$2")"
shift 2
base=6253a42509bae3f16d86357e7a870fc955f29636

# Never modify an existing checkout, even one specified by mistake.
test ! -e "$destination" || { echo "Build destination exists: $destination" >&2; exit 1; }
git -C "$source" cat-file -e "$base^{commit}"
git clone --local --no-hardlinks --no-checkout "$source" "$destination"
git -C "$destination" checkout --detach "$base"
for patch in "$root/0001-momentary-focus.patch" "$root/0002-three-finger-overview.patch" "$root/0003-native-spread-overview.patch" "$root/0004-readable-overflow-pages.patch"; do
    git -C "$destination" apply --check "$patch"
    git -C "$destination" apply "$patch"
done
# This test module is pure Rust and is the same code used in compositor input.
test_binary="$(mktemp)"
trap 'rm -f -- "$test_binary"' EXIT
rustc --edition 2021 --test "$destination/src/input/mission_control.rs" -o "$test_binary"
"$test_binary"
cd "$destination"
cargo build --locked --release "$@"
