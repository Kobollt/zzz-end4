#!/usr/bin/env bash
set -euo pipefail
repo=$(realpath "$(dirname "$0")/../..")
work=$(mktemp -d /tmp/zzz-firefox-qa.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work"/{home,config,cache,data,run,profile,state/quickshell/user/generated}; chmod 700 "$work/run"; touch "$work/profile/prefs.js"
python3 - "$work/state/quickshell/user/generated/colors.json" <<'PY'
import json,sys
roles={'surface':'#131412','surface_container_low':'#191a18','surface_container':'#1f201e','surface_container_high':'#292a28','on_surface':'#e4e2df','on_surface_variant':'#c8c6c3','primary':'#becab8','on_primary':'#293327','secondary_container':'#41483e','on_secondary_container':'#dee5d8','outline_variant':'#474745','error':'#ffb4ab'}
open(sys.argv[1],'w').write(json.dumps(roles))
PY
XDG_STATE_HOME="$work/state" PYTHONDONTWRITEBYTECODE=1 python3 "$repo/scripts/firefox/install.py" "$work/profile"
# In isolated namespace the profile palette link points to the fixture state.
ln -sfn /tmp/qa/state/quickshell/user/generated/firefox/colors.css "$work/profile/chrome/zzz-firefox/colors.css"
# Optional authorized theme, copied alone (no profile information). Used to
# exercise competing browser theme tokens without changing the user profile.
if [[ $# -ge 2 ]]; then cp -- "$2" "$work/competing-theme.xpi"; fi
if [[ $# -ge 3 ]]; then cp -- "$3" "$work/custom-new-tab.xpi"; touch "$work/test-startup"; fi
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
 --setenv HOME /tmp/qa/home --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state --setenv XDG_DATA_HOME /tmp/qa/data --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_RUNTIME_DIR /tmp/qa/run --unsetenv WAYLAND_DISPLAY --unsetenv DISPLAY --unsetenv DBUS_SESSION_BUS_ADDRESS --setenv MOZ_ENABLE_WAYLAND 1 --setenv MOZ_WEBRENDER 0 --setenv MOZ_REMOTE_ALLOW_SYSTEM_ACCESS 1 -- bash -c '
      set -e
      printf "output HEADLESS-1 resolution 1280x800\nxwayland disable\n" >/tmp/qa/sway.conf
      WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 sway --config /tmp/qa/sway.conf >/tmp/qa/sway.log 2>&1 & wp=$!
      trap "kill $wp 2>/dev/null || true" EXIT
      for i in $(seq 1 50);do socket=$(find /tmp/qa/run -name "wayland-*" -type s -print -quit); [ -z "$socket" ] || { export WAYLAND_DISPLAY=${socket##*/}; break; }; sleep .1;done
      firefox --no-remote --profile /tmp/qa/profile --marionette --remote-allow-system-access about:blank >/tmp/qa/firefox.log 2>&1 & ff=$!
      mkdir -p /tmp/qa/site; printf "<html><title>Synthetic page</title><body>QA</body></html>" >/tmp/qa/site/index.html
      python3 -m http.server 8888 --bind 127.0.0.1 --directory /tmp/qa/site >/tmp/qa/http.log 2>&1 & hp=$!
      trap "kill $ff $wp $hp 2>/dev/null || true" EXIT
      python3 /tmp/qa/project/tests/firefox-style/qa.py >/tmp/qa/qa.log 2>&1 & qp=$!
      for i in $(seq 1 150);do [ ! -f /tmp/qa/menu-ready ] || { grim /tmp/qa/menu.png;touch /tmp/qa/menu-shot;break; }; kill -0 "$qp" 2>/dev/null || break;sleep .2; done
      for i in $(seq 1 50);do [ ! -f /tmp/qa/tabs-ready ] || { grim /tmp/qa/tabs.png;touch /tmp/qa/tabs-shot;break; }; kill -0 "$qp" 2>/dev/null || break;sleep .2; done
      wait "$qp" || { cat /tmp/qa/qa.log;tail -30 /tmp/qa/firefox.log;exit 1; };cat /tmp/qa/qa.log
      if [ -f /tmp/qa/test-startup ]; then
        wait "$ff" || true
        PYTHONDONTWRITEBYTECODE=1 python3 /tmp/qa/project/scripts/firefox/startup.py /tmp/qa/profile
        touch /tmp/qa/startup-phase
        firefox --no-remote --profile /tmp/qa/profile --marionette --remote-allow-system-access >/tmp/qa/firefox-restart.log 2>&1 & ff=$!
        trap "kill $ff $wp $hp 2>/dev/null || true" EXIT
        python3 /tmp/qa/project/tests/firefox-style/qa.py >/tmp/qa/startup.log 2>&1 || { cat /tmp/qa/startup.log;tail -30 /tmp/qa/firefox-restart.log;exit 1; }
        cat /tmp/qa/startup.log
      fi
 '
if [[ $# -gt 0 ]]; then mkdir -p "$1";cp "$work/menu.png" "$work/tabs.png" "$1/";fi
