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
    result=call('WebDriver:TakeScreenshot',{'id':None,'highlights':[],'full':False,'scroll':False});Path(f'/tmp/qa/{name}.png').write_bytes(base64.b64decode(result['value']))
def opennew():
    context('content');before=set(call('WebDriver:GetWindowHandles'));context('chrome')
    until("let {AboutNewTab}=ChromeUtils.importESModule('resource:///modules/AboutNewTab.sys.mjs');return AboutNewTab.newTabURL.startsWith('moz-extension:');")
    js("let {AboutNewTab}=ChromeUtils.importESModule('resource:///modules/AboutNewTab.sys.mjs');gBrowser.selectedTab=gBrowser.addTab(AboutNewTab.newTabURL,{triggeringPrincipal:Services.scriptSecurityManager.getSystemPrincipal()});return true;")
    context('content');after=set(call('WebDriver:GetWindowHandles'));created=after-before;assert len(created)==1;call('WebDriver:SwitchToWindow',{'handle':created.pop(),'focus':True})
    until("return location.protocol==='moz-extension:'&&window.innerWidth>400&&window.innerHeight>480&&!!document.querySelector('.container')&&document.querySelector('#time').textContent!=='--:--';")
def detect_install(path,temporary=False):
    context('chrome');result=asyncjs("""let done=arguments[arguments.length-1];(async()=>{let {AddonManager}=ChromeUtils.importESModule('resource://gre/modules/AddonManager.sys.mjs');let {FileUtils}=ChromeUtils.importESModule('resource://gre/modules/FileUtils.sys.mjs');let file=new FileUtils.File(%s);let addon=%s;done({id:addon.id,version:addon.version,active:addon.isActive,signature:addon.signedState,temporary:addon.temporarilyInstalled});})().catch(e=>done({error:String(e)}));"""%(json.dumps(path), 'await AddonManager.installTemporaryAddon(file)' if temporary else 'await (await AddonManager.getInstallForFile(file)).install()'))
    print('addon',result,flush=True);assert result.get('active') and result.get('id')=='custom_new_tab@example.com',result;return result

def click(selector):js(f"document.querySelector({json.dumps(selector)}).click();return true;")
def tab(section):click(f'[data-settings-tab={section}]');until(f"return !document.querySelector('[data-settings-section={section}]').hidden;")
def slider(id,value,change=True):js(f"let n=document.getElementById('{id}');n.value='{value}';n.dispatchEvent(new Event('input',{{bubbles:true}}));{ 'n.dispatchEvent(new Event(\'change\',{bubbles:true}));' if change else '' }return true;")
def commit_slider(id):js(f"document.getElementById('{id}').dispatchEvent(new Event('change',{{bubbles:true}}));return true;")
def set_toggle(id,value):js(f"let n=document.getElementById('{id}');n.checked={'true' if value else 'false'};n.dispatchEvent(new Event('change',{{bubbles:true}}));return true;")
def import_images(rows,invalid=False):
    result=asyncjs("""let done=arguments[arguments.length-1];(async()=>{let dt=new DataTransfer();for(const [name,color] of %s){let c=document.createElement('canvas');c.width=640;c.height=360;let ctx=c.getContext('2d');ctx.fillStyle=color;ctx.fillRect(0,0,c.width,c.height);ctx.fillStyle='#eee';ctx.fillRect(120,50,80,40);let blob=await new Promise(r=>c.toBlob(r,'image/png'));dt.items.add(new File([blob],name,{type:'image/png'}));}%slet i=document.querySelector('#custom-background');i.files=dt.files;i.dispatchEvent(new Event('change',{bubbles:true}));done(true);})().catch(e=>done(String(e)));"""%(json.dumps(rows), "dt.items.add(new File(['bad'],'bad.txt',{type:'text/plain'}));" if invalid else ''))
    assert result is True,result

def bg_pixel():
    result=asyncjs("""let done=arguments[arguments.length-1],raw=document.body.style.backgroundImage,url=raw.slice(5,-2),i=new Image();i.onload=()=>{let c=document.createElement('canvas');c.width=i.naturalWidth;c.height=i.naturalHeight;let ctx=c.getContext('2d');ctx.drawImage(i,0,0);done({width:i.naturalWidth,height:i.naturalHeight,pixel:[...ctx.getImageData(20,20,1,1).data]});};i.onerror=()=>done({error:'wallpaper load failed'});i.src=url;""");return result

