import base64,json,socket,time,os
from pathlib import Path

def connect():
    for _ in range(120):
        try:return socket.create_connection(('127.0.0.1',2828),.3)
        except OSError:time.sleep(.2)
    raise RuntimeError('Firefox not reachable')
s=connect();s.settimeout(20);f=s.makefile('rb');i=0
compact=os.environ.get('CUSTOM_NEWTAB_QA_MODE')=='compact'

def recv():
    n=b''
    while True:
        c=f.read(1)
        if c==b':':break
        if not c:raise RuntimeError('Marionette closed')
        n+=c
    return json.loads(f.read(int(n)))
def call(method,params=None):
    global i
    i+=1;p=json.dumps([0,i,method,params or {}]).encode();s.sendall(str(len(p)).encode()+b':'+p);r=recv()
    if r[2]:raise RuntimeError(str(r[2]))
    return r[3]
def js(source):return call('WebDriver:ExecuteScript',{'script':source,'args':[],'newSandbox':True,'sandbox':'default','line':0,'filename':'qa.js'}).get('value')
def asyncjs(source):return call('WebDriver:ExecuteAsyncScript',{'script':source,'args':[],'newSandbox':True,'sandbox':'default','line':0,'filename':'qa.js'}).get('value')
def context(value):call('Marionette:SetContext',{'value':value})
def until(source,expected=True,timeout=12):
    end=time.monotonic()+timeout;last=None
    while time.monotonic()<end:
        try:
            last=js(source)
            if last==expected:return last
        except RuntimeError as err:last=str(err)
        time.sleep(.15)
    raise AssertionError((source,expected,last))
def screenshot(name):
    result=call('WebDriver:TakeScreenshot',{'id':None,'highlights':[],'full':False,'scroll':False})
    Path(f'/tmp/qa/{name}.png').write_bytes(base64.b64decode(result['value']))
def opennew():
    context('content');before=set(call('WebDriver:GetWindowHandles'));context('chrome')
    until("let {AboutNewTab}=ChromeUtils.importESModule('resource:///modules/AboutNewTab.sys.mjs');return AboutNewTab.newTabURL.startsWith('moz-extension:');")
    js("let {AboutNewTab}=ChromeUtils.importESModule('resource:///modules/AboutNewTab.sys.mjs');gBrowser.selectedTab=gBrowser.addTab(AboutNewTab.newTabURL,{triggeringPrincipal:Services.scriptSecurityManager.getSystemPrincipal()});return true;")
    context('content');after=set(call('WebDriver:GetWindowHandles'));created=after-before;assert len(created)==1,(len(before),len(after));call('WebDriver:SwitchToWindow',{'handle':created.pop(),'focus':True})
    until("return location.protocol==='moz-extension:'&&window.innerWidth>400&&window.innerHeight>480&&!!document.querySelector('.container')&&document.querySelector('#time').textContent!=='--:--';")
def detect_install(path,temporary=False):
    context('chrome');result=asyncjs("""let done=arguments[arguments.length-1];(async()=>{let {AddonManager}=ChromeUtils.importESModule('resource://gre/modules/AddonManager.sys.mjs');let {FileUtils}=ChromeUtils.importESModule('resource://gre/modules/FileUtils.sys.mjs');let file=new FileUtils.File(%s);let addon=%s;done({id:addon.id,version:addon.version,active:addon.isActive,signature:addon.signedState,temporary:addon.temporarilyInstalled});})().catch(e=>done({error:String(e)}));"""%(json.dumps(path), 'await AddonManager.installTemporaryAddon(file)' if temporary else 'await (await AddonManager.getInstallForFile(file)).install()'))
    print('addon',result,flush=True);assert result.get('active') and result.get('id')=='custom_new_tab@example.com',result;return result
