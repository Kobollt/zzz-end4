#!/usr/bin/env bash
set -euo pipefail
root=$(realpath "$(dirname "$0")/..")
work=$(mktemp -d /tmp/zzz-tab-sleep-native.XXXXXX)
echo "Native test workspace: $work"
mkdir -p "$work"/{home,config,cache,data,run,profile,state,site,test-extension}
chmod 700 "$work/run"
if [[ $# -ge 1 ]]; then cp -- "$1" "$work/old-signed.xpi"; fi
printf '127.0.0.1 localhost protected.test sub.protected.test badprotected.test protected.test.evil.test ordinary.test selected.test\n::1 localhost\n' > "$work/hosts"
cp -r "$root/extension/." "$work/test-extension/"
cp "$root/tests/"{qa-control.js,qa-page.html,qa-page.js} "$work/test-extension/"
python3 - "$work" <<'PY'
import sys,json,wave,math,struct
from pathlib import Path
w=Path(sys.argv[1]);p=w/'test-extension/manifest.json'
m=json.loads(p.read_bytes());m['background']['scripts'].append('qa-control.js');p.write_text(json.dumps(m))
(w/'site/index.html').write_text('<!doctype html><title>Synthetic fixture</title><p>No user data</p>')
(w/'site/audio.html').write_text('<!doctype html><title>Synthetic audible fixture</title><audio autoplay loop src="/tone.wav"></audio>')
with wave.open(str(w/'site/tone.wav'),'wb') as f:
    f.setparams((1,2,16000,0,'NONE','not compressed'))
    f.writeframes(b''.join(struct.pack('<h', int(1800*math.sin(2*math.pi*220*i/16000))) for i in range(16000)))
PY
cat > "$work/profile/user.js" <<'PREFS'
user_pref("marionette.port", 2828);
user_pref("browser.startup.homepage_override.mstone", "ignore");
user_pref("browser.startup.homepage", "about:blank");
user_pref("browser.startup.page", 0);
user_pref("browser.aboutwelcome.enabled", false);
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("network.captive-portal-service.enabled", false);
user_pref("app.update.enabled", false);
user_pref("toolkit.telemetry.reportingpolicy.firstRun", false);
user_pref("browser.tabs.unloadOnLowMemory", false);
user_pref("media.autoplay.default", 0);
user_pref("media.block-autoplay-until-in-foreground", false);
user_pref("media.autoplay.blocking_policy", 0);
user_pref("intl.locale.requested", "en-US");
user_pref("dom.min_background_timeout_value", 100);
user_pref("network.trr.mode", 5);
user_pref("network.proxy.type", 0);
user_pref("network.dns.disableIPv6", true);
user_pref("network.dns.localDomains", "protected.test,sub.protected.test,badprotected.test,protected.test.evil.test,ordinary.test,selected.test");
PREFS
bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev --tmpfs /tmp \
 --bind "$work" /tmp/qa --ro-bind "$root" /tmp/qa/project --ro-bind "$work/hosts" /etc/hosts --tmpfs "$HOME" \
 --setenv HOME /tmp/qa/home --setenv XDG_CONFIG_HOME /tmp/qa/config --setenv XDG_STATE_HOME /tmp/qa/state \
 --setenv XDG_DATA_HOME /tmp/qa/data --setenv XDG_CACHE_HOME /tmp/qa/cache --setenv XDG_RUNTIME_DIR /tmp/qa/run \
 --unsetenv WAYLAND_DISPLAY --unsetenv DISPLAY --unsetenv DBUS_SESSION_BUS_ADDRESS --unsetenv PULSE_SERVER \
 --setenv MOZ_HEADLESS 1 --setenv MOZ_REMOTE_ALLOW_SYSTEM_ACCESS 1 \
 -- bash -c '
 set -e
 dbus-run-session -- bash -c '\''
  set -e
  pipewire >/tmp/qa/pipewire.log 2>&1 & pw=$!
  wireplumber >/tmp/qa/wireplumber.log 2>&1 & wp=$!
  pipewire-pulse >/tmp/qa/pulse.log 2>&1 & pp=$!
  for i in $(seq 1 50);do pactl info >/dev/null 2>&1 && break; sleep .1;done
  pactl load-module module-null-sink sink_name=qa-tab-sleep-null sink_properties=device.description=QA >/tmp/qa/sink.log
  for i in $(seq 1 50);do pactl list short sinks | grep -q qa-tab-sleep-null && break; sleep .1;done
  pactl list short sinks >/tmp/qa/sinks.log
  pactl set-default-sink qa-tab-sleep-null || true
  python3 -m http.server 8888 --bind 127.0.0.1 --directory /tmp/qa/site >/tmp/qa/http.log 2>&1 & hp=$!
  firefox --headless --no-remote --profile /tmp/qa/profile --marionette --remote-allow-system-access about:blank >/tmp/qa/firefox.log 2>&1 & ff=$!
  trap "kill $ff $hp $pw $wp $pp 2>/dev/null || true" EXIT
  python3 /tmp/qa/project/tests/qa.py > /tmp/qa/test.log 2>&1 || { cat /tmp/qa/test.log; tail -50 /tmp/qa/firefox.log; tail -25 /tmp/qa/pulse.log; exit 1; }
  cat /tmp/qa/test.log
 '\''
 '
cp "$work/native-result.txt" "$root/native-result.txt"