def form(name,url):js(f"document.getElementById('shortcut-name').value={json.dumps(name)};document.getElementById('shortcut-url').value={json.dumps(url)};document.getElementById('shortcut-form').requestSubmit();return true;")
def links():return js("return [...document.querySelectorAll('.custom-tabs a')].map(e=>[e.textContent,e.getAttribute('href')]);")

print(recv(),flush=True);call('WebDriver:NewSession',{'capabilities':{'alwaysMatch':{'acceptInsecureCerts':False}}});context('chrome');js('window.maximize();return true;');time.sleep(.5)
if compact:
    a=detect_install('/tmp/qa/update.xpi',True);assert a['version']=='1.2.0' and a['temporary'],a
    opennew();until("return document.body.dataset.style==='classic'&&document.documentElement.dataset.backgroundReady==='true';",True,20)
    click('#settings-btn');until("return document.getElementById('settings-panel').open;")
    q=js("let r=document.getElementById('settings-panel').getBoundingClientRect(),scroll=document.querySelector('.settings-scroll'),p=document.getElementById('appearance-preview').getBoundingClientRect();return {viewport:[innerWidth,innerHeight],rect:[r.x,r.y,r.width,r.height],scroll:[scroll.scrollHeight,scroll.clientHeight],preview:[p.width,p.height]};")
    print('compact settings',q,flush=True);assert q['viewport'][0]<=760 and q['rect'][0]>=0 and q['rect'][1]>=0 and q['rect'][0]+q['rect'][2]<=q['viewport'][0]+1 and q['rect'][1]+q['rect'][3]<=q['viewport'][1]+1 and q['preview'][1]>=100 and q['scroll'][0]>q['scroll'][1],q
    slider('background-blur-slider',17,False);until("return getComputedStyle(document.querySelector('.preview-wallpaper')).filter;",'blur(5.95px)');commit_slider('background-blur-slider');click('[data-style-option=editorial]');until("return document.body.dataset.style;",'editorial');screenshot('1.2-compact-settings');click('#settings-done')
    q=js("let r=document.querySelector('.container').getBoundingClientRect(),tabs=document.querySelector('.custom-tabs');return {viewport:[innerWidth,innerHeight],rect:[r.x,r.y,r.width,r.height],cols:getComputedStyle(tabs).gridTemplateColumns.split(' ').length};")
    assert q['cols']==2 and q['rect'][0]>=0 and q['rect'][1]>=0 and q['rect'][0]+q['rect'][2]<=q['viewport'][0]+1 and q['rect'][1]+q['rect'][3]<=q['viewport'][1]+1,q
    screenshot('1.2-compact-editorial');print('QA_PASS_1_2_COMPACT',flush=True);raise SystemExit(0)

# First run the actual signed 1.1 release, create only synthetic old state, then
# update that exact extension identity in the disposable profile.
a=detect_install('/tmp/qa/original.xpi');assert a['version']=='1.1.0' and a['signature']>0,a
opennew();until("return document.body.dataset.style==='classic'&&document.querySelectorAll('#settings-backgrounds button').length===6;");click('#settings-btn');until("return document.querySelector('#settings-panel').open;");form('Migration QA','example.invalid/qa');until("return document.querySelectorAll('.custom-tabs a').length;",6)
click('[data-style-option=zenless]');until("return document.body.dataset.style;",'zenless')
for id,value,code,expected in [('blur-slider',29,"return getComputedStyle(document.querySelector('.container')).backdropFilter;",'blur(29px)'),('dim-slider',35,"return getComputedStyle(document.body,'::before').opacity;",'0.35'),('transparency-slider',45,"return getComputedStyle(document.querySelector('.container')).backgroundColor;",'rgba(22, 25, 24, 0.55)')]:
    slider(id,value);until(code,expected)