D="""let x=document.querySelector('.container'),t=document.querySelector('.time'),d=document.querySelector('.date'),a=document.querySelector('.custom-tabs'),f=document.querySelector('.footer'),body=getComputedStyle(document.body),cs=getComputedStyle(x);let rect=n=>{let r=n.getBoundingClientRect();return [Math.round(r.x),Math.round(r.y),Math.round(r.width),Math.round(r.height)]};return {rect:rect(x),time:rect(t),date:rect(d),links:rect(a),footer:rect(f),names:[...a.querySelectorAll('a')].map(e=>[e.textContent,e.getAttribute('href')]),bg:body.backgroundImage.split('/').pop(),blur:cs.backdropFilter,color:cs.backgroundColor,align:cs.textAlign,radius:cs.borderRadius,padding:cs.padding,font:getComputedStyle(t).fontFamily,fontSize:getComputedStyle(t).fontSize,style:document.body.dataset.style??'classic'};"""
print(recv(),flush=True);call('WebDriver:NewSession',{'capabilities':{'alwaysMatch':{'acceptInsecureCerts':False}}});context('chrome');js('window.maximize();return true;');time.sleep(.5)
if compact:
    a=detect_install('/tmp/qa/update.xpi',True);assert a['version']=='1.1.0' and a['temporary'],a
    opennew();until("return document.body.dataset.style==='classic'&&document.querySelectorAll('#settings-backgrounds button').length===6;")
    js("document.getElementById('settings-btn').click();return true;");until("return document.getElementById('settings-panel').open;")
    q=js("let r=document.getElementById('settings-panel').getBoundingClientRect(),scroll=document.querySelector('.settings-scroll');return {viewport:[innerWidth,innerHeight],rect:[r.x,r.y,r.width,r.height],scroll:[scroll.scrollHeight,scroll.clientHeight],documentWidth:document.documentElement.scrollWidth};")
    print('compact settings',q,flush=True);assert q['viewport'][0]<=760 and q['rect'][0]>=0 and q['rect'][1]>=0 and q['rect'][0]+q['rect'][2]<=q['viewport'][0]+1 and q['rect'][1]+q['rect'][3]<=q['viewport'][1]+1 and q['scroll'][0]>q['scroll'][1],q
    screenshot('compact-settings');js("document.querySelector('[data-style-option=zenless]').click();return true;");until("return document.body.dataset.style;",'zenless');js("document.getElementById('settings-done').click();return true;")
    q=js("let r=document.querySelector('.container').getBoundingClientRect(),tabs=document.querySelector('.custom-tabs');return {viewport:[innerWidth,innerHeight],rect:[r.x,r.y,r.width,r.height],cols:getComputedStyle(tabs).gridTemplateColumns.split(' ').length};")
    print('compact Zenless card',q,flush=True);assert q['cols']==2 and q['rect'][0]>=0 and q['rect'][1]>=0 and q['rect'][0]+q['rect'][2]<=q['viewport'][0]+1 and q['rect'][1]+q['rect'][3]<=q['viewport'][1]+1,q
    screenshot('compact-zenless');print('QA_PASS_COMPACT_CUSTOM_NEW_TAB',flush=True);raise SystemExit(0)
