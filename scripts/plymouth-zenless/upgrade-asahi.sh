#!/usr/bin/env bash
# Explicit owner-run complete transaction for an already activated Zenless theme.
set -euo pipefail
[[ $# == 0 && $EUID == 0 ]] || { echo 'Run: sudo bash upgrade-asahi.sh' >&2; exit 2; }
here=$(realpath "$(dirname "$0")")
exec /usr/bin/bash "$here/repair-uki-asahi.sh" --upgrade
