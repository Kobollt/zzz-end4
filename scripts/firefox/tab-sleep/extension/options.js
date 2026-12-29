"use strict";
const msg = (key, substitutions) => browser.i18n.getMessage(key, substitutions);
document.documentElement.lang = browser.i18n.getUILanguage();
document.title = msg("extensionName");
document.querySelectorAll("[data-i18n]").forEach(node => { node.textContent = msg(node.dataset.i18n); });
const enabled = document.getElementById("enabled"), delay = document.getElementById("delay");
const pause = document.getElementById("pause"), status = document.getElementById("status");
const protection = document.getElementById("protection"), error = document.getElementById("error");
const domainAccess = document.getElementById("domain-access"), domainAccessStatus = document.getElementById("domain-access-status");
const domainInput = document.getElementById("domain-input"), domainForm = document.getElementById("domain-form");
const domainAdd = document.getElementById("domain-add"), domainList = document.getElementById("domain-list");
const domainEmpty = document.getElementById("domain-empty"), domainError = document.getElementById("domain-error");
const openDomainRow = document.getElementById("open-domain-row"), openDomain = document.getElementById("open-domain");
const openDomainAdd = document.getElementById("open-domain-add");
const DOMAIN_PERMISSION = {permissions: ["tabs"]};
let lastDomains = null, openRevision = 0;
let current = null, busy = false, refreshPending = false;
const send = (type, extra = {}) => browser.runtime.sendMessage({namespace:"zzz-tab-sleep", type, ...extra});
function render(state) {
  current = state;
  const s = state.settings;
  enabled.checked = s.enabled;
  delay.value = String(s.delayMinutes);
  const paused = s.enabled && s.pausedUntil > Date.now();
  status.dataset.state = !s.enabled ? "disabled" : state.domainBlocked ? "blocked" : paused ? "paused" : "running";
  status.textContent = !s.enabled ? msg("statusOff") : state.domainBlocked ? msg("domainBlocked") : paused
    ? msg("statusPaused", new Intl.DateTimeFormat(undefined,{hour:"2-digit",minute:"2-digit"}).format(s.pausedUntil))
    : msg("statusOn", String(s.delayMinutes));
  pause.textContent = msg(paused ? "resume" : "pause");
  protection.textContent = msg("protectionCount", String(state.protectedCount));
  domainAccess.textContent = msg(state.domainAccess ? "domainRevoke" : "domainGrant");
  domainAccessStatus.textContent = msg(state.domainAccess ? "domainAccessOn" : "domainAccessOff");
  openDomainRow.hidden = !state.domainAccess;
  if (!state.domainAccess) {
    ++openRevision; openDomain.replaceChildren();
  } else refreshOpenDomains();
  const domains = s.domains || [];
  const fingerprint = domains.join(",");
  if (fingerprint !== lastDomains) {
    lastDomains = fingerprint;
    domainList.replaceChildren();
    for (const host of domains) {
      const item = document.createElement("li"), label = document.createElement("span"), button = document.createElement("button");
      label.textContent = host;
      button.type = "button";
      button.textContent = msg("domainRemove");
      button.setAttribute("aria-label", msg("domainRemoveLabel", host));
      button.dataset.domain = host;
      button.addEventListener("click", async () => {
        if (await request("domain-remove", {input: host})) domainInput.focus();
      });
      item.append(label,button); domainList.append(item);
    }
    domainEmpty.hidden = domains.length > 0;
  }
}
function unlock() {
  enabled.disabled = delay.disabled = busy || !current;
  pause.disabled = busy || !current || !current.settings.enabled;
  domainAccess.disabled = domainInput.disabled = domainAdd.disabled = busy || !current;
  for (const button of domainList.querySelectorAll("button")) button.disabled = busy || !current;
  openDomain.disabled = busy || !current?.domainAccess;
  openDomainAdd.disabled = busy || !current?.domainAccess || !openDomain.value;
}
async function refreshOpenDomains() {
  const requestId = ++openRevision;
  const previous = openDomain.value;
  try {
    const hosts = await send("open-domains");
    if (requestId !== openRevision || !current?.domainAccess) return;
    openDomain.replaceChildren();
    const placeholder = document.createElement("option");
    placeholder.value = ""; placeholder.textContent = msg(hosts.length ? "openDomainChoose" : "openDomainNone");
    openDomain.append(placeholder);
    for (const host of hosts) {
      const item = document.createElement("option"); item.value = host; item.textContent = host; openDomain.append(item);
    }
    if (hosts.includes(previous)) openDomain.value = previous;
    unlock();
  } catch { if (requestId === openRevision) { openDomain.replaceChildren(); unlock(); } }
}
async function request(type, extra) {
  if (busy) return false;
  busy = true; error.hidden = true;
  if (type.startsWith("domain-")) domainError.hidden = true;
  unlock();
  try {
    const state = await send(type,extra);
    render(state);
    if (state.domainError) {
      domainError.textContent = msg(state.domainError === "limit" ? "domainLimit" : "domainInvalid");
      domainError.hidden = false;
      return false;
    }
    return true;
  }
  catch {
    if (current) render(current);
    status.textContent = msg("loadError");
    error.textContent = msg("retryError"); error.hidden = false;
    return false;
  } finally { busy = false; unlock(); if (refreshPending) { refreshPending=false; request("state"); } }
}
enabled.addEventListener("change", () => request("settings",{enabled:enabled.checked, delayMinutes:Number(delay.value)}));
delay.addEventListener("change", () => request("settings",{enabled:enabled.checked, delayMinutes:Number(delay.value)}));
pause.addEventListener("click", () => request(current?.settings.pausedUntil > Date.now() ? "resume" : "pause"));
openDomain.addEventListener("change", unlock);
openDomainAdd.addEventListener("click", async () => {
  if (openDomain.value && await request("domain-add", {input: openDomain.value})) openDomain.focus();
});
domainForm.addEventListener("submit", async event => {
  event.preventDefault();
  if (await request("domain-add", {input: domainInput.value})) { domainInput.value = ""; domainInput.focus(); }
});
domainAccess.addEventListener("click", async () => {
  // request() must be started by this actual user gesture, before any await.
  if (busy || !current) return;
  busy = true; domainError.hidden = true; unlock();
  try {
    const revoke = current.domainAccess;
    const granted = revoke
      ? await browser.permissions.remove(DOMAIN_PERMISSION)
      : await browser.permissions.request(DOMAIN_PERMISSION);
    render(await send("state"));
    if (!granted && !revoke) {
      domainError.textContent = msg("domainPermissionDeclined");
      domainError.hidden = false;
    }
  } catch {
    domainError.textContent = msg("domainPermissionFailed"); domainError.hidden = false;
    try { render(await send("state")); } catch {}
  } finally { busy = false; unlock(); if (refreshPending) { refreshPending=false; request("state"); } }
});
function updateIfIdle() {
  if (busy) refreshPending = true; else request("state");
}
window.addEventListener("focus", updateIfIdle);
browser.permissions.onAdded.addListener(updateIfIdle);
browser.permissions.onRemoved.addListener(updateIfIdle);
browser.storage.onChanged.addListener((changes, area) => {
  // Reflect changes from another options page or a tab's protection menu.
  if (area === "local" && changes.sleepSettings) updateIfIdle();
  else if (area === "session" && changes.sleepSession) {
    const {oldValue, newValue} = changes.sleepSession;
    if ((oldValue?.protectedIds?.length || 0) !== (newValue?.protectedIds?.length || 0)) updateIfIdle();
  }
});
request("state");
