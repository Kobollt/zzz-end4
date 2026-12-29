import json, socket, time, sys
from pathlib import Path

def connect():
    for _ in range(120):
        try: return socket.create_connection(('127.0.0.1', 2828), 0.3)
        except OSError: time.sleep(.2)
    raise RuntimeError('Firefox Marionette not reachable')

s=connect(); s.settimeout(15); f=s.makefile('rb'); i=0

def recv():
    n=b''
    while True:
        c=f.read(1)
        if c==b':': break
        if not c: raise RuntimeError('Marionette closed')
        n+=c
    return json.loads(f.read(int(n)))

def call(method, params=None):
    global i
    i+=1
    p=json.dumps([0,i,method,params or {}]).encode();s.sendall(str(len(p)).encode()+b':'+p)
    r=recv()
    if r[2]: raise RuntimeError(str(r[2]))
    return r[3]

def js(source):
    r=call('WebDriver:ExecuteScript',{'script':source,'args':[],'newSandbox':True,'sandbox':'default','line':0,'filename':'qa.js'})
    return r.get('value', r)

print(recv());call('WebDriver:NewSession',{'capabilities':{'alwaysMatch':{'acceptInsecureCerts':False}}});call('Marionette:SetContext',{'value':'chrome'})
def async_js(source):
    r=call('WebDriver:ExecuteAsyncScript',{'script':source,'args':[],'newSandbox':True,'sandbox':'default','line':0,'filename':'qa.js'})
    return r.get('value',r)

if Path('/tmp/qa/competing-theme.xpi').exists():
    result=async_js("""let done=arguments[arguments.length-1];(async()=>{let {AddonManager}=ChromeUtils.importESModule('resource://gre/modules/AddonManager.sys.mjs');let {FileUtils}=ChromeUtils.importESModule('resource://gre/modules/FileUtils.sys.mjs');let f=new FileUtils.File('/tmp/qa/competing-theme.xpi');let install=await AddonManager.getInstallForFile(f);let addon=await install.install();await addon.enable();done({id:addon.id,active:addon.isActive});})().catch(e=>done({error:String(e)}));""")
    assert result.get('active'), result;print('competing theme',result)
    time.sleep(.8)
    # Synthetic bookmark toolbar items include an ordinary imported separator.
    result=async_js("""let done=arguments[arguments.length-1];(async()=>{let p=PlacesUtils.bookmarks;await p.insert({parentGuid:p.toolbarGuid,title:'Synthetic bookmark',url:'http://127.0.0.1:8888/'});await p.insert({parentGuid:p.toolbarGuid,type:p.TYPE_SEPARATOR});await p.insert({parentGuid:p.toolbarGuid,title:'Another bookmark',url:'http://127.0.0.1:8888/two'});setToolbarVisibility(document.getElementById('PersonalToolbar'),true);done(true);})().catch(e=>done(String(e)));""")
    assert result is True,result;time.sleep(.8)
    competing=js("""let root=getComputedStyle(document.documentElement),body=getComputedStyle(document.body),bar=getComputedStyle(document.getElementById('PersonalToolbar'));return {image:body.backgroundImage,toolbar:bar.backgroundColor,separator:root.getPropertyValue('--chrome-content-separator-color').trim(),accent:root.getPropertyValue('--color-accent-primary').trim(),popup:root.getPropertyValue('--panel-background-color').trim(),bookmarkHeight:document.getElementById('PersonalToolbar').getBoundingClientRect().height,bookmarkColor:getComputedStyle(document.querySelector('#PlacesToolbarItems > .bookmark-item')).color,separatorColor:getComputedStyle(document.querySelector('#PlacesToolbarItems > toolbarseparator')).color};""");print('competing toolbar',competing)
    assert competing['image']=='none' and competing['toolbar']=='rgb(19, 20, 18)' and competing['separator']=='#474745' and competing['accent']=='#becab8' and competing['popup']=='#1f201e' and competing['bookmarkColor']=='rgb(228, 226, 223)' and competing['separatorColor']=='rgb(71, 71, 69)' and competing['bookmarkHeight']>20,competing
