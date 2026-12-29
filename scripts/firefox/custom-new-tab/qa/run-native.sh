#!/usr/bin/env bash
set -euo pipefail
here=$(realpath "$(dirname "$0")")
[[ $# -ge 2 && $# -le 4 ]] || { echo "Usage: $0 signed-original.xpi unsigned-update.xpi [screenshots-dir] [desktop|compact]" >&2; exit 2; }
original=$(realpath "$1");update=$(realpath "$2");[[ -f "$original" && -f "$update" && "$original" != "$update" ]]
mode=${4:-desktop};[[ "$mode" == desktop || "$mode" == compact ]]
width=1600;height=960;[[ "$mode" != compact ]] || { width=700;height=800; }
work=$(mktemp -d /tmp/custom-newtab-qa.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work"/{home,cache,config,state,data,run,profile};chmod 700 "$work/run";touch "$work/profile/prefs.js"
cp -- "$original" "$work/original.xpi";cp -- "$update" "$work/update.xpi";chmod 400 "$work/original.xpi" "$work/update.xpi"
if [[ "$mode" == desktop ]];then python3 "$here/fixture.py" "$work/update.xpi" "$work/update-test.xpi";chmod 400 "$work/update-test.xpi";fi
cat > "$work/profile/user.js" <<'PREFS'
user_pref("marionette.port", 2828);
user_pref("browser.startup.homepage_override.mstone", "ignore");
user_pref("browser.startup.homepage", "about:blank");
user_pref("browser.startup.page", 0);
user_pref("browser.aboutwelcome.enabled", false);
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("ui.systemUsesDarkTheme", 1);
user_pref("network.captive-portal-service.enabled", false);
user_pref("app.update.enabled", false);
user_pref("extensions.update.enabled", false);
user_pref("toolkit.telemetry.reportingpolicy.firstRun", false);
PREFS
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$here" /tmp/qa/test-code --tmpfs "$HOME" \
 --setenv HOME /tmp/qa/home --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state --setenv XDG_DATA_HOME /tmp/qa/data --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_RUNTIME_DIR /tmp/qa/run --unsetenv WAYLAND_DISPLAY --unsetenv DISPLAY --unsetenv DBUS_SESSION_BUS_ADDRESS --setenv MOZ_ENABLE_WAYLAND 1 --setenv MOZ_WEBRENDER 0 --setenv MOZ_REMOTE_ALLOW_SYSTEM_ACCESS 1 --setenv CUSTOM_NEWTAB_QA_MODE "$mode" --setenv QA_W "$width" --setenv QA_H "$height" -- bash -c '
 set -euo pipefail
 weston --backend=headless --renderer=pixman --shell=desktop --socket=qa-wayland --width="$QA_W" --height="$QA_H" --idle-time=0 --no-config --log=/tmp/qa/weston.log & wp=$!
 trap "kill $wp 2>/dev/null || true" EXIT
 export WAYLAND_DISPLAY=qa-wayland
 for i in $(seq 1 50);do [ -S /tmp/qa/run/qa-wayland ] && break;sleep .1;done
 firefox --no-remote --profile /tmp/qa/profile --marionette --remote-allow-system-access about:blank >/tmp/qa/firefox.log 2>&1 & ff=$!
 trap "kill $ff $wp 2>/dev/null || true" EXIT
 python3 /tmp/qa/test-code/native.py
 '
if [[ $# -ge 3 && -n "$3" ]];then mkdir -p "$3";cp -- "$work"/*.png "$3/";fi
