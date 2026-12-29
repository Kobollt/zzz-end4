"use strict";
const out = document.getElementById("result"), lines = [];
const log = (label, value = "") => {
  lines.push(label+" "+(typeof value === "string" ? value : JSON.stringify(value)));
  out.textContent = "RUNNING\n"+lines.join("\n");
};
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
async function wait(fn,label,ms=12000){
  const limit=Date.now()+ms; let last;
  while(Date.now()<limit){
    try {last=await fn();if(last)return last;}catch(e){last=String(e);}
    await sleep(100);
  }
  throw Error("timeout: "+label+" "+JSON.stringify(last));
}
const check=(condition,label)=>{if(!condition)throw Error(label);log("PASS",label);};
const control=(op,extra={})=>browser.runtime.sendMessage({namespace:"zzz-tab-sleep-qa",op,...extra});
const get=id=>browser.tabs.get(id);
const newTab=(name,props={})=>browser.tabs.create({active:false,url:"http://127.0.0.1:8888/index.html?"+name,...props});
const state=()=>control("status");
async function run(){
  const qaTab=await browser.tabs.getCurrent(), firstWindow=qaTab.windowId;
  const frame=document.getElementById("opts");
  const opts=await wait(()=>{const d=frame.contentDocument;const t=d?.getElementById("enabled"); return t && !t.disabled && d.getElementById("status")?.textContent ? d:null;},"settings");
  const toggle=opts.getElementById("enabled"), delay=opts.getElementById("delay"), pause=opts.getElementById("pause");
  if(new URLSearchParams(location.search).has("upgrade")){
    check(toggle.checked&&delay.value==="30","signed v0.1 enabled/30min settings survived update");
    check((await state()).settings.domains.length===0,"v0.1 migration initializes empty domain list");
    check(!(await browser.permissions.contains({permissions:["tabs"]})),"upgrade grants no new access");
    toggle.click();await wait(async()=>!toggle.disabled&&!(await state()).settings.enabled,"reset enabled for baseline");
    delay.value="20";delay.dispatchEvent(new Event("change",{bubbles:true}));
    await wait(async()=>!delay.disabled&&(await state()).settings.delayMinutes===20,"reset timer for baseline");
  }
  check(!toggle.checked&&delay.value==="20","native options default off / 20 min");
  check(!(await browser.extension.isAllowedIncognitoAccess()),"private browsing access denied");
  check(!(await browser.alarms.get("zzz-tab-sleep")),"off means no native alarm");
  const idle=await newTab("idle"),idle2=await newTab("idle2"),pinned=await newTab("pinned",{pinned:true});
  const muted=await newTab("muted"),nonDiscardable=await newTab("nondiscardable"),manual=await newTab("manual");
  const audio=await browser.tabs.create({active:true,url:"http://127.0.0.1:8888/audio.html"});
  await wait(async()=> (await get(audio.id)).audible===true,"native audible fixture foreground",15000);
  await browser.tabs.update(qaTab.id,{active:true});
  await browser.tabs.update(muted.id,{muted:true});
  await browser.tabs.update(nonDiscardable.id,{autoDiscardable:false});
  await control("protect",{id:manual.id,value:true});
  const win2=await browser.windows.create({url:"http://127.0.0.1:8888/index.html?window2active",focused:false});
  const active2=(await browser.tabs.query({windowId:win2.id,active:true}))[0];
  const idleOther=await newTab("other-window-idle",{windowId:win2.id});
  const known=[idle,idle2,pinned,muted,nonDiscardable,manual,audio,active2,idleOther];
  for(const t of known)await wait(async()=> (await get(t.id)).status==="complete","load tab "+t.id);
  // Real media-sound reporting uses a private virtual audio output.
  await wait(async()=> (await get(audio.id)).audible===true,"native audible tab",15000);
  log("Native tab metadata",await Promise.all(known.map(async t=>{
    const v=await get(t.id);return {id:t.id,active:v.active,pinned:v.pinned,audible:v.audible,muted:v.mutedInfo?.muted,
      autoDiscardable:v.autoDiscardable,status:v.status,discarded:v.discarded,lastAccessed:typeof v.lastAccessed,hasURL:"url" in v};
  })));
  check((await get(idle.id)).autoDiscardable===true && (await get(idle.id)).audible===false,
    "native metadata permits normal idle tab without URL permission");
  check((await get(active2.id)).active && (await get(qaTab.id)).active,"each window has real active tab");
  check(!("url" in await get(idle.id)),"no page URL access");
  check((await state()).protectedCount===1,"manual protection stored by session");
  delay.value="10";delay.dispatchEvent(new Event("change",{bubbles:true}));
  await wait(async()=>!delay.disabled&&(await state()).settings.delayMinutes===10,"timer UI applies");
  toggle.click();
  await wait(async()=>!toggle.disabled&&(await state()).settings.enabled,"enable via real options UI");
  check((await browser.alarms.get("zzz-tab-sleep")).periodInMinutes===1,"native repeating alarm scheduled");
  await control("advance",{minutes:9});
  check(!(await get(idle.id)).discarded,"no discard before full timer");
  await control("advance",{minutes:1,alarm:true});
  await wait(async()=> (await get(idle.id)).discarded && (await get(idle2.id)).discarded && (await get(idleOther.id)).discarded,
    "native alarm sleep in two windows",20000);
  for(const t of [pinned,muted,nonDiscardable,manual,audio,active2,qaTab]){
    check(!(await get(t.id)).discarded,"protected native tab "+t.id+" stays awake");
  }
  check((await get(idle.id)).id===idle.id && (await get(idleOther.id)).windowId===win2.id,
    "sleep retains tab identities/windows");
  check((await browser.tabs.query({windowId:firstWindow})).some(t=>t.id===idle.id),"sleep retains tab list entry");
  await browser.tabs.update(idle.id,{active:true});
  await wait(async()=>{const t=await get(idle.id);return t.active&&!t.discarded&&t.status==="complete";},"native reload");
  check(true,"native Firefox reload on selecting sleeping tab");
  await browser.tabs.update(qaTab.id,{active:true});
  const fresh=await newTab("fresh"),pausedCandidate=await newTab("paused");
  await wait(async()=> (await get(fresh.id)).status==="complete" && (await get(pausedCandidate.id)).status==="complete","fresh candidates loaded");
  pause.click();
  await wait(async()=>!pause.disabled&&(await state()).settings.pausedUntil>0,"pause UI applies");
  check(!(await browser.alarms.get("zzz-tab-sleep")).periodInMinutes,"pause uses single resume alarm");
  await control("advance",{minutes:15});
  check(!(await get(pausedCandidate.id)).discarded,"paused idle stays loaded");
  pause.click();
  await wait(async()=>!pause.disabled&&(await state()).settings.pausedUntil===0,"resume UI applies");
  await control("advance",{minutes:9});
  check(!(await get(pausedCandidate.id)).discarded,"resume restarts full countdown");
  await control("advance",{minutes:1});
  await wait(async()=> (await get(pausedCandidate.id)).discarded,"resume sleeps candidate");
  toggle.click();
  await wait(async()=>!toggle.disabled&&!(await state()).settings.enabled,"disable UI applies");
  check(!(await browser.alarms.get("zzz-tab-sleep")),"disabling cancels native alarm");
  const off=await newTab("off");
  await wait(async()=> (await get(off.id)).status==="complete","disabled candidate load");
  await control("advance",{minutes:60});
  check(!(await get(off.id)).discarded,"disabled never discards");
  await browser.tabs.remove(manual.id);
  await wait(async()=> (await state()).protectedCount===0,"closed protection cleaned");
  check(true,"manual exception removed when tab closes");
  check((await get(audio.id)).audible,"audio remained live");

  // Test domain settings in the same actual Firefox, not with a mocked browser.
  await browser.windows.update(firstWindow,{focused:true});
  await browser.tabs.update(qaTab.id,{active:true});
  const domainInput=opts.getElementById("domain-input"),
    domainForm=opts.getElementById("domain-form"), domainBtn=opts.getElementById("domain-access");
  async function addDomain(value) {
    await wait(()=>!domainInput.disabled,"domain input available");
    domainInput.value=value;domainForm.requestSubmit();
    await wait(()=>!domainInput.disabled,"domain form applied");
  }
  await addDomain("https://Protected.TEST:8888/path?private-token=not-stored");
  check((await state()).settings.domains.join(",")==="protected.test","UI stores only canonical domain from pasted URL");
  await addDomain("https://user:pass@bad.test");
  check(!opts.getElementById("domain-error").hidden && (await state()).settings.domains.length===1,
    "invalid credentials rejected in UI");
  domainInput.value="";
  toggle.click();
  await wait(async()=>!toggle.disabled&&(await state()).settings.enabled&&(await state()).domainBlocked,"blocked due to no permission");
  check(opts.getElementById("status").dataset.state==="blocked","visible blocked status");
  check(!(await browser.alarms.get("zzz-tab-sleep")),"configured exceptions without permission stop alarm");
  const domainTab=(host)=>newTab("domain",{url:"http://"+host+":8888/index.html?fixture="+host});
  const protectedTab=await domainTab("protected.test"), subTab=await domainTab("sub.protected.test");
  const impostor=await domainTab("badprotected.test"), suffix=await domainTab("protected.test.evil.test");
  const ordinary=await domainTab("ordinary.test"), openSite=await domainTab("selected.test");
  const domains=[protectedTab,subTab,impostor,suffix,ordinary,openSite];
  for(const t of domains) await wait(async()=> (await get(t.id)).status==="complete","domain fixture "+t.id);
  await control("advance",{minutes:60});
  check(!(await get(ordinary.id)).discarded,"no discard during unavailable domain permission");

  // The trusted click + actual native permission prompt are handled by Marionette.
  async function nextPermission(prefix,expect) {
    const response=document.getElementById("permission-response");
    response.textContent="";
    out.textContent=prefix+"\n"+lines.join("\n");
    await wait(()=>response.textContent===(expect?"grant":"deny"),"trusted top-level options permission action",30000);
    await wait(async()=>!domainBtn.disabled&&((await browser.permissions.contains({permissions:["tabs"]}))===expect),"permission response",30000);
    // Let render/focus refresh settle before the next trusted click.
    await sleep(350);
  }
  await nextPermission("WAIT_PERMISSION_DENY",false);
  check((await state()).domainBlocked,"denied permission leaves configured list protected and sleeping paused");
  log("Native optional permission denial confirmed");
  await nextPermission("WAIT_PERMISSION_GRANT",true);
  await wait(async()=>!(await state()).domainBlocked,"permission granted and engine running");
  check((await get(ordinary.id)).url.startsWith("http://ordinary.test"),"optional metadata available only after native grant");
  check((await browser.permissions.getAll()).origins.length===0,"no host/content access granted");
  const siteSelect=opts.getElementById("open-domain"), siteAdd=opts.getElementById("open-domain-add");
  await wait(()=>[...siteSelect.options].some(o=>o.value==="selected.test"),"open-site dropdown");
  check(![...siteSelect.options].some(o=>o.value==="protected.test"||o.value==="sub.protected.test"),
    "dropdown excludes domains already protected");
  siteSelect.value="selected.test";siteSelect.dispatchEvent(new Event("change",{bubbles:true}));siteAdd.click();
  await wait(async()=> (await state()).settings.domains.includes("selected.test"),"select open website");
  check(true,"open website selector saves permanent exception");
  await control("advance",{minutes:9});
  check(!(await get(ordinary.id)).discarded,"fresh delay after grant and new exception");
  await control("advance",{minutes:1,alarm:true});
  // Baseline left several other ordinary tabs; bound four native attempts per
  // scan, so allow additional scans with no additional elapsed policy time.
  for(let i=0;i<5;i++){ await sleep(300);await control("advance",{minutes:0}); }
  await wait(async()=> (await get(ordinary.id)).discarded && (await get(impostor.id)).discarded &&
    (await get(suffix.id)).discarded,"normal and suffix impostor discard",20000);
  check(!(await get(protectedTab.id)).discarded,"exact protected domain remains live");
  check(!(await get(subTab.id)).discarded,"protected subdomain remains live");
  check(!(await get(openSite.id)).discarded,"dropdown-selected domain remains live");
  check((await get(impostor.id)).discarded&&(await get(suffix.id)).discarded,"suffix impostors are not protected");
  const persisted=await browser.storage.local.get("sleepSettings");
  check(JSON.stringify(persisted.sleepSettings.domains)==='["protected.test","selected.test"]' &&
    !JSON.stringify(persisted).includes("private-token")&&!JSON.stringify(persisted).includes("http"),"only selected hostnames stored locally");
  await wait(()=>!domainBtn.disabled,"revoke button ready");
  domainBtn.click();
  await wait(async()=>!(await browser.permissions.contains({permissions:["tabs"]}))&&(await state()).domainBlocked,
    "revoke access from options UI");
  check(!(await browser.alarms.get("zzz-tab-sleep")),"native revoke cancels alarm immediately");
  check(!("url" in await get(ordinary.id)),"URL metadata no longer available after revoke");
  const afterRevoke=await domainTab("ordinary.test");await wait(async()=> (await get(afterRevoke.id)).status==="complete","revoke fixture load");
  await control("advance",{minutes:60});
  check(!(await get(afterRevoke.id)).discarded,"revoked access never bypasses configured list");
  frame.src="options.html?reload=1";
  const reloaded=await wait(()=>{const d=frame.contentDocument;const n=d?.getElementById("domain-input");return n&&!n.disabled&&d.location.href.includes("reload=1")?d:null;},"reload options");
  check(reloaded.querySelectorAll("#domain-list li").length===2 &&
    reloaded.getElementById("status").dataset.state==="blocked","domain rules persist when options reload without access");
  for(const host of ["protected.test","selected.test"]){
    await wait(()=>!reloaded.querySelector("#domain-list button")?.disabled,"remove UI ready");
    reloaded.querySelector('#domain-list button[data-domain="'+host+'"]').click();
    await wait(async()=>!(await state()).settings.domains.includes(host),"remove domain "+host);
  }
  await wait(async()=>!(await state()).domainBlocked,"no domains means no access required");
  check((await browser.alarms.get("zzz-tab-sleep")).periodInMinutes===1,"remove all exceptions restores lifecycle-only sleeping");
  await control("advance",{minutes:9});check(!(await get(afterRevoke.id)).discarded,"removal starts fresh grace interval");
  out.textContent="QA_PASS_NATIVE_TAB_SLEEP\n"+lines.join("\n");
}
run().catch(e=>{out.textContent="QA_FAIL_NATIVE_TAB_SLEEP\n"+lines.join("\n")+"\n"+String(e)+"\n"+(e.stack||e);console.error(e);});