if Path('/tmp/qa/startup-phase').exists():
    for _ in range(50):
        state=js("""let {AboutNewTab}=ChromeUtils.importESModule('resource:///modules/AboutNewTab.sys.mjs');let b=gBrowser.selectedBrowser;return {urlMatches:b.currentURI.spec===AboutNewTab.newTabURL,extensionURL:AboutNewTab.newTabURL.startsWith('moz-extension:'),homepageMatches:Services.prefs.getStringPref('browser.startup.homepage')===AboutNewTab.newTabURL,uriKind:b.currentURI.scheme,startup:Services.prefs.getIntPref('browser.startup.page'),tabs:gBrowser.tabs.length};""")
        if state['urlMatches'] and state['extensionURL']:break
        time.sleep(.2)
    print('startup',state);assert state['urlMatches'] and state['extensionURL'] and state['homepageMatches'] and state['startup']==1 and state['tabs']==1,state
    print('QA_PASS_FIREFOX_CUSTOM_STARTUP');sys.exit(0)
print('chrome ready')
for _ in range(30):
    d=js('''return {tabs:document.getElementById('tabbrowser-tabs')?.getBoundingClientRect().height, css:getComputedStyle(document.documentElement).getPropertyValue('--zzz-surface').trim(),url:getComputedStyle(document.getElementById('urlbar-input')).fontFamily};''')
    if d['tabs'] and d['css']: break
    time.sleep(.3)
print('base',d);assert d['tabs']>20 and d['css']=='#131412' and 'JetBrains' in d['url'],d
# Hover an inactive, already-loaded local page. Native thumbnail capture must
# produce actual page pixels, and the long title must wrap rather than clip.
preview_title='Synthetic tab preview with a deliberately long title that wraps naturally across multiple lines in Firefox'
Path('/tmp/qa/site/preview.html').write_text('<!doctype html><meta charset=utf-8><title>'+preview_title+'</title><style>body{margin:0;background:#e42361}div{width:50vw;height:100vh;background:#147bc0}</style><div></div>')
js("window.zzzQaBefore=gBrowser.selectedTab;window.zzzQaPreview=gBrowser.addTab('http://127.0.0.1:8888/preview.html',{triggeringPrincipal:Services.scriptSecurityManager.getSystemPrincipal()});gBrowser.selectedTab=window.zzzQaPreview;gBrowser.selectedTab.focus();return true;")
for _ in range(50):
    if js("return gBrowser.selectedTab===window.zzzQaPreview&&gBrowser.selectedTab.label.startsWith('Synthetic tab preview');"):break
    time.sleep(.2)
assert js("return gBrowser.selectedTab.label;")==preview_title
js("gBrowser.selectedTab=window.zzzQaBefore;gBrowser.selectedTab.focus();document.getElementById('tabbrowser-arrowscrollbox').scrollByPixels(100000,true);return true;")
time.sleep(1)
coords=js("let r=window.zzzQaPreview.getBoundingClientRect();return [Math.floor(r.x+r.width/2),Math.floor(r.y+r.height/2)]")
print('hover point',coords,js('return [window.outerWidth,window.innerWidth,window.zzzQaPreview.hidden,window.zzzQaPreview.selected]'),flush=True)
call('WebDriver:PerformActions',{'actions':[{'type':'pointer','id':'mouse','parameters':{'pointerType':'mouse'},'actions':[{'type':'pointerMove','duration':150,'x':coords[0],'y':coords[1],'origin':'viewport'}]}]})
preview_measure="""let p=document.getElementById('tab-preview-panel'),t=p?.querySelector('.tab-preview-title'),c=p?.querySelector('.tab-preview-thumbnail-container'),cv=c?.querySelector('canvas'),s=t?getComputedStyle(t):null,ct=cv?.getContext('2d');return {pref:Services.prefs.getBoolPref('browser.tabs.hoverPreview.showThumbnails'),state:p?.state,title:t?.textContent,titleHeight:t?.getBoundingClientRect().height,lineHeight:s?.lineHeight,clamp:s?.webkitLineClamp,wrap:s?.whiteSpace,hidden:c?.classList.contains('hide-thumbnail'),canvas:cv?[cv.width,cv.height,cv.getBoundingClientRect().width,cv.getBoundingClientRect().height]:null,pixels:ct?[Array.from(ct.getImageData(cv.width/4,cv.height/2,1,1).data),Array.from(ct.getImageData(cv.width*3/4,cv.height/2,1,1).data)]:null};"""
for _ in range(60):
    q=js(preview_measure)
    if q['state']=='open' and q['title']==preview_title and q['canvas'] and q['canvas'][2]>200 and q['pixels'] and q['pixels'][0]!=q['pixels'][1]:break
    time.sleep(.2)