a=detect_install('/tmp/qa/original.xpi');assert a['version']=='1.0' and a['signature']>0,a
opennew();base=js(D);print('original baseline',base,flush=True);assert base['names']==[['ChatGpt','https://chatgpt.com'],['Grok','https://grok.com'],['GitHub','https://github.com'],['Reddit','https://reddit.com'],['YouTube','https://youtube.com']],base
assert base['blur']=='blur(18px)' and 'background4.jpg' in base['bg']
screenshot('classic-original')
a=detect_install('/tmp/qa/update.xpi',True);assert a['version']=='1.1.0' and a['temporary'],a
opennew();until("return document.body.dataset.style==='classic'&&document.querySelectorAll('#settings-backgrounds button').length===6;");new=js(D);print('updated default',new,flush=True)
# Clock/quote text changes between pages by original design. Preserve accepted
# typography, link order, card width, CSS colors/geometry, image and blur; do not
# require quote-dependent vertical height or exact position.
for key in ('names','bg','blur','color','align','radius','padding','font','fontSize','style'):assert new[key]==base[key],(key,new[key],base[key])
assert new['rect'][2]==base['rect'][2] and new['links'][2]==base['links'][2],(new,base)
screenshot('classic-updated')
js("document.getElementById('settings-btn').click();return true;");until("return document.getElementById('settings-panel').open;");screenshot('settings-shortcuts')
# Preview the distinct optional layout with the actual five original shortcuts.
js("document.querySelector('[data-style-option=zenless]').click();return true;");until("return document.body.dataset.style;",'zenless');js("document.getElementById('settings-done').click();return true;");time.sleep(.4);screenshot('zenless-default-links')
js("document.getElementById('settings-btn').click();document.querySelector('[data-style-option=classic]').click();return true;");until("return document.body.dataset.style;",'classic')

def links():return js("return [...document.querySelectorAll('.custom-tabs a')].map(e=>[e.textContent,e.getAttribute('href')]);")
def form(name,url):js(f"document.getElementById('shortcut-name').value={json.dumps(name)};document.getElementById('shortcut-url').value={json.dumps(url)};document.getElementById('shortcut-form').requestSubmit();return true;")
form('Local QA','example.invalid/qa');until("return document.querySelectorAll('.custom-tabs a').length;",6);assert links()[-1]==['Local QA','https://example.invalid/qa'],links()
# Invalid schemes and credentials never enter the shortcut store.
form('Bad','javascript:alert(1)');until("return document.getElementById('shortcut-message').dataset.error;",'true');assert len(links())==6
form('Bad','https://name:password@example.invalid');until("return document.getElementById('shortcut-message').dataset.error;",'true');assert len(links())==6
js("document.querySelector('#shortcut-list li:last-child [data-action=edit]').click();return true;")
form('Edited','https://example.invalid/edited');until("return document.querySelector('.custom-tabs a:last-child').textContent;",'Edited');assert links()[-1]==['Edited','https://example.invalid/edited']
js("document.querySelector('#shortcut-list li:last-child [data-action=up]').click();return true;");until("return document.querySelector('.custom-tabs a:nth-last-child(2)').textContent;",'Edited')
# Drag and drop using browser's DataTransfer on the real reorder handlers.
js("let rows=document.querySelectorAll('#shortcut-list li'),from=rows[rows.length-2],target=rows[0],dt=new DataTransfer();from.dispatchEvent(new DragEvent('dragstart',{dataTransfer:dt,bubbles:true}));target.dispatchEvent(new DragEvent('drop',{dataTransfer:dt,bubbles:true,cancelable:true}));from.dispatchEvent(new DragEvent('dragend',{dataTransfer:dt,bubbles:true}));return true;")
until("return document.querySelector('.custom-tabs a:first-child').textContent;",'Edited')
js("document.querySelector('#shortcut-list li:last-child [data-action=remove]').click();return true;");until("return document.querySelectorAll('.custom-tabs a').length;",5);assert all(x[0]!='YouTube' for x in links())
print('shortcuts validated',links(),flush=True)
js("document.querySelector('[data-style-option=zenless]').click();return true;");until("return document.body.dataset.style;",'zenless');assert js("return getComputedStyle(document.querySelector('.container')).clipPath.startsWith('polygon')&&getComputedStyle(document.querySelector('.custom-tabs')).display==='grid';")
js("document.getElementById('settings-done').click();return true;");screenshot('zenless-default')
js("document.getElementById('settings-btn').click();return true;");js("document.querySelector('#dim-slider').scrollIntoView();return true;");screenshot('settings-appearance')
for id,value,code,expected in [('blur-slider',29,"return getComputedStyle(document.querySelector('.container')).backdropFilter;",'blur(29px)'),('dim-slider',35,"return getComputedStyle(document.body,'::before').opacity;",'0.35'),('transparency-slider',45,"return getComputedStyle(document.querySelector('.container')).backgroundColor;",'rgba(22, 25, 24, 0.55)')]:
    js(f"let n=document.getElementById('{id}');n.value='{value}';n.dispatchEvent(new Event('input',{{bubbles:true}}));n.dispatchEvent(new Event('change',{{bubbles:true}}));return true;");until(code,expected)
