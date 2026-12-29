"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const P = require("../extension/core.js");
const clone = v => structuredClone(v);
function fixture({initial = undefined, sessionState = undefined} = {}) {
  let time = 1_800_000_000_000;
  const tabs = new Map(), calls = [], alarms = new Map(), errors = [];
  let beforeGet = null, beforeQuery = null, failNextDiscard = false;
  const store = init => {
    let v = clone(init || {});
    return {
      get: async key => ({[key]: clone(v[key])}),
      set: async next => { Object.assign(v, clone(next)); },
      dump: () => clone(v)
    };
  };
  const api = {
    storage: {local: store({[P.SETTINGS]:initial}), session: store({[P.SESSION]:sessionState})},
    alarms: {get: async id => clone(alarms.get(id)), clear: async id => alarms.delete(id),
      create: (id, opts) => alarms.set(id, {scheduledTime: opts.when || time + opts.delayInMinutes * P.MINUTE, ...opts})},
    tabs: {
      query: async query => { assert.equal(query.windowType,"normal"); if (beforeQuery) await beforeQuery(); return [...tabs.values()].map(clone); },
      get: async id => { if (beforeGet) await beforeGet(id); if (!tabs.has(id)) throw Error("closed"); return clone(tabs.get(id)); },
      discard: async id => {
        calls.push(id);
        if (failNextDiscard) { failNextDiscard = false; throw Error("refused"); }
        if (!tabs.get(id).active) tabs.get(id).discarded=true;
      }
    }
  };
  let engine = P.createEngine(api,{now:()=>time,reportError:()=>errors.push("error")});
  function add(id, props={}) {
    const t = {id,windowId:1,incognito:false,active:false,pinned:false,discarded:false,
      audible:false,autoDiscardable:true,status:"complete",highlighted:false,hidden:false,
      lastAccessed:time-200*P.MINUTE,...props};
    tabs.set(id,t);return t;
  }
  return {
    api,tabs,calls,alarms,errors,add,
    get engine(){return engine;},
    advance: mins=>{time+=mins*P.MINUTE;},
    now:()=>time, setBeforeGet:f=>{beforeGet=f;},setBeforeQuery:f=>{beforeQuery=f;},
    fail:()=>{failNextDiscard=true;},
    restart:()=>{engine=P.createEngine(api,{now:()=>time,reportError:()=>errors.push("error")});return engine;},
    settings: (enabled,delayMinutes=20)=>engine.apply({type:"settings",enabled,delayMinutes}),
  };
}
test("disabled by default, no alarm or scan discard even with old tabs", async()=>{
  const f=fixture();f.add(1);
  assert.deepEqual((await f.engine.current()).settings,P.DEFAULTS);
  f.advance(60);await f.engine.scan();assert.deepEqual(f.calls,[]);assert.equal(f.alarms.size,0);
});
test("enable waits full 20 minutes, native lastAccessed and entry remain",async()=>{
  const f=fixture();f.add(1);const recent=f.add(2);
  await f.settings(true); f.advance(19.99); await f.engine.scan();assert.deepEqual(f.calls,[]);
  recent.lastAccessed=f.now();f.advance(.01);await f.engine.scan();assert.deepEqual(f.calls,[1]);
  assert.equal(f.tabs.size,2);assert.equal(f.tabs.get(1).discarded,true);
  f.advance(20);await f.engine.scan();assert.deepEqual(f.calls,[1,2]);
});
test("protected categories including active in another window and unknown metadata",async()=>{
  const f=fixture();
  const states=[{active:true},{windowId:2,active:true},{pinned:true},{audible:true},
    {mutedInfo:{muted:true}},{status:"loading"},{incognito:true},{autoDiscardable:false},
    {hidden:true},{attention:true},{highlighted:true},{discarded:true},{splitViewId:12},
    {status:undefined},{audible:undefined},{autoDiscardable:undefined},{lastAccessed:undefined}];
  states.forEach((state,i)=>f.add(i+1,state)); f.add(30);
  await f.settings(true,10);f.advance(10);await f.engine.scan();assert.deepEqual(f.calls,[30]);
});
test("manual protection and unprotection resets countdown; session-only IDs",async()=>{
  const f=fixture();f.add(1);f.add(2);await f.settings(true,10);
  await f.engine.protect(1,true);f.advance(10);await f.engine.scan();assert.deepEqual(f.calls,[2]);
  assert.equal((await f.engine.context(f.tabs.get(1))).checked,true);
  await f.engine.protect(1,false);await f.engine.scan();assert.deepEqual(f.calls,[2]);
  f.advance(10);await f.engine.scan();assert.deepEqual(f.calls,[2,1]);
  await f.engine.remove(1);assert.equal((await f.engine.current()).protectedCount,0);
  assert.equal(f.api.storage.local.dump()[P.SESSION],undefined);
});
test("changing timer, pause, resume, disable reset observations and alarm",async()=>{
  const f=fixture();f.add(1);await f.settings(true,20);f.advance(19);await f.settings(true,10);
  await f.engine.scan();assert.deepEqual(f.calls,[]);
  await f.engine.apply({type:"pause"});f.advance(10);await f.engine.scan();assert.deepEqual(f.calls,[]);
  assert.equal(f.alarms.get(P.ALARM).periodInMinutes,undefined);
  await f.engine.apply({type:"resume"});f.advance(9.9);await f.engine.scan();assert.deepEqual(f.calls,[]);
  await f.settings(false);assert.equal(f.alarms.size,0);f.advance(20);await f.engine.scan();assert.deepEqual(f.calls,[]);
});
test("pause expires conservatively; no immediate burst",async()=>{
  const f=fixture();f.add(1);await f.settings(true,10);await f.engine.apply({type:"pause"});
  f.advance(40);await f.engine.scan();assert.deepEqual(f.calls,[]);assert.equal(f.alarms.get(P.ALARM).periodInMinutes,1);
  f.advance(10);await f.engine.scan();assert.deepEqual(f.calls,[1]);
});
test("event-page wake keeps session protection/observations; new browser session starts over",async()=>{
  const f=fixture();f.add(1);f.add(2);await f.settings(true,10);await f.engine.protect(2,true);
  f.advance(5);f.restart();await f.engine.current();f.advance(5);await f.engine.scan();assert.deepEqual(f.calls,[1]);
  assert.equal((await f.engine.context(f.tabs.get(2))).checked,true);
  const x=fixture({initial:f.api.storage.local.dump()[P.SETTINGS]});x.add(1);await x.engine.current();
  await x.engine.scan();assert.deepEqual(x.calls,[]);f.advance(10);
});
test("recent navigation or activity invalidates eligibility",async()=>{
  const f=fixture();const t=f.add(1);await f.settings(true,10);f.advance(9);
  t.status="loading";await f.engine.tabChanged([1]);t.status="complete";await f.engine.tabChanged([1]);
  f.advance(1);await f.engine.scan();assert.deepEqual(f.calls,[]);
  f.advance(10);await f.engine.scan();assert.deepEqual(f.calls,[1]);
  t.discarded=false;t.lastAccessed=f.now();await f.engine.tabChanged([1]);await f.engine.scan();
  assert.deepEqual(f.calls,[1]);f.advance(10);await f.engine.scan();assert.deepEqual(f.calls,[1,1]);
});
test("fresh native guard even when last query stale",async()=>{
  const f=fixture();f.add(1);f.add(2);await f.settings(true,10);f.advance(10);
  f.setBeforeGet(id=>{if(id===1)f.tabs.get(1).audible=true;});
  await f.engine.scan();assert.deepEqual(f.calls,[2]);
});
test("event during in-flight read cancels that candidate, not other tabs",async()=>{
  const f=fixture();f.add(1);f.add(2);await f.settings(true,10);f.advance(10);
  f.setBeforeGet(id=>{if(id===1){f.engine.tabChanged([1]);f.tabs.get(1).active=true;}});
  await f.engine.scan();assert.deepEqual(f.calls,[2]);
});
test("disable request during native read cancels scan before discard",async()=>{
  const f=fixture();f.add(1);await f.settings(true,10);f.advance(10);let disable;
  f.setBeforeGet(()=>{disable=f.settings(false);});await f.engine.scan();await disable;assert.deepEqual(f.calls,[]);
});
test("protect request during native read cancels candidate before discard",async()=>{
  const f=fixture();f.add(1);await f.settings(true,10);f.advance(10);let protect;
  f.setBeforeGet(()=>{f.setBeforeGet(null);protect=f.engine.protect(1,true);});await f.engine.scan();await protect;
  assert.deepEqual(f.calls,[]);
});
test("limit to four attempts and don't continually retry native refusal",async()=>{
  const f=fixture();for(let i=1;i<=8;i++)f.add(i);await f.settings(true,10);f.advance(10);
  f.fail();await f.engine.scan();assert.equal(f.calls.length,4);assert.equal(f.tabs.get(1).discarded,false);
  await f.engine.scan();assert.equal(f.calls.length,8);assert.equal(f.calls.filter(x=>x===1).length,1);
});
test("invalid settings rejected, no alarming path; new request still works",async()=>{
  const f=fixture();await assert.rejects(()=>f.settings(true,1));assert.equal(f.alarms.size,0);await f.settings(true,10);
  assert.equal(f.alarms.size,1);assert.equal((await f.engine.current()).settings.delayMinutes,10);
});
test("only minimal permissions, no scripts/hosts, default settings opt-in",()=>{
  const fs=require("node:fs"), manifest=require("../extension/manifest.json");
  assert.deepEqual(manifest.permissions,["alarms","storage","menus"]);
  assert.equal(manifest.incognito,"not_allowed");
  assert.equal(manifest.host_permissions,undefined);
  assert.equal(manifest.content_scripts,undefined);
  for(const path of ["core.js","background.js","options.js"]){
    const src=fs.readFileSync(require("node:path").join(__dirname,"../extension",path),"utf8");
    assert.doesNotMatch(src,/\bfetch\s*\(|XMLHttpRequest|navigator\.sendBeacon|\.tabs\.remove\s*\(/);
  }
});
