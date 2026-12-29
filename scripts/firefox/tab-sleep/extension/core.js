"use strict";
(() => {
  const MINUTE = 60_000;
  const DELAYS = [10, 20, 30, 60];
  const ALARM = "zzz-tab-sleep";
  const MENU = "zzz-tab-sleep-protect";
  const MAX_PER_SCAN = 4;
  const SETTINGS = "sleepSettings";
  const SESSION = "sleepSession";
  const DEFAULTS = Object.freeze({enabled: false, delayMinutes: 20, pausedUntil: 0});
  const fields = new Set(["status", "audible", "mutedInfo", "pinned", "attention",
    "discarded", "autoDiscardable", "hidden", "highlighted", "splitViewId"]);
  const safeId = id => Number.isInteger(id) && id >= 0;
  const validTime = n => Number.isFinite(n) && n >= 0;
  function normalizeSettings(value) {
    return {
      enabled: value?.enabled === true,
      delayMinutes: DELAYS.includes(value?.delayMinutes) ? value.delayMinutes : DEFAULTS.delayMinutes,
      pausedUntil: validTime(value?.pausedUntil) ? value.pausedUntil : 0
    };
  }
  function normalizeSession(value, now) {
    const seen = new Map(), protectedIds = new Set();
    if (value && Array.isArray(value.seen)) {
      for (const pair of value.seen) {
        if (Array.isArray(pair) && safeId(pair[0]) && validTime(pair[1]) && pair[1] <= now) seen.set(pair[0], pair[1]);
      }
    }
    if (value && Array.isArray(value.protectedIds)) {
      for (const id of value.protectedIds) if (safeId(id)) protectedIds.add(id);
    }
    return {seen, protectedIds};
  }
  // API exposes tab lifecycle and audio state; not URLs, page text or forms.
  // Fail closed on unknown essential lifecycle state.
  function eligible(tab, protectedIds, now) {
    return !!tab && safeId(tab.id) &&
      tab.incognito === false && tab.active === false && tab.pinned === false &&
      tab.discarded === false && tab.audible === false && tab.autoDiscardable === true &&
      tab.status === "complete" && !tab.highlighted && !tab.hidden && !tab.attention &&
      !tab.mutedInfo?.muted && (tab.splitViewId === undefined || tab.splitViewId === -1) &&
      !protectedIds.has(tab.id) && validTime(tab.lastAccessed) && tab.lastAccessed <= now;
  }
  function due(tab, seen, delayMinutes, now) {
    const since = seen.get(tab.id);
    return validTime(since) && now - Math.max(since, tab.lastAccessed) >= delayMinutes * MINUTE;
  }
  function createEngine(api, {now = () => Date.now(), reportError = () => {}} = {}) {
    let ready = false, settings = {...DEFAULTS}, session = normalizeSession(null, now());
    let chain = Promise.resolve(), revision = 0;
    const tabRevisions = new Map();
    let lastSleepCount = 0;
    const invalidate = () => { revision++; };
    const tabVersion = id => tabRevisions.get(id) || 0;
    const invalidateTabs = ids => { for (const id of ids) if (safeId(id)) tabRevisions.set(id, tabVersion(id) + 1); };
    const persist = () => api.storage.session.set({[SESSION]: {
      seen: [...session.seen], protectedIds: [...session.protectedIds]
    }});
    const saveSettings = async next => {
      await api.storage.local.set({[SETTINGS]: next});
      settings = next;
    };
    const isRunning = () => settings.enabled && !settings.pausedUntil;
    // Alarms are neither polling timers nor persistent across browser restarts.
    // Reconcile on startup/wake, and remove entirely while disabled.
    async function schedule() {
      const current = await api.alarms.get(ALARM);
      if (!settings.enabled) {
        if (current) await api.alarms.clear(ALARM);
      } else if (settings.pausedUntil > 0) {
        if (!current || current.periodInMinutes || current.scheduledTime !== settings.pausedUntil) {
          if (current) await api.alarms.clear(ALARM);
          api.alarms.create(ALARM, {when: settings.pausedUntil});
        }
      } else if (!current || current.periodInMinutes !== 1) {
        if (current) await api.alarms.clear(ALARM);
        api.alarms.create(ALARM, {delayInMinutes: 1, periodInMinutes: 1});
      }
    }
    async function expirePause() {
      if (settings.pausedUntil && settings.pausedUntil <= now()) {
        await saveSettings({...settings, pausedUntil: 0});
        session.seen.clear();
        await persist();
      }
    }
    async function init() {
      if (ready) return;
      const [saved, savedSession] = await Promise.all([
        api.storage.local.get(SETTINGS), api.storage.session.get(SESSION)
      ]);
      settings = normalizeSettings(saved[SETTINGS]);
      session = normalizeSession(savedSession[SESSION], now());
      if (!settings.enabled) session.seen.clear();
      await expirePause();
      await schedule();
      ready = true;
    }
    function queue(work) {
      const run = chain.then(async () => { await init(); return work(); });
      // One failure cannot poison the next user action. No browsing metadata is logged.
      chain = run.catch(() => reportError());
      return run;
    }
    function snapshot() {
      return {settings: {...settings}, protectedCount: session.protectedIds.size,
        observedCount: session.seen.size, lastSleepCount};
    }
    function forget(ids) {
      return queue(async () => {
        let changed = false;
        for (const id of ids) changed = session.seen.delete(id) || changed;
        if (changed) await persist();
      });
    }
    async function observe(allowDiscard) {
      await expirePause();
      await schedule();
      if (!isRunning()) return snapshot();
      const observedRevision = revision;
      const observedTabVersions = new Map(tabRevisions);
      const unchanged = id => tabVersion(id) === (observedTabVersions.get(id) || 0);
      const tabs = await api.tabs.query({windowType: "normal"});
      if (revision !== observedRevision) return snapshot();
      const time = now(), present = new Set();
      for (const tab of tabs) {
        present.add(tab.id);
        if (!unchanged(tab.id) || !eligible(tab, session.protectedIds, time)) {
          session.seen.delete(tab.id);
        } else if (!session.seen.has(tab.id) || session.seen.get(tab.id) > time) {
          session.seen.set(tab.id, time);
        }
      }
      for (const id of session.seen.keys()) if (!present.has(id)) session.seen.delete(id);
      // Private windows aren't accessible. Closed or moved-out-of-normal-window
      // protections are dropped on close; never infer or persist identities.
      await persist();
      if (!allowDiscard || !isRunning() || revision !== observedRevision) return snapshot();
      const candidates = tabs.filter(t => unchanged(t.id) && eligible(t, session.protectedIds, time) &&
        due(t, session.seen, settings.delayMinutes, time));
      candidates.sort((a, b) =>
        Math.max(session.seen.get(a.id), a.lastAccessed) -
        Math.max(session.seen.get(b.id), b.lastAccessed));
      lastSleepCount = 0;
      let attempts = 0;
      for (const tab of candidates) {
        if (attempts >= MAX_PER_SCAN || revision !== observedRevision || !isRunning()) break;
        if (!unchanged(tab.id)) { session.seen.delete(tab.id); continue; }
        try {
          const fresh = await api.tabs.get(tab.id), currentTime = now();
          // Recheck the latest native state immediately before the discard.
          if (revision !== observedRevision || !isRunning()) break;
          if (!unchanged(tab.id) || !eligible(fresh, session.protectedIds, currentTime) ||
              !due(fresh, session.seen, settings.delayMinutes, currentTime)) {
            session.seen.delete(tab.id);
            continue;
          }
          ++attempts;
          await api.tabs.discard(tab.id); // Does not close, hide or move a tab.
          // Count only native-confirmed sleeping tabs. A refused discard starts
          // a new observation interval rather than hammering the browser.
          const observed = await api.tabs.get(tab.id);
          if (observed.discarded === true) lastSleepCount++;
        } catch { /* closed, native refusal, or transient browser error */ }
        session.seen.delete(tab.id);
      }
      await persist();
      return snapshot();
    }
    function scan() { return queue(() => observe(true)); }
    function apply(change) {
      invalidate(); // Stop a scan already awaiting a native tab read.
      return queue(async () => {
        await expirePause();
        let next = {...settings};
        if (change.type === "settings") {
          if (typeof change.enabled !== "boolean" || !DELAYS.includes(change.delayMinutes)) throw Error("Invalid settings");
          if (next.enabled !== change.enabled || next.delayMinutes !== change.delayMinutes) {
            if (next.enabled !== change.enabled) next.pausedUntil = 0;
            next.enabled = change.enabled;
            next.delayMinutes = change.delayMinutes;
          }
        } else if (change.type === "pause" && next.enabled) {
          next.pausedUntil = now() + 30 * MINUTE;
        } else if (change.type === "resume") {
          next.pausedUntil = 0;
        } else if (change.type !== "pause") throw Error("Invalid action");
        if (next.enabled !== settings.enabled || next.delayMinutes !== settings.delayMinutes ||
            next.pausedUntil !== settings.pausedUntil) {
          await saveSettings(next);
          session.seen.clear();
          lastSleepCount = 0;
          await persist();
          await schedule();
          if (isRunning()) await observe(false);
        }
        return snapshot();
      });
    }
    function protect(id, checked) {
      invalidateTabs([id]);
      return queue(async () => {
        if (!safeId(id) || typeof checked !== "boolean") throw Error("Invalid tab");
        const tab = await api.tabs.get(id);
        if (tab.incognito !== false) return snapshot();
        if (checked) session.protectedIds.add(id); else session.protectedIds.delete(id);
        session.seen.delete(id);
        await persist();
        return snapshot();
      });
    }
    function remove(id) {
      invalidateTabs([id]);
      return queue(async () => {
        const wasSeen = session.seen.delete(id);
        const wasProtected = session.protectedIds.delete(id);
        tabRevisions.delete(id);
        if (wasSeen || wasProtected) await persist();
      });
    }
    function tabChanged(ids) {
      if (ready && !isRunning()) return Promise.resolve();
      invalidateTabs(ids);
      return forget(ids.filter(safeId));
    }
    function current() {
      return queue(async () => { await expirePause(); await schedule(); return snapshot(); });
    }
    function context(tab) {
      return queue(() => ({visible: !!tab && tab.incognito === false && safeId(tab.id),
        checked: session.protectedIds.has(tab?.id)}));
    }
    return {scan, apply, protect, remove, tabChanged, current, context};
  }
  const exported = {MINUTE, DELAYS, ALARM, MENU, MAX_PER_SCAN, SETTINGS, SESSION,
    DEFAULTS, fields, normalizeSettings, normalizeSession, eligible, due, createEngine};
  if (typeof module !== "undefined" && module.exports) module.exports = exported;
  else globalThis.TabSleep = exported;
})();
