#!/usr/bin/env bash
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d /tmp/zzz-hover-run.XXXXXX)
echo "Isolated fixture: $work"
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work"/{home,config,cache,data,run,profile,state/quickshell/user/generated,site}; chmod 700 "$work/run"; touch "$work/profile/prefs.js"
cp "$repo/tests/firefox-style/hover.py" "$work/probe.py"
printf '%s' '{"surface":"#131412","surface_container_low":"#191a18","surface_container":"#1f201e","surface_container_high":"#292a28","on_surface":"#e4e2df","on_surface_variant":"#c8c6c3","primary":"#becab8","on_primary":"#293327","secondary_container":"#41483e","on_secondary_container":"#dee5d8","outline_variant":"#474745","error":"#ffb4ab"}' > "$work/state/quickshell/user/generated/colors.json"
XDG_STATE_HOME="$work/state" PYTHONDONTWRITEBYTECODE=1 python3 "$repo/scripts/firefox/install.py" "$work/profile"
ln -sfn /tmp/qa/state/quickshell/user/generated/firefox/colors.css "$work/profile/chrome/zzz-firefox/colors.css"
cat >> "$work/profile/user.js" <<'PREFS'
user_pref("marionette.port", 2828);
user_pref("browser.startup.homepage_override.mstone", "ignore");
user_pref("browser.startup.homepage", "about:blank");
user_pref("browser.startup.page", 0);
user_pref("browser.aboutwelcome.enabled", false);
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("network.captive-portal-service.enabled", false);
user_pref("app.update.enabled", false);
user_pref("toolkit.telemetry.reportingpolicy.firstRun", false);
PREFS
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev --tmpfs /tmp --bind "$work" /tmp/qa --ro-bind "$repo" /tmp/qa/project --tmpfs "$HOME" \
 --setenv HOME /tmp/qa/home --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state --setenv XDG_DATA_HOME /tmp/qa/data --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_RUNTIME_DIR /tmp/qa/run --unsetenv WAYLAND_DISPLAY --unsetenv DISPLAY --unsetenv DBUS_SESSION_BUS_ADDRESS --setenv MOZ_ENABLE_WAYLAND 1 --setenv MOZ_WEBRENDER 0 --setenv MOZ_REMOTE_ALLOW_SYSTEM_ACCESS 1 --setenv WIDTH "${1:-1332}" --setenv HEIGHT "${2:-800}" -- bash -c '
 set -e
 weston --backend=headless --renderer=pixman --shell=desktop --socket=qa-wayland --width="$WIDTH" --height="$HEIGHT" --idle-time=0 --no-config --log=/tmp/qa/weston.log & wp=$!
 trap "kill $wp 2>/dev/null || true" EXIT
 for i in $(seq 1 50);do [[ ! -S /tmp/qa/run/qa-wayland ]] || break;sleep .1;done
 [[ -S /tmp/qa/run/qa-wayland ]]
 export WAYLAND_DISPLAY=qa-wayland
 python3 -m http.server 8888 --bind 127.0.0.1 --directory /tmp/qa/site >/tmp/qa/http.log 2>&1 & hp=$!
 firefox --no-remote --profile /tmp/qa/profile --marionette --remote-allow-system-access about:blank >/tmp/qa/firefox.log 2>&1 & ff=$!
 trap "kill $ff $wp $hp 2>/dev/null || true" EXIT
 python3 /tmp/qa/probe.py
 '