print('native hover preview',q,flush=True)
assert q['pref'] and q['state']=='open' and q['title']==preview_title and not q['hidden'] and q['canvas'][2]>200 and q['canvas'][3]>80,q
assert q['clamp']=='3' and q['wrap']=='normal' and q['titleHeight']>float(q['lineHeight'].removesuffix('px'))*1.9,q
assert q['pixels'][0]!=q['pixels'][1] and all(x[-1]==255 for x in q['pixels']),q
js("document.getElementById('tab-preview-panel').hidePopup();gBrowser.removeTab(window.zzzQaPreview);return true;")
time.sleep(.3)


# Start with a sparse tab strip and grow to 12, 13 and 30.
density_measure="""let a=document.getElementById('tabbrowser-arrowscrollbox'), b=a.shadowRoot.querySelector('[part=scrollbox]'), t=gBrowser.selectedTab, tabs=[...gBrowser.tabs].filter(n=>!n.pinned&&!n.hidden), o=tabs.find(n=>n!==t), r=b.getBoundingClientRect();return {overflow:a.overflowing,count:tabs.length,ready:tabs.filter(n=>n.hasAttribute('fadein')&&n.getBoundingClientRect().width>40).length,outer:window.outerWidth,box:b.clientWidth,host:a.getBoundingClientRect().width,range:b.scrollWidth-b.clientWidth,active:t.getBoundingClientRect().width,inactive:o?.getBoundingClientRect().width,activeMin:getComputedStyle(t).minWidth,slot:getComputedStyle(t).getPropertyValue('--zzz-tab-slot'),arrows:[a.shadowRoot.getElementById('scrollbutton-up').getBoundingClientRect().width,a.shadowRoot.getElementById('scrollbutton-down').getBoundingClientRect().width],shown:tabs.filter(n=>{let x=n.getBoundingClientRect();return x.left>=r.left-3&&x.right<=r.right+3}).length,scroll:b.scrollLeft};"""
def settle(n):
    for _ in range(60):
        d=js(density_measure)
        if d['count']==n and d['ready']==n and d['active']>40 and d['inactive']>40 and d['arrows']==[0,0]:break
        time.sleep(.2)
    time.sleep(1.5)
    d=js(density_measure); print(n,d,flush=True);assert d['ready']==n,d;return d
def grow(n):
    js(f"while(gBrowser.tabs.length<{n})gBrowser.addTab('about:blank',{{triggeringPrincipal:Services.scriptSecurityManager.getSystemPrincipal(),skipAnimation:true}});gBrowser.selectedTab.focus();return true;")
    return settle(n)
