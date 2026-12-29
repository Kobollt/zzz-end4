"use strict";
// Register listeners synchronously so Firefox's event page can be unloaded.
const engine = TabSleep.createEngine(browser, {reportError: () => console.warn("Tab Sleep: operation deferred")});
const safe = promise => promise.catch(() => console.warn("Tab Sleep: operation skipped"));
const menu = TabSleep.MENU;
browser.runtime.onInstalled.addListener(() => safe((async () => {
  await browser.menus.removeAll();
  browser.menus.create({id: menu, type: "checkbox", contexts: ["tab"],
    title: browser.i18n.getMessage("keepAwake")});
  await engine.current();
})()));
browser.runtime.onStartup.addListener(() => safe(engine.current()));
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
    await browser.menus.update(menu, state);
    await browser.menus.refresh();
  })());
});
browser.menus.onClicked.addListener((info, tab) => {
  if (info.menuItemId === menu && tab?.incognito === false) safe(engine.protect(tab.id, info.checked));
});
browser.action.onClicked.addListener(() => safe(browser.runtime.openOptionsPage()));
browser.runtime.onMessage.addListener((message, sender) => {
  if (sender.id !== browser.runtime.id || !sender.url?.startsWith(browser.runtime.getURL("")) ||
      !message || message.namespace !== "zzz-tab-sleep") return undefined;
  if (message.type === "state") return engine.current();
  if (["settings", "pause", "resume"].includes(message.type)) return engine.apply(message);
  return undefined;
});
