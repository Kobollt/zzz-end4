"use strict";
// Register listeners synchronously so Firefox's event page can be unloaded.
const engine = TabSleep.createEngine(browser, {reportError: () => console.warn("Tab Sleep: operation deferred")});
const safe = promise => promise.catch(() => console.warn("Tab Sleep: operation skipped"));
const menu = TabSleep.MENU, siteMenu = TabSleep.SITE_MENU;
browser.runtime.onInstalled.addListener(() => safe((async () => {
  await browser.menus.removeAll();
  browser.menus.create({id: menu, type: "checkbox", contexts: ["tab"],
    title: browser.i18n.getMessage("keepAwake")});
  browser.menus.create({id: siteMenu, contexts: ["tab"],
    title: browser.i18n.getMessage("siteMenuConfigure")});
  await engine.current();
})()));
browser.runtime.onStartup.addListener(() => safe(engine.current()));
browser.permissions.onAdded.addListener(change => {
  if (change.permissions?.includes("tabs")) safe(engine.permissionChanged());
});
browser.permissions.onRemoved.addListener(change => {
  if (change.permissions?.includes("tabs")) safe(engine.permissionChanged());
});
browser.alarms.onAlarm.addListener(alarm => {
  if (alarm.name === TabSleep.ALARM) safe(engine.scan());
});
browser.tabs.onActivated.addListener(info => safe(engine.tabChanged([info.tabId, info.previousTabId])));
browser.tabs.onHighlighted.addListener(info => safe(engine.tabChanged(info.tabIds)));
browser.tabs.onUpdated.addListener((id, change) => {
  if (Object.keys(change).some(key => TabSleep.fields.has(key))) safe(engine.tabChanged([id]));
});
browser.tabs.onRemoved.addListener(id => safe(engine.remove(id)));
browser.tabs.onDetached.addListener(id => safe(engine.tabChanged([id])));
browser.tabs.onAttached.addListener(id => safe(engine.tabChanged([id])));
browser.tabs.onReplaced.addListener((added, removed) => { safe(engine.remove(removed)); safe(engine.tabChanged([added])); });
browser.menus.onShown.addListener((info, tab) => {
  if (!info.contexts.includes("tab")) return;
  safe((async () => {
    const state = await engine.context(tab);
    await browser.menus.update(menu, {visible: state.visible, checked: state.checked});
    await browser.menus.update(siteMenu, {visible: state.siteVisible, enabled: !state.siteCovered,
      title: browser.i18n.getMessage(!state.domainAccess ? "siteMenuConfigure" :
        state.siteCovered ? "siteMenuProtected" : "siteMenuProtect")});
    await browser.menus.refresh();
  })());
});
browser.menus.onClicked.addListener((info, tab) => {
  if (info.menuItemId === menu && tab?.incognito === false) safe(engine.protect(tab.id, info.checked));
  if (info.menuItemId === siteMenu && tab?.incognito === false) {
    // No implicit permission prompts or guessed site names. If access hasn't
    // been explicitly granted, take the user to the explanatory settings.
    safe((async () => {
      const state = await engine.current();
      const host = state.domainAccess && TabSleep.domainFromURL(tab.url);
      if (host) await engine.protectSite(tab.id, host);
      else await browser.runtime.openOptionsPage();
    })());
  }
});
browser.action.onClicked.addListener(() => safe(browser.runtime.openOptionsPage()));
browser.runtime.onMessage.addListener((message, sender) => {
  if (sender.id !== browser.runtime.id || !sender.url?.startsWith(browser.runtime.getURL("")) ||
      !message || message.namespace !== "zzz-tab-sleep") return undefined;
  if (message.type === "state") return engine.current();
  if (message.type === "open-domains") return engine.openDomains();
  if (["settings", "pause", "resume", "domain-add", "domain-remove"].includes(message.type)) return engine.apply(message);
  return undefined;
});