# Test native edge flags plus the scoped shadow-tree mask, not a mock.
fade_measure="""let a=document.getElementById('tabbrowser-arrowscrollbox'), b=a.shadowRoot.querySelector('[part=scrollbox]'), st=getComputedStyle(b);return {overflow:a.hasAttribute('overflowing'),atStart:a.hasAttribute('scrolledtostart'),atEnd:a.hasAttribute('scrolledtoend'),start:st.getPropertyValue('--zzz-tab-fade-start').trim(),end:st.getPropertyValue('--zzz-tab-fade-end').trim(),mask:st.maskImage,indicators:[...a.shadowRoot.querySelectorAll('spacer[part]')].map(e=>[getComputedStyle(e).display,e.getBoundingClientRect().width]),scroll:b.scrollLeft,range:b.scrollWidth-b.clientWidth};"""
def assert_fade(start,end,overflow=True):
    for _ in range(50):
        q=js(fade_measure)
        if q['atStart']==start and q['atEnd']==end and q['overflow']==overflow and q['start']==('0px' if start else '24px') and q['end']==('0px' if end else '24px'): break
        time.sleep(.15)
    print('fade',q,flush=True)
    assert q['atStart']==start and q['atEnd']==end and q['overflow']==overflow,q
    assert q['start']==('0px' if start else '24px') and q['end']==('0px' if end else '24px'),q
    assert q['indicators']==[['none',0],['none',0]],q
    assert ('linear-gradient' in q['mask'])==overflow,q
    if overflow:
        assert ('24px' in q['mask']),q
    return q

d=grow(3);assert d['range']<=2 and d['active']<=max(196,d['box']/12+26),d
assert_fade(True,True,False)
d=grow(12);
if d['box']>=888: assert d['range']<=3 and d['shown']==12,d
d=grow(13); assert d['range']>20,d

# Real tab strip with a large local collection: each tab persists and native scroll can expose it.
d=js('''while(gBrowser.tabs.length<30) gBrowser.addTab('about:blank',{triggeringPrincipal:Services.scriptSecurityManager.getSystemPrincipal(),skipAnimation:true}); gBrowser.selectedTab=gBrowser.tabs[gBrowser.tabs.length-1]; return {count:gBrowser.tabs.length,pref:Services.prefs.getBoolPref('browser.fullscreen.autohide'),vertical:Services.prefs.getBoolPref('sidebar.verticalTabs'),hidden:[...gBrowser.tabs].filter(t=>t.hidden).length};''')
assert d['count']>=20 and not d['pref'] and not d['vertical'] and not d['hidden'],d;print('tabs',d)
time.sleep(1)
# Check actual scrollbox shadow parts and active tab geometry.
measure = """let a=document.getElementById('tabbrowser-arrowscrollbox'), b=a.shadowRoot.querySelector('[part=scrollbox]'), t=gBrowser.selectedTab, others=[...gBrowser.tabs].filter(n=>n!==t && !n.pinned && !n.hidden);let r=b.getBoundingClientRect(),tr=t.getBoundingClientRect();return {overflow:a.hasAttribute('overflowing'),upWidth:a.shadowRoot.getElementById('scrollbutton-up').getBoundingClientRect().width,upVis:getComputedStyle(a.shadowRoot.getElementById('scrollbutton-up')).visibility,downWidth:a.shadowRoot.getElementById('scrollbutton-down').getBoundingClientRect().width,active:tr.width,inactive:others[0].getBoundingClientRect().width,up:getComputedStyle(a.shadowRoot.getElementById('scrollbutton-up')).display,down:getComputedStyle(a.shadowRoot.getElementById('scrollbutton-down')).display,scroll:b.scrollLeft,range:b.scrollWidth-b.clientWidth,visible:tr.left>=r.left-3&&tr.right<=r.right+3};"""
for _ in range(50):
    d=js(measure)
    if d['overflow'] and d['active']>=94 and d['upWidth']==0 and d['visible']: break
    time.sleep(.2)
print('overflow selected',d);assert d['overflow'] and d['active']>=d['inactive']+20 and d['upWidth']==0 and d['downWidth']==0 and d['range']>0 and d['visible'],d
js("let a=document.getElementById('tabbrowser-arrowscrollbox');a.scrollByPixels(-100000,true);return true;");time.sleep(1.3)
js("gBrowser.selectedTab=gBrowser.tabs[0];gBrowser.selectedTab.focus();return true;")
for _ in range(50):
    d=js(measure)
    if d['visible'] and d['scroll']<5 and d['active']>=d['inactive']+20: break
    time.sleep(.2)