import_images([['Migrated QA blue.png','#167bc1']]);until("return document.querySelectorAll('#settings-gallery [data-wallpaper-id]').length;",1,20)
js("document.querySelector('#settings-gallery').scrollIntoView();return true;");until("return document.querySelector('#settings-gallery img').naturalWidth===640;")
click('#settings-gallery [data-wallpaper-id]');until("return document.body.style.backgroundImage.includes('blob:');");until("return document.querySelector('#settings-gallery [data-wallpaper-id]').getAttribute('aria-pressed');",'true')
old_id=js("return document.querySelector('#settings-gallery [data-wallpaper-id]').dataset.wallpaperId;");q=bg_pixel();assert q['pixel'][2]>150 and q['width']==640,q
print('signed 1.1 synthetic gallery and settings ready',flush=True)
click('#settings-done')
a=detect_install('/tmp/qa/update-test.xpi',True);assert a['version']=='1.2.0' and a['temporary'],a
opennew();until("return document.documentElement.dataset.backgroundReady==='true'&&document.body.style.backgroundImage.includes('blob:');",True,25)
# The QA-only stub delays local image decode and records every actual animation
# frame. All pre-ready frames must be neutral and never the bundled default.
until("return window.wrappedJSObject.__qaPaintFrames.some(x=>x.ready);")
frames=js("return window.wrappedJSObject.__qaPaintFrames;");assert isinstance(frames,list) and len(frames)>=2,frames
assert js("return window.wrappedJSObject.__qaDecodeDelays;")>=1
assert all(x['image']=='none' for x in frames if not x['ready']) and any(x['ready'] and x['image']=='blob' for x in frames),frames
assert not any(x['image']=='bundled' for x in frames),frames
print('first-paint native frames',{'neutral':sum(not x['ready'] for x in frames),'ready':sum(x['ready'] for x in frames),'wrong':0},flush=True)
q=bg_pixel();assert q['width']==640 and q['pixel'][2]>150,q
state_info=js("return {style:document.body.dataset.style,links:document.querySelectorAll('.custom-tabs a').length,blur:getComputedStyle(document.querySelector('.container')).backdropFilter,dim:getComputedStyle(document.body,'::before').opacity,card:getComputedStyle(document.querySelector('.container')).backgroundColor,clock:!document.querySelector('#time').hidden,weather:!document.querySelector('#weather').hidden,calendar:!document.querySelector('#calendar-widget').hidden,notes:!document.querySelector('#notes-widget').hidden,banner:document.querySelector('#banner-text').textContent};")
assert state_info=={'style':'zenless','links':6,'blur':'blur(29px)','dim':'0.35','card':'rgba(22, 25, 24, 0.55)','clock':True,'weather':True,'calendar':False,'notes':False,'banner':'Kobollt · Firefox'},state_info
assert js("return document.querySelector('.custom-tabs a:last-child').textContent;")=='Migration QA'
until("return document.querySelectorAll('#settings-gallery [data-wallpaper-id]').length;",1,15);assert js("return document.querySelector('#settings-gallery [data-wallpaper-id]').dataset.wallpaperId;")==old_id
print('1.1 migration preserved all old appearance/links and actual gallery blob',state_info,flush=True)
click('#settings-btn');until("return document.querySelector('#settings-panel').open;")
q=js("let card=document.querySelector('.container').getBoundingClientRect(),panel=document.querySelector('#settings-panel').getBoundingClientRect();return {cardRight:card.right,sheetLeft:panel.left,preview:getComputedStyle(document.getElementById('preview-wallpaper')).backgroundImage.startsWith('url(\\\"blob:')};")
assert q['cardRight']<=q['sheetLeft'] and q['preview'],q
# Input without change (not persisted yet) updates the actual page AND miniature.
slider('blur-slider',12,False);until("return getComputedStyle(document.querySelector('.container')).backdropFilter;",'blur(12px)');until("return getComputedStyle(document.querySelector('.preview-card')).backdropFilter;",'blur(5.4px)')
slider('background-blur-slider',18,False);until("return getComputedStyle(document.querySelector('#wallpaper-blur-layer')).filter;",'blur(18px)');until("return getComputedStyle(document.querySelector('.preview-wallpaper')).filter;",'blur(6.3px)')
slider('dim-slider',50,False);until("return getComputedStyle(document.body,'::before').opacity;",'0.5');until("return getComputedStyle(document.querySelector('.preview-dim')).opacity;",'0.5')
slider('transparency-slider',25,False);until("return getComputedStyle(document.querySelector('.container')).backgroundColor;",'rgba(22, 25, 24, 0.75)');until("return getComputedStyle(document.querySelector('.preview-card')).backgroundColor;",'rgba(22, 25, 24, 0.75)')
for id in ['blur-slider','background-blur-slider','dim-slider','transparency-slider']:commit_slider(id)
print('live preview controls validated',q,flush=True);screenshot('1.2-live-preview')
click('[data-style-option=classic]');until("return document.body.dataset.style;",'classic');click('[data-style-option=zenless]');until("return document.body.dataset.style;",'zenless');assert js("return getComputedStyle(document.querySelector('.container'),'::after').content;")=='none'
click('[data-style-option=editorial]');until("return document.body.dataset.style;",'editorial');assert js("return getComputedStyle(document.querySelector('.container')).display==='grid';")
click('#settings-done');screenshot('1.2-editorial');click('#settings-btn');tab('widgets');set_toggle('show-clock',False);until("return document.querySelector('#time').hidden&&document.querySelector('#date').hidden;");set_toggle('show-calendar',True);set_toggle('show-notes',True);until("return !document.querySelector('#widget-area').hidden&&!document.querySelector('#calendar-widget').hidden&&!document.querySelector('#notes-widget').hidden;")
assert js("return document.querySelectorAll('#calendar-grid .today').length;")==1
assert js("return getComputedStyle(document.querySelector('.custom-tabs')).gridTemplateColumns.split(' ').length;")==3
old_month=js("return document.querySelector('#calendar-title').textContent;");click('#calendar-next');assert js("return document.querySelector('#calendar-title').textContent;")!=old_month;click('#calendar-prev');until("return document.querySelector('#calendar-title').textContent;",old_month)
js("let n=document.querySelector('#banner-input');n.value='QA · Local banner';n.dispatchEvent(new Event('input',{bubbles:true}));n.dispatchEvent(new Event('change',{bubbles:true}));return true;");until("return document.querySelector('#banner-text').textContent;",'QA · Local banner');click('#settings-done')
js("let n=document.querySelector('#notes-text');n.value='Synthetic private note';n.dispatchEvent(new Event('input',{bubbles:true}));return true;");until("return document.querySelector('#notes-count').textContent;",'22 / 2000');screenshot('1.2-widgets')
click('#settings-btn');tab('widgets')
# Weather stub records only query classes / synthetic city; no secret is logged.
js("let n=document.querySelector('#weather-mode');n.value='manual';n.dispatchEvent(new Event('change',{bubbles:true}));return true;");until("return !document.querySelector('#weather-city-form').hidden;")
js("document.querySelector('#weather-city').value='QA City';document.querySelector('#weather-city-form').requestSubmit();return true;");until("return document.querySelector('#weather').textContent.includes('QA City');");until("return window.wrappedJSObject.__qaWeatherQueries.at(-1);",'QA City')
js("let n=document.querySelector('#weather-mode');n.value='automatic';n.dispatchEvent(new Event('change',{bubbles:true}));return true;");until("return window.wrappedJSObject.__qaWeatherQueries.at(-1);",'auto:ip')
set_toggle('show-weather',False);until("return document.querySelector('#weather').hidden;");count=js("return window.wrappedJSObject.__qaWeatherQueries.length;");js("let n=document.querySelector('#weather-mode');n.value='manual';n.dispatchEvent(new Event('change',{bubbles:true}));return true;");time.sleep(.4);assert js("return window.wrappedJSObject.__qaWeatherQueries.length;")==count
print('manual city, optional IP automatic, and hidden weather suppressing requests passed',flush=True)
# Updated shortcut and gallery actions still work after schema migration.
tab('shortcuts');form('New QA','https://example.invalid/new');until("return document.querySelectorAll('.custom-tabs a').length;",7);form('Bad','javascript:alert(1)');until("return document.querySelector('#shortcut-message').dataset.error;",'true');assert len(links())==7
click('#shortcut-list li:last-child [data-action=up]');until("return document.querySelector('.custom-tabs a:nth-last-child(2)').textContent;",'New QA');click('#shortcut-list li:nth-last-child(2) [data-action=remove]');until("return document.querySelectorAll('.custom-tabs a').length;",6)
tab('wallpapers');import_images([['Second QA red.png','#d33a49']],True);until("return document.querySelectorAll('#settings-gallery [data-wallpaper-id]').length;",2,20);until("return document.querySelector('#background-message').textContent.includes('1 imported')&&document.querySelector('#background-message').textContent.includes('1 not imported');")
previous_bg=js("return document.body.style.backgroundImage;")
click('#settings-gallery [aria-label^="Second QA red.png"]');until("return document.querySelector('#settings-gallery [aria-label^=\\\"Second QA red.png\\\"]').getAttribute('aria-pressed');",'true');until("return document.body.style.backgroundImage!=="+json.dumps(previous_bg)+"&&document.body.style.backgroundImage.includes('blob:');",True,20);q=bg_pixel();assert q['pixel'][0]>150 and q['pixel'][2]<120,q
click('#settings-gallery [aria-label="Remove Second QA red.png"]');until("return document.querySelectorAll('#settings-gallery [data-wallpaper-id]').length;",1);until("return document.body.style.backgroundImage.includes('background4.jpg');",True,20)
click('#settings-gallery [data-wallpaper-id]');until("return document.body.style.backgroundImage.includes('blob:')&&document.querySelector('#settings-gallery [data-wallpaper-id]').getAttribute('aria-pressed')==='true';",True,20);time.sleep(1.7);click('#settings-done')
call('WebDriver:Refresh',{});until("return document.documentElement.dataset.backgroundReady==='true'&&document.body.style.backgroundImage.includes('blob:')&&document.querySelector('#notes-text').value==='Synthetic private note';",True,25)
state_info=js("return {style:document.body.dataset.style,cardBlur:getComputedStyle(document.querySelector('.container')).backdropFilter,bgBlur:getComputedStyle(document.querySelector('#wallpaper-blur-layer')).filter,dim:getComputedStyle(document.body,'::before').opacity,card:getComputedStyle(document.querySelector('.container')).backgroundColor,clock:document.querySelector('#time').hidden,weather:document.querySelector('#weather').hidden,calendar:!document.querySelector('#calendar-widget').hidden,notes:!document.querySelector('#notes-widget').hidden,banner:document.querySelector('#banner-text').textContent};")
assert state_info=={'style':'editorial','cardBlur':'blur(12px)','bgBlur':'blur(18px)','dim':'0.5','card':'rgba(22, 25, 24, 0.75)','clock':True,'weather':True,'calendar':True,'notes':True,'banner':'QA · Local banner'},state_info
assert js("return window.wrappedJSObject.__qaWeatherQueries.length;")==0
opennew();until("return document.documentElement.dataset.backgroundReady==='true'&&document.body.style.backgroundImage.includes('blob:')&&document.querySelector('#notes-text').value==='Synthetic private note';",True,25)
assert js("return document.querySelector('#time').hidden&&document.querySelector('#weather').hidden&&document.querySelector('#banner-text').textContent==='QA · Local banner';")
# Capture representative designs on the original bundled wallpaper without
# any real user's profile or private settings. Reset only this fixture.
click('#settings-btn');tab('wallpapers');click('#settings-backgrounds [data-wallpaper-file="background4.jpg"]');until("return document.body.style.backgroundImage.includes('background4.jpg');",True,20)
tab('widgets');set_toggle('show-clock',True);set_toggle('show-weather',True);set_toggle('show-calendar',False);set_toggle('show-notes',False)
js("let n=document.querySelector('#banner-input');n.value='Kobollt · Firefox';n.dispatchEvent(new Event('input',{bubbles:true}));n.dispatchEvent(new Event('change',{bubbles:true}));return true;")
until("return document.querySelector('#banner-text').textContent;",'Kobollt · Firefox')
tab('shortcuts');click('#shortcut-list li:last-child [data-action=remove]');until("return document.querySelectorAll('.custom-tabs a').length;",5)
tab('appearance');click('#appearance-reset');until("return getComputedStyle(document.querySelector('.container')).backdropFilter;",'blur(18px)');click('[data-style-option=classic]');until("return document.body.dataset.style;",'classic');click('#settings-done');screenshot('1.2-classic-default')
click('#settings-btn');tab('appearance');click('[data-style-option=zenless]');until("return document.body.dataset.style;",'zenless');click('#settings-done');screenshot('1.2-zenless-default')
click('#settings-btn');tab('appearance');click('[data-style-option=editorial]');until("return document.body.dataset.style;",'editorial');click('#settings-done');screenshot('1.2-editorial-default')
click('#settings-btn');tab('appearance');screenshot('1.2-settings-default')
print('QA_PASS_1_2_DESKTOP: signed 1.1 migration, neutral pre-paint, live preview, layouts/widgets, weather stub, URLs and gallery, persistence',flush=True)
