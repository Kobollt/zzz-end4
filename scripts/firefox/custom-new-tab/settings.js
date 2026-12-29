(() => {
  'use strict';
  const api = browser;
  const KEY = 'customNewTab.settings.v1';
  const DB_NAME = 'CustomNewTabWallpapers';
  const STORE = 'wallpapers';
  const MAX_SHORTCUTS = 24, MAX_WALLPAPERS = 16;
  const MAX_SOURCE_BYTES = 20 * 1024 * 1024, MAX_IMAGE_BYTES = 2.5 * 1024 * 1024, MAX_GALLERY_BYTES = 32 * 1024 * 1024;
  const BUILT_INS = ['background.png', 'background2.jpg', 'background3.jpg', 'background4.jpg', 'background5.jpg', 'background6.jpg'];
  const DEFAULT_LINKS = [
    ['chatgpt', 'ChatGpt', 'https://chatgpt.com'], ['grok', 'Grok', 'https://grok.com'],
    ['github', 'GitHub', 'https://github.com'], ['reddit', 'Reddit', 'https://reddit.com'], ['youtube', 'YouTube', 'https://youtube.com']
  ];
  const defaultLinks = () => DEFAULT_LINKS.map(([id, name, url]) => ({id, name, url}));
  const defaults = () => ({schema:1, shortcuts:defaultLinks(), style:'classic', blur:18, backgroundBlur:0, dimming:0, cardTransparency:null, accent:'#b8e3cc', showClock:true, showWeather:true, showCalendar:false, showNotes:false, notesText:'', bannerText:'Kobollt · Firefox', weatherMode:'default', weatherCity:'', background:{mode:'bundled', file:'background4.jpg', galleryId:null, color:'#0f1220'}, galleryRevision:0});
  const clamp = (n, min, max, fallback) => typeof n==='number' && Number.isFinite(n) ? Math.min(max,Math.max(min,Math.round(n))) : fallback;
  const color = (value, fallback) => typeof value==='string' && /^#[0-9a-f]{6}$/i.test(value) ? value : fallback;
  function validURL(raw) {
    if (typeof raw!=='string') return null;
    let candidate = raw.trim();
    if (!candidate || candidate.length>2048 || /[\u0000-\u0020\u007f]/.test(candidate)) return null;
    if (!/^[a-z][a-z\d+.-]*:/i.test(candidate)) candidate='https://'+candidate;
    try {const u=new URL(candidate);return ['http:','https:'].includes(u.protocol)&&u.hostname&&!u.username&&!u.password ? candidate : null;} catch (_) {return null;}
  }
  function normalize(raw) {
    const d=defaults(); if (!raw || typeof raw!=='object') return d;
    if (Array.isArray(raw.shortcuts)) {
      const seen=new Set(); d.shortcuts=[];
      for (const link of raw.shortcuts.slice(0,MAX_SHORTCUTS)) {
        if (!link || typeof link.id!=='string' || seen.has(link.id) || typeof link.name!=='string') continue;
        const name=link.name.trim().slice(0,40), url=validURL(link.url);
        if (!name || !url) continue;
        seen.add(link.id);d.shortcuts.push({id:link.id,name,url});
      }
    }
    d.style=['classic','zenless','editorial'].includes(raw.style)?raw.style:'classic';
    d.blur=clamp(raw.blur,0,40,18);d.backgroundBlur=clamp(raw.backgroundBlur,0,32,0);d.dimming=clamp(raw.dimming,0,80,0);
    for (const key of ['showClock','showWeather','showCalendar','showNotes']) if(typeof raw[key]==='boolean') d[key]=raw[key];
    if(typeof raw.notesText==='string') d.notesText=raw.notesText.slice(0,2000);
    if(typeof raw.bannerText==='string') d.bannerText=raw.bannerText.slice(0,100);
    d.weatherMode=['default','automatic','manual'].includes(raw.weatherMode)?raw.weatherMode:'default';
    if(typeof raw.weatherCity==='string') d.weatherCity=raw.weatherCity.trim().replace(/[\u0000-\u001f\u007f]/g,'').slice(0,100);
    d.cardTransparency=raw.cardTransparency==null?null:clamp(raw.cardTransparency,0,100,null);
    d.accent=color(raw.accent,d.accent);
    if (raw.background && typeof raw.background==='object') {
      const b=raw.background;
      d.background={mode:['bundled','gallery','solid'].includes(b.mode)?b.mode:'bundled', file:BUILT_INS.includes(b.file)?b.file:'background4.jpg', galleryId:typeof b.galleryId==='string'?b.galleryId:null, color:color(b.color,d.background.color)};
      if (d.background.mode==='gallery'&&!d.background.galleryId) d.background.mode='bundled';
    }
    d.galleryRevision=clamp(raw.galleryRevision,0,Number.MAX_SAFE_INTEGER-1,0);
    return d;
  }

  // Original 1.0 stored nothing; absent settings deliberately reproduce its exact defaults.
  let state=defaults(), editing=null, queue=Promise.resolve(), storageAvailable=true;
  let appearanceDraft={}, settingsTab='appearance', calendarMonth=new Date();
  calendarMonth=new Date(calendarMonth.getFullYear(),calendarMonth.getMonth(),1);
  let dbPromise=null, displayedURL=null, backgroundSeq=0, gallerySeq=0, galleryURLs=[];
  const $=id=>document.getElementById(id);
  const dark=window.matchMedia('(prefers-color-scheme: dark)');
  const message=(id,text,error=false)=>{const el=$(id);el.textContent=text;el.dataset.error=String(error);};
  const generatedID=()=>crypto.randomUUID();
  async function loadState(){const values=await api.storage.local.get(KEY);return normalize(values[KEY]);}
  function commit(mutator) {
    const work=async()=>{
      if (!storageAvailable) throw new Error('Local settings storage is unavailable.');
      const next=await loadState();mutator(next);const clean=normalize(next);
      await api.storage.local.set({[KEY]:clean});
      applyState(clean);textSaved('Saved locally');return clean;
    };
    const result=queue.catch(()=>{}).then(work);queue=result;
    return result.catch(err=>{textSaved('Could not save settings');throw err;});
  }
  function textSaved(text){$('save-status').textContent=text;}
  function safely(promise, target='save-status') {promise.catch(err=>{if(target==='save-status') textSaved(err.message);else message(target,err.message,true);});}
  function applyAppearance(s) {
    const body=document.body;body.dataset.style=s.style;
    body.style.setProperty('--blur',`blur(${s.blur}px)`);body.style.setProperty('--background-blur-px',`${s.backgroundBlur}px`);body.dataset.backgroundBlur=String(s.backgroundBlur>0);body.style.setProperty('--preview-card-blur',`blur(${s.blur*.45}px)`);body.style.setProperty('--newtab-dim',String(s.dimming/100));body.style.setProperty('--zenless-accent',s.accent);
    if(s.cardTransparency===null) body.style.removeProperty('--card');
    else {const rgb=s.style!=='classic'?'22,25,24':dark.matches?'255,255,255':'0,0,0';body.style.setProperty('--card',`rgba(${rgb},${(100-s.cardTransparency)/100})`);}
  }
  function effectiveTransparency(s){return s.cardTransparency??(s.style==='zenless'?18:s.style==='editorial'?16:dark.matches?94:95);}
  function controls(s) {
    for (const b of document.querySelectorAll('[data-style-option]'))b.setAttribute('aria-pressed',String(b.dataset.styleOption===s.style));
    $('blur-slider').value=String(s.blur);$('blur-output').value=`${s.blur} px`;
    $('background-blur-slider').value=String(s.backgroundBlur);$('background-blur-output').value=`${s.backgroundBlur} px`;
    $('dim-slider').value=String(s.dimming);$('dim-output').value=`${s.dimming}%`;
    $('transparency-slider').value=String(effectiveTransparency(s));$('transparency-output').value=s.cardTransparency===null?`Default (${effectiveTransparency(s)}%)`:`${s.cardTransparency}%`;
    $('accent-input').value=s.accent;$('accent-row').hidden=s.style==='classic';$('solid-background').value=s.background.color;
    for (const [id,key] of [['show-clock','showClock'],['show-weather','showWeather'],['show-calendar','showCalendar'],['show-notes','showNotes']]) $(id).checked=s[key];
    if(document.activeElement!==$('banner-input')) $('banner-input').value=s.bannerText;
    $('weather-mode').value=s.weatherMode;$('weather-city-form').hidden=s.weatherMode!=='manual';
    if(document.activeElement!==$('weather-city')) $('weather-city').value=s.weatherCity;
  }
  function showSettingsTab(name,focus=false) {
    if(!['appearance','shortcuts','widgets','wallpapers'].includes(name))return;
    settingsTab=name;
    for(const button of document.querySelectorAll('[data-settings-tab]')) {
      const selected=button.dataset.settingsTab===name;button.setAttribute('aria-selected',String(selected));button.tabIndex=selected?0:-1;if(selected&&focus)button.focus();
    }
    for(const panel of document.querySelectorAll('[data-settings-section]')) panel.hidden=panel.dataset.settingsSection!==name;
    document.querySelector('.settings-scroll').scrollTop=0;
  }
  function renderCalendar() {
    const grid=$('calendar-grid');grid.replaceChildren();const year=calendarMonth.getFullYear(),month=calendarMonth.getMonth();
    $('calendar-title').textContent=calendarMonth.toLocaleDateString('en-US',{month:'long',year:'numeric'});
    for(const name of ['Mo','Tu','We','Th','Fr','Sa','Su']){const el=document.createElement('span');el.className='weekday';el.textContent=name;grid.append(el);}
    const start=(new Date(year,month,1).getDay()+6)%7;
    for(let i=0;i<start;i++){const blank=document.createElement('span');blank.setAttribute('aria-hidden','true');grid.append(blank);}
    const count=new Date(year,month+1,0).getDate(),today=new Date();
    for(let day=1;day<=count;day++){const el=document.createElement('span');el.textContent=String(day);if(today.getFullYear()===year&&today.getMonth()===month&&today.getDate()===day){el.className='today';el.setAttribute('aria-current','date');}grid.append(el);}
  }
  function applyWidgets(s,prev,initial) {
    $('time').hidden=!s.showClock;$('date').hidden=!s.showClock;document.body.dataset.clockVisible=String(s.showClock);$('weather').hidden=!s.showWeather;
    $('calendar-widget').hidden=!s.showCalendar;$('notes-widget').hidden=!s.showNotes;
    $('widget-area').hidden=!(s.showCalendar||s.showNotes);$('widget-area').dataset.single=String(s.showCalendar!==s.showNotes);document.body.dataset.hasWidgets=String(s.showCalendar||s.showNotes);
    if(s.showCalendar&&(initial||!prev.showCalendar))renderCalendar();
    if(document.activeElement!==$('notes-text')) $('notes-text').value=s.notesText;
    $('notes-count').textContent=`${$('notes-text').value.length} / 2000`;
    $('banner-text').textContent=s.bannerText;$('footer-banner').hidden=!s.bannerText.trim();
    if(initial||s.showWeather!==prev.showWeather||s.weatherMode!==prev.weatherMode||s.weatherCity!==prev.weatherCity)
      document.dispatchEvent(new CustomEvent('custom-new-tab-weather',{detail:{visible:s.showWeather,mode:s.weatherMode,city:s.weatherCity}}));
  }
  function renderShortcuts() {
    const list=document.querySelector('.custom-tabs');list.replaceChildren();
    for(const item of state.shortcuts){const a=document.createElement('a');a.textContent=item.name;a.href=item.url;list.append(a);}
    const el=$('shortcut-list');el.replaceChildren();$('shortcut-count').textContent=`${state.shortcuts.length} / ${MAX_SHORTCUTS}`;
    state.shortcuts.forEach((item,index)=>{
      const row=document.createElement('li');row.className='shortcut-row';row.draggable=true;row.dataset.shortcutId=item.id;
      const handle=document.createElement('span');handle.className='drag-handle';handle.textContent='⠿';handle.setAttribute('aria-hidden','true');
      const info=document.createElement('div');info.className='shortcut-info';const name=document.createElement('strong');name.textContent=item.name;const url=document.createElement('small');url.textContent=item.url;url.title=item.url;info.append(name,url);row.append(handle,info);
      const addButton=(action,caption,label,disabled=false)=>{const b=document.createElement('button');b.type='button';b.dataset.action=action;b.textContent=caption;b.title=label;b.setAttribute('aria-label',`${label}: ${item.name}`);b.disabled=disabled;row.append(b);return b;};
      addButton('up','↑','Move up',index===0).onclick=()=>safely(move(item.id,-1),'shortcut-message');
      addButton('down','↓','Move down',index===state.shortcuts.length-1).onclick=()=>safely(move(item.id,1),'shortcut-message');
      addButton('edit','Edit','Edit').onclick=()=>edit(item.id);
      addButton('remove','✕','Remove').onclick=()=>safely(commit(s=>{s.shortcuts=s.shortcuts.filter(x=>x.id!==item.id);}).then(()=>{if(editing===item.id) clearEdit();message('shortcut-message','Shortcut removed');}),'shortcut-message');
      row.addEventListener('dragstart',e=>{e.dataTransfer.effectAllowed='move';e.dataTransfer.setData('text/custom-newtab-shortcut',item.id);row.classList.add('dragging');});
      row.addEventListener('dragend',()=>{row.classList.remove('dragging');for(const r of el.querySelectorAll('.drag-target'))r.classList.remove('drag-target');});
      row.addEventListener('dragover',e=>{if(e.dataTransfer.types.includes('text/custom-newtab-shortcut')){e.preventDefault();e.dataTransfer.dropEffect='move';row.classList.add('drag-target');}});
      row.addEventListener('dragleave',()=>row.classList.remove('drag-target'));
      row.addEventListener('drop',e=>{row.classList.remove('drag-target');const id=e.dataTransfer.getData('text/custom-newtab-shortcut');if(!id)return;e.preventDefault();safely(commit(s=>{const from=s.shortcuts.findIndex(x=>x.id===id),to=s.shortcuts.findIndex(x=>x.id===item.id);if(from<0||to<0||from===to)return;const [m]=s.shortcuts.splice(from,1);s.shortcuts.splice(to,0,m);}).then(()=>message('shortcut-message','Order saved')),'shortcut-message');});
      el.append(row);
    });
    if(editing&&!state.shortcuts.some(x=>x.id===editing)) clearEdit();
  }
  function edit(id){const item=state.shortcuts.find(x=>x.id===id);if(!item)return;editing=id;$('shortcut-name').value=item.name;$('shortcut-url').value=item.url;$('shortcut-submit').textContent='Save changes';$('shortcut-cancel').hidden=false;$('shortcut-name').focus();message('shortcut-message','');}
  function clearEdit(){editing=null;$('shortcut-form').reset();$('shortcut-submit').textContent='Add shortcut';$('shortcut-cancel').hidden=true;}
  function move(id,direction){return commit(s=>{const a=s.shortcuts.findIndex(x=>x.id===id),b=a+direction;if(a<0||b<0||b>=s.shortcuts.length)return;[s.shortcuts[a],s.shortcuts[b]]=[s.shortcuts[b],s.shortcuts[a]];}).then(()=>{const row=[...$('shortcut-list').children].find(x=>x.dataset.shortcutId===id);row?.querySelector(`[data-action=${direction<0?'up':'down'}]:not(:disabled)`)?.focus();message('shortcut-message','Order saved');});}

  // Store optimized binary wallpapers locally in IndexedDB, not settings JSON.
  // Quotas are deliberately bounded; all failures preserve the previous image.
  function openDB() {
    if(!dbPromise) dbPromise=new Promise((resolve,reject)=>{
      const req=indexedDB.open(DB_NAME,1);
      req.onupgradeneeded=()=>{if(!req.result.objectStoreNames.contains(STORE))req.result.createObjectStore(STORE,{keyPath:'id'});};
      req.onsuccess=()=>{const db=req.result;db.onversionchange=()=>{db.close();dbPromise=null;};resolve(db);};
      req.onerror=()=>{dbPromise=null;reject(new Error('Local wallpaper gallery is unavailable.'));};
      req.onblocked=()=>{dbPromise=null;reject(new Error('Close other new tabs and try again.'));};
    });
    return dbPromise;
  }
  async function galleryRead(id=null){const db=await openDB();return new Promise((resolve,reject)=>{let result;const tx=db.transaction(STORE,'readonly'), req=id===null?tx.objectStore(STORE).getAll():tx.objectStore(STORE).get(id);req.onsuccess=()=>{result=req.result;};tx.oncomplete=()=>resolve(result);tx.onerror=tx.onabort=()=>reject(new Error('Could not read the local wallpaper gallery.'));});}
  async function galleryInsert(record){const db=await openDB();return new Promise((resolve,reject)=>{let error;const tx=db.transaction(STORE,'readwrite'), store=tx.objectStore(STORE);const req=store.getAll();req.onsuccess=()=>{const rows=req.result;const bytes=rows.reduce((n,x)=>n+(x.blob?.size??0),0);if(rows.length>=MAX_WALLPAPERS||bytes+record.blob.size>MAX_GALLERY_BYTES){error=new Error('Wallpaper gallery is full. Remove an image first.');tx.abort();return;}store.add(record);};tx.oncomplete=()=>resolve(record.id);tx.onerror=tx.onabort=()=>reject(error||new Error('Could not store image. The local gallery may be full.'));});}
  async function galleryDelete(id){const db=await openDB();return new Promise((resolve,reject)=>{const tx=db.transaction(STORE,'readwrite');tx.objectStore(STORE).delete(id);tx.oncomplete=()=>resolve();tx.onerror=tx.onabort=()=>reject(new Error('Could not remove wallpaper.'));});}
  async function optimizeImage(file) {
    if(!['image/jpeg','image/png','image/webp','image/gif'].includes(file.type)) throw new Error('Choose a JPG, PNG, WebP or GIF image.');
    if(!file.size||file.size>MAX_SOURCE_BYTES) throw new Error('Image is empty or larger than 20 MB.');
    let bitmap;try{bitmap=await createImageBitmap(file,{imageOrientation:'from-image'});}catch(_){throw new Error('The image could not be decoded.');}
    try {
      if(!bitmap.width||!bitmap.height) throw new Error('The image has invalid dimensions.');
      const scale=Math.min(1,2560/Math.max(bitmap.width,bitmap.height));const canvas=document.createElement('canvas');canvas.width=Math.max(1,Math.round(bitmap.width*scale));canvas.height=Math.max(1,Math.round(bitmap.height*scale));
      const ctx=canvas.getContext('2d',{alpha:false});ctx.fillStyle='#111813';ctx.fillRect(0,0,canvas.width,canvas.height);ctx.drawImage(bitmap,0,0,canvas.width,canvas.height);
      for(const q of [.9,.8,.67,.5]){const blob=await new Promise(r=>canvas.toBlob(r,'image/webp',q));if(blob&&blob.size>0&&blob.size<=MAX_IMAGE_BYTES)return blob;}
      throw new Error('Image remains too large after optimization. Try a smaller image.');
    } finally {bitmap.close();}
  }
  // A new document has no wallpaper until its own persisted selection is
  // decoded. Never substitute the bundled image while IndexedDB is opening.
  function showNeutral(seq) {
    if(seq!==backgroundSeq)return;
    const old=displayedURL;displayedURL=null;document.body.style.backgroundImage='none';document.body.style.backgroundColor='#101512';
    $('wallpaper-blur-layer').style.backgroundImage='none';$('wallpaper-blur-layer').dataset.image='false';$('preview-wallpaper').style.backgroundImage='none';$('preview-wallpaper').style.backgroundColor='#101512';
    document.documentElement.dataset.backgroundReady='true';if(old)URL.revokeObjectURL(old);
  }
  async function decodeImage(url,seq) {
    const img=new Image();img.src=url;
    let decoded=false;try{await img.decode();decoded=img.naturalWidth>0&&img.naturalHeight>0;}catch(_){}
    if(seq!==backgroundSeq||!decoded){if(url.startsWith('blob:'))URL.revokeObjectURL(url);return false;}
    const prev=displayedURL;displayedURL=url.startsWith('blob:')?url:null;const local=`url("${url}")`;
    document.body.style.removeProperty('background-color');document.body.style.backgroundImage=local;
    $('wallpaper-blur-layer').style.backgroundImage=local;$('wallpaper-blur-layer').dataset.image='true';$('preview-wallpaper').style.backgroundImage=local;
    document.documentElement.dataset.backgroundReady='true';
    if(prev&&prev!==displayedURL)URL.revokeObjectURL(prev);return true;
  }
  async function renderBackground() {
    const seq=++backgroundSeq,b=state.background;
    if (b.mode==='solid'){
      const old=displayedURL;displayedURL=null;document.body.style.backgroundImage='none';document.body.style.backgroundColor=b.color;
      $('wallpaper-blur-layer').style.backgroundImage='none';$('wallpaper-blur-layer').dataset.image='false';$('preview-wallpaper').style.backgroundImage='none';$('preview-wallpaper').style.backgroundColor=b.color;
      document.documentElement.dataset.backgroundReady='true';if(old)URL.revokeObjectURL(old);return;
    }
    let url;
    if(b.mode==='gallery'&&b.galleryId){
      try{const item=await galleryRead(b.galleryId);if(seq!==backgroundSeq)return;if(item?.blob instanceof Blob)url=URL.createObjectURL(item.blob);}
      catch(_){if(seq!==backgroundSeq)return;}
      if(!url){showNeutral(seq);message('background-message','Selected local wallpaper is unavailable.',true);return;}
    } else url=api.runtime.getURL(`static/${b.file}`);
    if(seq!==backgroundSeq){if(url.startsWith('blob:'))URL.revokeObjectURL(url);return;}
    if(!await decodeImage(url,seq)&&seq===backgroundSeq){showNeutral(seq);message('background-message','Wallpaper could not be decoded.',true);}
  }
  const selectBundled=(file)=>commit(s=>{s.background.mode='bundled';s.background.file=file;s.background.galleryId=null;});
  const selectGallery=(id)=>commit(s=>{s.background.mode='gallery';s.background.galleryId=id;});
  function thumbnail(parent,{url,name,selected,action,remove,picker=false}) {
    const item=document.createElement(picker?'button':'div');item.className=picker?'bg-picker-item':'settings-image';
    const button=picker?item:document.createElement('button');button.type='button';if(!picker)button.className='wallpaper-choice';button.title=name;button.setAttribute('aria-label',`${name}: select wallpaper`);button.setAttribute('aria-pressed',String(selected));
    const img=document.createElement('img');img.src=url;img.alt=name;img.loading='lazy';if(picker)img.className='bg-thumb';button.append(img);button.onclick=()=>safely(action().then(()=>message('background-message','Wallpaper selected')),'background-message');
    if(!picker){item.append(button);if(remove){const rm=document.createElement('button');rm.type='button';rm.className='wallpaper-remove';rm.textContent='✕';rm.title=`Remove ${name}`;rm.setAttribute('aria-label',`Remove ${name}`);rm.onclick=()=>safely(remove(),'background-message');item.append(rm);}}
    parent.append(item);
  }
  function heading(parent,text){const h=document.createElement('p');h.className='bg-picker-heading';h.textContent=text;parent.append(h);}
  function refreshSelection() {
    const b=state.background;
    for(const button of document.querySelectorAll('[data-wallpaper-file]'))button.setAttribute('aria-pressed',String(b.mode==='bundled'&&b.file===button.dataset.wallpaperFile));
    for(const button of document.querySelectorAll('[data-wallpaper-id]'))button.setAttribute('aria-pressed',String(b.mode==='gallery'&&b.galleryId===button.dataset.wallpaperId));
  }
  async function refreshGallery(){
    const seq=++gallerySeq;let rows=[];try{rows=await galleryRead();}catch(e){if(seq===gallerySeq)message('background-message',e.message,true);}
    if(seq!==gallerySeq)return;
    const oldURLs=galleryURLs;galleryURLs=[];const panel=$('bg-panel'),built=$('settings-backgrounds'),user=$('settings-gallery');panel.replaceChildren();built.replaceChildren();user.replaceChildren();heading(panel,'Built-in wallpapers');
    BUILT_INS.forEach((file,index)=>{for(const [target,picker] of [[panel,true],[built,false]]){thumbnail(target,{url:api.runtime.getURL('static/'+file),name:`Wallpaper ${index+1}`,selected:state.background.mode==='bundled'&&state.background.file===file,action:()=>selectBundled(file),picker});const last=target.lastElementChild;(picker?last:last.querySelector('button')).dataset.wallpaperFile=file;}});
    rows=rows.filter(x=>x&&x.blob instanceof Blob&&typeof x.id==='string').sort((a,b)=>(a.created??0)-(b.created??0));$('gallery-count').textContent=`${rows.length} / ${MAX_WALLPAPERS}`;heading(panel,'My wallpapers');
    for(const record of rows){const url=URL.createObjectURL(record.blob);galleryURLs.push(url);const name=String(record.name||'Local wallpaper');const selected=state.background.mode==='gallery'&&state.background.galleryId===record.id;
      for(const [target,picker] of [[panel,true],[user,false]]){thumbnail(target,{url,name,selected,action:()=>selectGallery(record.id),remove:picker?null:async()=>{await galleryDelete(record.id);await commit(s=>{if(s.background.mode==='gallery'&&s.background.galleryId===record.id){s.background.mode='bundled';s.background.galleryId=null;}s.galleryRevision++;});message('background-message','Wallpaper removed');},picker});const last=target.lastElementChild;(picker?last:last.querySelector('button')).dataset.wallpaperId=record.id;}
    }
    const manage=document.createElement('button');manage.type='button';manage.className='bg-edit-button';manage.textContent='Manage / import wallpapers';manage.onclick=()=>{togglePicker(false);openSettings();showSettingsTab('wallpapers');$('custom-background').focus();};panel.append(manage);oldURLs.forEach(url=>URL.revokeObjectURL(url));
  }
  function applyState(s, initial=false) {
    const previous=state;state=normalize(s);const visible={...state,...appearanceDraft};applyAppearance(visible);controls(visible);applyWidgets(state,previous,initial);
    if(initial||JSON.stringify(previous.shortcuts)!==JSON.stringify(state.shortcuts))renderShortcuts();
    if(initial||previous.galleryRevision!==state.galleryRevision) safely(refreshGallery(),'background-message');
    else refreshSelection();
    if(initial||JSON.stringify(previous.background)!==JSON.stringify(state.background)){if(storageAvailable)safely(renderBackground(),'background-message');else showNeutral(++backgroundSeq);}
  }
  function togglePicker(open){$('bg-panel').classList.toggle('show',open);$('bg-panel').inert=!open;$('change-bg-btn').setAttribute('aria-expanded',String(open));}
  function openSettings(){togglePicker(false);controls({...state,...appearanceDraft});if(!$('settings-panel').open){$('settings-panel').showModal();showSettingsTab(settingsTab);}textSaved(storageAvailable?'Saved locally':'Local settings storage unavailable');}
  document.addEventListener('DOMContentLoaded',async()=>{
    $('settings-btn').onclick=openSettings;$('settings-close').onclick=$('settings-done').onclick=()=>$('settings-panel').close();
    for(const button of document.querySelectorAll('[data-settings-tab]')){
      button.onclick=()=>showSettingsTab(button.dataset.settingsTab,true);
      button.onkeydown=e=>{if(!['ArrowLeft','ArrowRight','Home','End'].includes(e.key))return;e.preventDefault();const buttons=[...document.querySelectorAll('[data-settings-tab]')],i=buttons.indexOf(button),to=e.key==='Home'?0:e.key==='End'?buttons.length-1:(i+(e.key==='ArrowRight'?1:-1)+buttons.length)%buttons.length;showSettingsTab(buttons[to].dataset.settingsTab,true);};
    }
    for(const [id,key] of [['show-clock','showClock'],['show-weather','showWeather'],['show-calendar','showCalendar'],['show-notes','showNotes']]) $(id).onchange=()=>{const checked=$(id).checked;safely(commit(s=>{s[key]=checked;}));};
    $('calendar-prev').onclick=()=>{calendarMonth=new Date(calendarMonth.getFullYear(),calendarMonth.getMonth()-1,1);renderCalendar();};
    $('calendar-next').onclick=()=>{calendarMonth=new Date(calendarMonth.getFullYear(),calendarMonth.getMonth()+1,1);renderCalendar();};
    $('notes-text').oninput=()=>{const text=$('notes-text').value.slice(0,2000);$('notes-count').textContent=`${text.length} / 2000`;safely(commit(s=>{s.notesText=text;}));};
    $('banner-input').oninput=()=>{const text=$('banner-input').value.slice(0,100);$('banner-text').textContent=text;$('footer-banner').hidden=!text.trim();};
    $('banner-input').onchange=()=>{const text=$('banner-input').value.slice(0,100);safely(commit(s=>{s.bannerText=text;}));};
    $('weather-mode').onchange=()=>{const mode=$('weather-mode').value;$('weather-city-form').hidden=mode!=='manual';safely(commit(s=>{s.weatherMode=mode;}));};
    $('weather-city-form').onsubmit=e=>{e.preventDefault();const value=$('weather-city').value.trim().replace(/[\u0000-\u001f\u007f]/g,'');if(!value||value.length>100){message('weather-message','Enter a city name (1–100 characters).',true);return;}safely(commit(s=>{s.weatherMode='manual';s.weatherCity=value;}).then(()=>message('weather-message','City saved')),'weather-message');};
    $('change-bg-btn').onclick=e=>{e.stopPropagation();togglePicker(!$('bg-panel').classList.contains('show'));};
    document.addEventListener('click',e=>{if(!$('bg-panel').contains(e.target)&&!$('change-bg-btn').contains(e.target))togglePicker(false);});
    document.addEventListener('keydown',e=>{if(e.key==='Escape'&&$('bg-panel').classList.contains('show')){togglePicker(false);$('change-bg-btn').focus();}});
    $('shortcut-form').onsubmit=e=>{e.preventDefault();const name=$('shortcut-name').value.trim(),url=validURL($('shortcut-url').value),id=editing;
      if(!name||name.length>40){message('shortcut-message','Enter a name (1–40 characters).',true);return;}
      if(!url){message('shortcut-message','Use a valid HTTP or HTTPS website URL.',true);return;}
      safely(commit(s=>{if(id){const old=s.shortcuts.find(x=>x.id===id);if(!old)throw new Error('Shortcut was removed.');Object.assign(old,{name,url});}else{if(s.shortcuts.length>=MAX_SHORTCUTS)throw new Error('Shortcut limit reached.');s.shortcuts.push({id:generatedID(),name,url});}}).then(()=>{clearEdit();message('shortcut-message',id?'Shortcut updated':'Shortcut added');}),'shortcut-message');};
    $('shortcut-cancel').onclick=()=>{clearEdit();message('shortcut-message','');};
    $('shortcut-reset').onclick=()=>{if(window.confirm('Replace current shortcuts with the five defaults?'))safely(commit(s=>{s.shortcuts=defaultLinks();}).then(()=>{clearEdit();message('shortcut-message','Defaults restored');}),'shortcut-message');};
    for(const button of document.querySelectorAll('[data-style-option]'))button.onclick=()=>safely(commit(s=>{s.style=button.dataset.styleOption;}));
    for(const [id,key] of [['blur-slider','blur'],['background-blur-slider','backgroundBlur'],['dim-slider','dimming'],['transparency-slider','cardTransparency']]){
      const input=$(id);input.oninput=()=>{appearanceDraft[key]=Number(input.value);const preview={...state,...appearanceDraft};applyAppearance(preview);controls(preview);};
      input.onchange=()=>{const value=Number(input.value);appearanceDraft[key]=value;safely(commit(s=>{s[key]=value;}).finally(()=>{if(appearanceDraft[key]===value)delete appearanceDraft[key];const visible={...state,...appearanceDraft};applyAppearance(visible);controls(visible);}));};
    }
    $('appearance-reset').onclick=()=>{appearanceDraft={};safely(commit(s=>{s.blur=18;s.backgroundBlur=0;s.dimming=0;s.cardTransparency=null;s.accent='#b8e3cc';}));};
    $('accent-input').oninput=()=>applyAppearance({...state,accent:$('accent-input').value});$('accent-input').onchange=()=>{const value=$('accent-input').value;safely(commit(s=>{s.accent=value;}));};
    $('solid-background').onchange=()=>{const value=$('solid-background').value;safely(commit(s=>{s.background.mode='solid';s.background.color=value;s.background.galleryId=null;}));};
    $('custom-background').onchange=async e=>{const files=[...e.target.files];e.target.value='';if(!files.length)return;e.target.disabled=true;let added=0,failed=[];
      try{if(!storageAvailable)throw new Error('Local settings storage is unavailable.');message('background-message','Importing locally…');for(const file of files){try{const blob=await optimizeImage(file);await galleryInsert({id:generatedID(),name:file.name.slice(0,100),blob,created:Date.now()});added++;}catch(err){failed.push(err.message);}}if(added)await commit(s=>{s.galleryRevision++;});message('background-message',`${added} imported${failed.length?`; ${failed.length} not imported: ${failed[0]}`:''}`,Boolean(failed.length));}catch(err){message('background-message',err.message,true);safely(refreshGallery(),'background-message');}finally{e.target.disabled=false;}};
    dark.addEventListener('change',()=>{const visible={...state,...appearanceDraft};applyAppearance(visible);controls(visible);});window.addEventListener('pagehide',()=>{if(displayedURL)URL.revokeObjectURL(displayedURL);galleryURLs.forEach(url=>URL.revokeObjectURL(url));});
    // Prefer last saved state; never erase unrelated storage. Existing 1.0 pages
    // have no settings to migrate, so load falls back to original defaults.
    try {applyState(await loadState(),true);} catch (_) {storageAvailable=false;applyState(defaults(),true);textSaved('Local settings storage unavailable');}
    api.storage.onChanged.addListener((changes,area)=>{if(area==='local'&&Object.hasOwn(changes,KEY))applyState(changes[KEY].newValue);});
  });
})();