print('selection scroll start',d);assert d['visible'] and d['scroll']<5 and d['active']>=d['inactive']+20,d
assert_fade(True,False)
js("let a=document.getElementById('tabbrowser-arrowscrollbox');for(let i=0;i<4;i++)a.dispatchEvent(new WheelEvent('wheel',{deltaX:90,deltaMode:0,bubbles:true,cancelable:true}));return true;");time.sleep(1.0)
d=js(measure);print('native scroll',d);assert d['scroll']>50,d
assert_fade(False,False)
js("let a=document.getElementById('tabbrowser-arrowscrollbox');a.scrollByPixels(100000,true);return true;");time.sleep(1.3)
js("gBrowser.selectedTab=gBrowser.tabs[gBrowser.tabs.length-1];return true;")
for _ in range(50):
    d=js(measure)
    if d['visible'] and d['scroll']>50 and d['active']>=d['inactive']+20: break
    time.sleep(.2)
print('selection scroll end',d);assert d['visible'] and d['scroll']>50,d
assert_fade(False,True)

js("gBrowser.selectedTab=gBrowser.addTab('http://127.0.0.1:8888/',{triggeringPrincipal:Services.scriptSecurityManager.getSystemPrincipal()});return true;");time.sleep(1)
js("document.getElementById('tabbrowser-arrowscrollbox').scrollByPixels(100000,true);return true;")
for _ in range(50):
    d=js(measure)
    if d['visible'] and d['active']>=94: break
    time.sleep(.2)
assert d['visible'] and d['active']>=94,d

d=js('''let tab=gBrowser.selectedTab;let bg=tab.querySelector('.tab-background');return {background:getComputedStyle(bg).backgroundColor,width:tab.getBoundingClientRect().width, menu:getComputedStyle(document.getElementById('PanelUI-button')).display, security:getComputedStyle(document.getElementById('tracking-protection-icon-container')).display, label:getComputedStyle(tab.querySelector('.tab-label')).color, url:getComputedStyle(document.getElementById('urlbar-input')).color};'''); print('selected',d);assert d['width']>=70 and d['menu']!='none' and d['label']=='rgb(222, 229, 216)' and d['url']=='rgb(228, 226, 223)',d
# Open actual native menu and inspect styling plus meaningful retained menu items.
coords=js("let r=gBrowser.selectedTab.getBoundingClientRect();return [Math.floor(r.x+r.width/2),Math.floor(r.y+r.height/2)]")
call('WebDriver:PerformActions',{'actions':[{'type':'pointer','id':'mouse','parameters':{'pointerType':'mouse'},'actions':[{'type':'pointerMove','duration':0,'x':coords[0],'y':coords[1],'origin':'viewport'},{'type':'pointerDown','button':2},{'type':'pointerUp','button':2}]}]})
time.sleep(1.3)
d=js('''let p=document.getElementById('tabContextMenu'), sep=document.getElementById('context_aiSeparator'), close=document.getElementById('context_closeTab');return {state:p.state,sep:getComputedStyle(sep).display,close:getComputedStyle(close).display,menu:getComputedStyle(p).fontFamily,color:getComputedStyle(p).color,width:p.getBoundingClientRect().width, background:getComputedStyle(p).getPropertyValue('--panel-background-color').trim(), itemColor:getComputedStyle(close).color, closeLabel:close.getAttribute('label')};''');print('menu',d); print('menu rows',js('''return [...document.getElementById('tabContextMenu').children].filter(e=>getComputedStyle(e).display!=='none').map(e=>({id:e.id,label:e.getAttribute('label'),child:e.querySelector('label')?.textContent, color:e.querySelector('label')?getComputedStyle(e.querySelector('label')).color:null,display:e.querySelector('label')?getComputedStyle(e.querySelector('label')).display:null}));'''));assert d['state']=='open' and d['sep']=='none' and d['close']!='none' and 'Inter' in d['menu'] and d['width']>180 and d['background']=='#1f201e' and d['itemColor']=='rgb(228, 226, 223)' and d['closeLabel'],d
Path('/tmp/qa/menu-ready').touch()
for _ in range(25):
    if Path('/tmp/qa/menu-shot').exists():break
    time.sleep(.2)