js("let n=document.getElementById('accent-input');n.value='#9fd5c4';n.dispatchEvent(new Event('input',{bubbles:true}));n.dispatchEvent(new Event('change',{bubbles:true}));return true;");until("return getComputedStyle(document.body).getPropertyValue('--zenless-accent').trim();",'#9fd5c4')
# Two genuine generated image files and an invalid file, no user assets.
result=asyncjs("""const done=arguments[arguments.length-1];(async()=>{let dt=new DataTransfer();for(const [name,color] of [['QA red.png','#d33a49'],['QA blue.png','#167bc1']]){let c=document.createElement('canvas');c.width=640;c.height=360;let ctx=c.getContext('2d');ctx.fillStyle=color;ctx.fillRect(0,0,c.width,c.height);ctx.fillStyle='#eee';ctx.fillRect(120,50,80,40);let blob=await new Promise(r=>c.toBlob(r,'image/png'));dt.items.add(new File([blob],name,{type:'image/png'}));}dt.items.add(new File(['bad'],'bad.txt',{type:'text/plain'}));let input=document.querySelector('#custom-background');input.files=dt.files;input.dispatchEvent(new Event('change',{bubbles:true}));done(true);})().catch(e=>done(String(e)));""")
assert result is True,result;until("return document.querySelectorAll('#settings-gallery [data-wallpaper-id]').length;",2,20);until("return document.querySelector('#background-message').textContent.includes('2 imported')&&document.querySelector('#background-message').textContent.includes('1 not imported');")
js("document.querySelector('#settings-gallery').scrollIntoView();return true;")
until("return [...document.querySelectorAll('#settings-gallery img')].every(i=>i.complete&&i.naturalWidth===640&&i.naturalHeight===360);",True,15)
print('gallery images decoded',js("return [...document.querySelectorAll('#settings-gallery img')].map(i=>[i.naturalWidth,i.naturalHeight,i.complete]);"),flush=True)
# Bad decoding, rejected size and MIME cannot create an additional item.
asyncjs("let done=arguments[arguments.length-1];let d=new DataTransfer();d.items.add(new File(['not png'],'broken.png',{type:'image/png'}));d.items.add(new File([new Uint8Array(20*1024*1024+1)],'large.png',{type:'image/png'}));let i=document.querySelector('#custom-background');i.files=d.files;i.dispatchEvent(new Event('change'));done(true);")
until("return document.querySelector('#background-message').textContent.includes('0 imported')&&document.querySelector('#background-message').textContent.includes('2 not imported');",True,15);assert js("return document.querySelectorAll('#settings-gallery [data-wallpaper-id]').length;")==2
js("document.querySelector('#settings-gallery [aria-label^=\\\"QA blue.png\\\"]').click();return true;");until("return document.body.style.backgroundImage.includes('blob:');");until("return document.querySelector('#settings-gallery [aria-label^=\\\"QA blue.png\\\"]').getAttribute('aria-pressed');",'true')
result=asyncjs("""let done=arguments[arguments.length-1],raw=document.body.style.backgroundImage,url=raw.slice(5,-2),i=new Image();i.onload=()=>{let c=document.createElement('canvas');c.width=i.naturalWidth;c.height=i.naturalHeight;let ctx=c.getContext('2d');ctx.drawImage(i,0,0);done({width:i.naturalWidth,height:i.naturalHeight,pixel:[...ctx.getImageData(20,20,1,1).data]});};i.onerror=()=>done({error:'wallpaper load failed'});i.src=url;""")
print('active wallpaper decoded',result,flush=True);assert result.get('width')==640 and result.get('height')==360 and result['pixel'][2]>150 and result['pixel'][0]<100,result
screenshot('settings-gallery')
js("document.getElementById('settings-done').click();return true;");
# Actual reload preserves all independently stored settings and wallpaper gallery.
call('WebDriver:Refresh',{});until("return document.body.dataset.style==='zenless'&&document.body.style.backgroundImage.includes('blob:')&&document.querySelectorAll('#settings-gallery [data-wallpaper-id]').length===2;",True,20)
state=js("return {first:document.querySelector('.custom-tabs a').textContent,blur:getComputedStyle(document.querySelector('.container')).backdropFilter,dim:getComputedStyle(document.body,'::before').opacity,card:getComputedStyle(document.querySelector('.container')).backgroundColor,gallery:document.querySelectorAll('#settings-gallery [data-wallpaper-id]').length};")
assert state=={'first':'Edited','blur':'blur(29px)','dim':'0.35','card':'rgba(22, 25, 24, 0.55)','gallery':2},state;print('reload persisted',state,flush=True)
# A second independently opened new-tab sees the same settings. Deleting the
# active local wallpaper falls back to the original bundled choice, leaves the
# second image and other settings untouched.
opennew();until("return document.body.dataset.style==='zenless'&&document.body.style.backgroundImage.includes('blob:')&&document.querySelectorAll('#settings-gallery [data-wallpaper-id]').length===2;",True,20)
js("document.getElementById('settings-btn').click();document.querySelector('#settings-gallery [aria-label=\\\"Remove QA blue.png\\\"]').click();return true;");until("return document.querySelectorAll('#settings-gallery [data-wallpaper-id]').length;",1);until("return document.body.style.backgroundImage.includes('background4.jpg');")
js("document.querySelector('[data-style-option=classic]').click();return true;");until("return document.body.dataset.style;",'classic');js("document.getElementById('appearance-reset').click();return true;");until("return getComputedStyle(document.querySelector('.container')).backdropFilter;",'blur(18px)');until("return getComputedStyle(document.body,'::before').opacity;",'0');js("document.getElementById('settings-done').click();return true;")
call('WebDriver:Refresh',{});until("return document.body.dataset.style==='classic'&&document.body.style.backgroundImage.includes('background4.jpg')&&document.querySelectorAll('#settings-gallery [data-wallpaper-id]').length===1;",True,20);assert links()[0][0]=='Edited' and len(links())==5
# Fill synthetic gallery to its count limit; the seventeenth item must be rejected.
js("document.getElementById('settings-btn').click();return true;")
result=asyncjs("""let done=arguments[arguments.length-1];(async()=>{let canvas=document.createElement('canvas');canvas.width=16;canvas.height=16;let ctx=canvas.getContext('2d');ctx.fillStyle='#56a891';ctx.fillRect(0,0,16,16);let blob=await new Promise(r=>canvas.toBlob(r,'image/png'));let dt=new DataTransfer();for(let k=0;k<16;k++)dt.items.add(new File([blob],`limit-${k}.png`,{type:'image/png'}));let i=document.getElementById('custom-background');i.files=dt.files;i.dispatchEvent(new Event('change'));done(true);})().catch(e=>done(String(e)));""")
assert result is True,result;until("return document.querySelectorAll('#settings-gallery [data-wallpaper-id]').length;",16,30);until("return document.querySelector('#background-message').textContent.includes('15 imported')&&document.querySelector('#background-message').textContent.includes('1 not imported');",True,15)
print('gallery cap validated',flush=True)
print('QA_PASS_NATIVE_CUSTOM_NEW_TAB; signed source baseline, temporary overlay, validation, 2 layouts, 3 appearance sliders, gallery import/delete/fallback, reload/new-tab persistence',flush=True)
