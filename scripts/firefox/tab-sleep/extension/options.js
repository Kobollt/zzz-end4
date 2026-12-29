"use strict";
const msg = (key, substitutions) => browser.i18n.getMessage(key, substitutions);
document.documentElement.lang = browser.i18n.getUILanguage();
document.title = msg("extensionName");
document.querySelectorAll("[data-i18n]").forEach(node => { node.textContent = msg(node.dataset.i18n); });
const enabled = document.getElementById("enabled"), delay = document.getElementById("delay");
const pause = document.getElementById("pause"), status = document.getElementById("status");
const protection = document.getElementById("protection"), error = document.getElementById("error");
let current = null, busy = false, refreshPending = false;
const send = (type, extra = {}) => browser.runtime.sendMessage({namespace:"zzz-tab-sleep", type, ...extra});
function render(state) {
  current = state;
  const s = state.settings;
  enabled.checked = s.enabled;
  delay.value = String(s.delayMinutes);
  const paused = s.enabled && s.pausedUntil > Date.now();
  status.dataset.state = !s.enabled ? "disabled" : paused ? "paused" : "running";
  status.textContent = !s.enabled ? msg("statusOff") : paused
    ? msg("statusPaused", new Intl.DateTimeFormat(undefined,{hour:"2-digit",minute:"2-digit"}).format(s.pausedUntil))
    : msg("statusOn", String(s.delayMinutes));
  pause.textContent = msg(paused ? "resume" : "pause");
  protection.textContent = msg("protectionCount", String(state.protectedCount));
}
function unlock() {
  enabled.disabled = delay.disabled = busy || !current;
  pause.disabled = busy || !current || !current.settings.enabled;
}
async function request(type, extra) {
  if (busy) return;
  busy = true; error.hidden = true; unlock();
  try { render(await send(type,extra)); }
  catch {
    if (current) render(current);
    status.textContent = msg("loadError");
    error.textContent = msg("retryError"); error.hidden = false;
  } finally { busy = false; unlock(); if (refreshPending) { refreshPending=false; request("state"); } }
}
enabled.addEventListener("change", () => request("settings",{enabled:enabled.checked, delayMinutes:Number(delay.value)}));
delay.addEventListener("change", () => request("settings",{enabled:enabled.checked, delayMinutes:Number(delay.value)}));
pause.addEventListener("click", () => request(current?.settings.pausedUntil > Date.now() ? "resume" : "pause"));
function updateIfIdle() {
  if (busy) refreshPending = true; else request("state");
}
window.addEventListener("focus", updateIfIdle);
browser.storage.onChanged.addListener((changes, area) => {
  // Reflect changes from another options page or a tab's protection menu.
  if (area === "local" && changes.sleepSettings) updateIfIdle();
  else if (area === "session" && changes.sleepSession) {
    const {oldValue, newValue} = changes.sleepSession;
    if ((oldValue?.protectedIds?.length || 0) !== (newValue?.protectedIds?.length || 0)) updateIfIdle();
  }
});
request("state");