js("document.getElementById('tabContextMenu').hidePopup();return true;")
Path('/tmp/qa/tabs-ready').touch()
for _ in range(25):
    if Path('/tmp/qa/tabs-shot').exists():break
    time.sleep(.2)
# Browser fullscreen (not DOM video fullscreen) must keep chrome at the top.
js("window.fullScreen=true;return true;");time.sleep(.8)
d=js("let r=document.getElementById('TabsToolbar').getBoundingClientRect();return {full:window.fullScreen,y:r.y,height:r.height,collapsed:document.getElementById('TabsToolbar').collapsed};")
print('fullscreen',d);assert d['full'] and d['height']>=30 and d['y']>=-2 and not d['collapsed'],d
js("window.fullScreen=false;return true;");time.sleep(.7)
# A second native right-click on the synthetic web page and actual edit actions.
call('Marionette:SetContext',{'value':'content'})
call('WebDriver:PerformActions',{'actions':[{'type':'pointer','id':'mouse','parameters':{'pointerType':'mouse'},'actions':[{'type':'pointerMove','duration':0,'x':180,'y':100,'origin':'viewport'},{'type':'pointerDown','button':2},{'type':'pointerUp','button':2}]}]})
call('Marionette:SetContext',{'value':'chrome'});time.sleep(.8)
d=js("let m=document.getElementById('contentAreaContextMenu'), sep=document.getElementById('context-sep-screenshots'), save=document.getElementById('context-savepage');return {state:m.state,sep:getComputedStyle(sep).display,save:getComputedStyle(save).display,background:getComputedStyle(m).getPropertyValue('--panel-background-color').trim()};")
for _ in range(20):
    if d['state']=='open': break
    time.sleep(.2)
    d=js("let m=document.getElementById('contentAreaContextMenu'), sep=document.getElementById('context-sep-screenshots'), save=document.getElementById('context-savepage');return {state:m.state,sep:getComputedStyle(sep).display,save:getComputedStyle(save).display,background:getComputedStyle(m).getPropertyValue('--panel-background-color').trim()};")
print('page context',d);assert d['state']=='open' and d['sep']=='none' and d['save']!='none' and d['background']=='#1f201e',d
if Path('/tmp/qa/custom-new-tab.xpi').exists():
    js("document.getElementById('contentAreaContextMenu').hidePopup();return true;")
    addon=async_js("""let done=arguments[arguments.length-1];(async()=>{let {AddonManager}=ChromeUtils.importESModule('resource://gre/modules/AddonManager.sys.mjs');let {FileUtils}=ChromeUtils.importESModule('resource://gre/modules/FileUtils.sys.mjs');let f=new FileUtils.File('/tmp/qa/custom-new-tab.xpi');let install=await AddonManager.getInstallForFile(f);let addon=await install.install();done({id:addon.id,active:addon.isActive,signature:addon.signedState});})().catch(e=>done({error:String(e)}));""")
    print('custom new tab package',addon);assert addon.get('signature',-1)>0 and addon.get('id')=='custom_new_tab@example.com' and addon.get('active'),addon
    time.sleep(.8)
    state=js("""let {AboutNewTab}=ChromeUtils.importESModule('resource:///modules/AboutNewTab.sys.mjs');return {overridden:AboutNewTab.newTabURL.startsWith('moz-extension:'),index:AboutNewTab.newTabURL.endsWith('/index.html')};""")
    print('custom new tab override',state);assert state['overridden'] and state['index'],state
    if Path('/tmp/qa/test-startup').exists():
        js("for (let t of [...gBrowser.tabs]) if(t!==gBrowser.selectedTab) gBrowser.removeTab(t);return true;")
        try: call('Marionette:Quit',{'flags':['eAttemptQuit']})
        except (OSError,RuntimeError): pass
print('QA_PASS_FIREFOX_STYLE')
