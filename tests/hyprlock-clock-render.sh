#!/usr/bin/env bash
# Real stock Hyprlock presentation, with a private headless compositor and
# synthetic HOME/PAM. Never authenticate, inject passwords, or touch live state.
set -euo pipefail
repo=$(realpath "$(dirname "$0")/..")
: "${NIRI_TEST_BIN:?Set verified isolated Niri executable or wrapper}"
: "${QA_OUTPUT:?Set a local screenshot output directory}"
mkdir -p "$QA_OUTPUT"; QA_OUTPUT=$(realpath "$QA_OUTPUT")
root=$(mktemp -d /tmp/zzz-hyprlock-clock-qa.XXXXXXXX)
wp= np= locker=
cleanup(){
 for p in "$locker" "$np" "$wp"; do if [[ -n "$p" ]]; then kill "$p" 2>/dev/null || true; fi; done
 wait 2>/dev/null || true
 rm -rf -- "$root"
}
trap cleanup EXIT
ulimit -c 0
mkdir -m700 "$root/parent" "$root/home" "$root/pam" "$root/data" "$root/cache" "$root/repo"
mkdir -p "$root/home/.config/hypr/hyprlock" "$root/repo/scripts" "$root/repo/dotfiles/.config/hypr"
cp "$repo/scripts/hyprlock-clock.py" "$root/repo/scripts/"
cp "$repo/dotfiles/.config/hypr/hyprlock.in" "$root/repo/dotfiles/.config/hypr/"
cp "$repo/dotfiles/.config/hypr/hyprlock/colors.in" "$root/home/.config/hypr/hyprlock/colors.conf"
for file in check-capslock status; do printf '#!/bin/sh\nexit 0\n' > "$root/home/.config/hypr/hyprlock/$file.sh"; chmod 755 "$root/home/.config/hypr/hyprlock/$file.sh"; done
# Prompt-only fixture. pam_deny by itself never opens a conversation and
# stock Hyprlock retries immediately, so explicitly request a synthetic
# prompt then always reject (no keyboard input is ever sent).
cat > "$root/pam/fixture.c" <<'PAM_C'
#include <security/pam_ext.h>
#include <security/pam_modules.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
PAM_EXTERN int pam_sm_authenticate(pam_handle_t *p,int f,int n,const char **v){
  (void)f;(void)n;(void)v;
  if(access("/etc/pam.d/.zzz-clock-private",R_OK))return PAM_AUTH_ERR;
  char *result=NULL;
  pam_prompt(p,PAM_PROMPT_ECHO_OFF,&result,"Private fixture password:");
  if(result){explicit_bzero(result,strlen(result));free(result);}
  return PAM_AUTH_ERR;
}
PAM_EXTERN int pam_sm_setcred(pam_handle_t *p,int f,int n,const char **v){
  (void)p;(void)f;(void)n;(void)v;return PAM_SUCCESS;
}
PAM_C
cc -O2 -Wall -Wextra -Werror -fPIC -shared "$root/pam/fixture.c" -lpam -o "$root/pam/fixture.so"
touch "$root/pam/.zzz-clock-private"
printf 'auth required %s\naccount required pam_deny.so\n' "$root/pam/fixture.so" > "$root/pam/hyprlock"
printf 'root:x:0:0:root:/root:/bin/false\nqa-user:x:%s:%s:Demo User:%s:/bin/false\n' "$(id -u)" "$(id -g)" "$root/home" > "$root/passwd"
export HOME="$root/home" XDG_CONFIG_HOME="$root/home/.config" XDG_CACHE_HOME="$root/cache" XDG_DATA_HOME="$root/data"
unset DISPLAY WAYLAND_DISPLAY NIRI_SOCKET HYPRLAND_INSTANCE_SIGNATURE SWAYSOCK DBUS_SESSION_BUS_ADDRESS DBUS_SYSTEM_BUS_ADDRESS
export XDG_RUNTIME_DIR="$root/parent"
weston --backend=headless --renderer=gl --socket=qa-parent --width=1280 --height=960 --idle-time=0 --fake-seat --debug --no-config --log="$QA_OUTPUT/weston.log" & wp=$!
for ((i=0;i<80;i++)); do [[ -S "$XDG_RUNTIME_DIR/qa-parent" ]] && break; kill -0 "$wp"; sleep .1; done
[[ -S "$root/parent/qa-parent" ]]
cat > "$root/niri.kdl" <<'KDL'
layout { gaps 8; }
hotkey-overlay { skip-at-startup; }
gestures { hot-corners { off; }; }
screenshot-path null
KDL
for style in 0 1 2; do
  export XDG_RUNTIME_DIR="$root/run-$style"; mkdir -m700 "$XDG_RUNTIME_DIR"
  export WAYLAND_DISPLAY="$root/parent/qa-parent"
  "$NIRI_TEST_BIN" --config "$root/niri.kdl" > "$QA_OUTPUT/niri-$style.log" 2>&1 & np=$!
  for ((i=0;i<180;i++)); do display=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'wayland-*' -printf '%f\n' | head -1); [[ -n "$display" ]] && break; kill -0 "$np"; sleep .1; done
  export WAYLAND_DISPLAY="$display"
  [[ "$XDG_RUNTIME_DIR" == "$root/run-$style" && -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" && "$WAYLAND_DISPLAY" == wayland-* && "$WAYLAND_DISPLAY" != */* ]]
  python3 "$root/repo/scripts/hyprlock-clock.py" --preview-config "$root/repo/dotfiles/.config/hypr/hyprlock.in" --style "$style" --language C > "$root/home/.config/hypr/qa-$style.conf"
  chmod 600 "$root/home/.config/hypr/qa-$style.conf"
  bwrap --ro-bind / / --tmpfs /home --tmpfs /run/user --tmpfs /tmp --bind "$root" "$root" \
    --ro-bind "$root/pam" /etc/pam.d --ro-bind "$root/passwd" /etc/passwd \
    --dev /dev --proc /proc --unshare-net --new-session --die-with-parent --clearenv \
    --setenv PATH /usr/bin:/bin --setenv HOME "$HOME" --setenv XDG_CONFIG_HOME "$XDG_CONFIG_HOME" \
    --setenv XDG_RUNTIME_DIR "$XDG_RUNTIME_DIR" --setenv WAYLAND_DISPLAY "$WAYLAND_DISPLAY" \
    --setenv XDG_CACHE_HOME "$XDG_CACHE_HOME" --setenv XDG_DATA_HOME "$XDG_DATA_HOME" \
    --setenv USER qa-user --setenv LANG C.UTF-8 --setenv WAYLAND_DEBUG client \
    hyprlock --config "$root/home/.config/hypr/qa-$style.conf" --display "$WAYLAND_DISPLAY" > "$QA_OUTPUT/locker-$style.log" 2>&1 & locker=$!
  for ((i=0;i<150;i++)); do grep -Eq 'ext_session_lock_v1[^ ]*\.locked\(' "$QA_OUTPUT/locker-$style.log" && break; kill -0 "$locker" || { tail -30 "$QA_OUTPUT/locker-$style.log"; exit 1; }; sleep .1; done
  grep -Eq 'ext_session_lock_v1[^ ]*\.locked\(' "$QA_OUTPUT/locker-$style.log"
  # The legacy template already has four obsolete fields in its User label;
  # they are outside the clock block and deliberately preserved. No new parser
  # errors are allowed for any generated presentation.
  if grep 'config option <' "$QA_OUTPUT/locker-$style.log" | grep -Ev 'label:(outline_thickness|dots_size|dots_spacing|dots_center)>'; then exit 1; fi
  sleep 2; grim "$QA_OUTPUT/clock-$style.png"
  kill "$locker" 2>/dev/null || true; wait "$locker" 2>/dev/null || true; locker=
  kill "$np" 2>/dev/null || true; wait "$np" 2>/dev/null || true; np=
  echo "PASS isolated stock Hyprlock style=$style"
done
