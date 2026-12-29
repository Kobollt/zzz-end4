"""Regression test of real Firefox tab popups in a synthetic Wayland profile."""
import json,socket,time
from pathlib import Path
for n in range(120):
 try: s=socket.create_connection(('127.0.0.1',2828),0.3);break
 except OSError: time.sleep(.2)
else: raise RuntimeError('No Marionette')
s.settimeout(15);f=s.makefile('rb');i=0
def recv():
 n=b''
 while True:
  c=f.read(1)
  if c==b':': break
  if not c:raise RuntimeError('closed')
  n+=c
 return json.loads(f.read(int(n)))
def call(method, params=None):
 global i
 i+=1;p=json.dumps([0,i,method,params or {}]).encode();s.sendall(str(len(p)).encode()+b':'+p);r=recv()
 if r[2]:raise RuntimeError(str(r[2]))
 return r[3]
def js(source):
 r=call('WebDriver:ExecuteScript',{'script':source,'args':[],'newSandbox':True,'sandbox':'default','line':0,'filename':'qa.js'});return r.get('value',r)
print(recv(),flush=True)
call('WebDriver:NewSession',{'capabilities':{'alwaysMatch':{'acceptInsecureCerts':False}}});call('Marionette:SetContext',{'value':'chrome'})
js('window.maximize();return true;');time.sleep(2)
window=js('return [window.outerWidth,window.innerWidth,window.innerHeight,window.devicePixelRatio,screen.width,screen.height,Services.prefs.getBoolPref("browser.tabs.hoverPreview.showThumbnails"),Services.prefs.getBoolPref("browser.tabs.hoverPreview.enabled")]')
print("window",window,flush=True);assert window[-2:]==[True,True],window
for k in range(16):
 title=f'Synthetic {k:02d} — Title with multiline overflow testing at both screen edges likely long enough to wrap' if k%2==0 else f'Synthetic {k:02d}'
 Path(f'/tmp/qa/site/{k}.html').write_text('<!doctype html><meta charset=utf-8><title>'+title+'</title><style>body{margin:0;background:#e42361}div{width:50vw;height:100vh;background:#147bc0}</style><div></div>')
 js(f"window.qaTabs??=[];let t=gBrowser.addTab('http://127.0.0.1:8888/{k}.html',{{triggeringPrincipal:Services.scriptSecurityManager.getSystemPrincipal(),skipAnimation:true}});window.qaTabs.push(t);gBrowser.selectedTab=t;return true;")
 for j in range(40):
  if js(f"return window.qaTabs[{k}].label.startsWith('Synthetic {k:02d}')"):break
  time.sleep(.1)
 else: raise RuntimeError('load failed')
js('gBrowser.removeTab(gBrowser.tabs[0]);gBrowser.selectedTab=window.qaTabs[5];gBrowser.selectedTab.focus();return true;');time.sleep(1.5)
loaded=js('return window.qaTabs.map(t=>[t.label,t.hasAttribute("pending"),t.linkedBrowser.isRemoteBrowser,t.getBoundingClientRect().x,t.getBoundingClientRect().width])')
assert all(not t[1] and t[2] for t in loaded),loaded
print('Synthetic tabs loaded',len(loaded),flush=True)
measure="""let p=document.getElementById('tab-preview-panel'),t=p?.querySelector('.tab-preview-title'),c=p?.querySelector('.tab-preview-thumbnail-container'),cv=c?.querySelector('canvas'),s=t?getComputedStyle(t):null,ct=cv?.getContext('2d');let rect=e=>e&&[e.getBoundingClientRect().x,e.getBoundingClientRect().y,e.getBoundingClientRect().width,e.getBoundingClientRect().height];let main=p?.querySelector('.tab-preview-content-main');return {state:p?.state,title:t?.textContent,panel:rect(p),shadow:[...p?.shadowRoot?.children??[]].map(n=>[n.className||n.localName,n.getAttribute('part'),rect(n)]),main:rect(main),text:rect(t),container:rect(c),containerDisplay:c?getComputedStyle(c).display:null,media:matchMedia('(width < 640px)').matches,hidden:c?.classList.contains('hide-thumbnail'),canvas:cv?[cv.width,cv.height,rect(cv)]:null,pixels:ct?[Array.from(ct.getImageData(cv.width/4,cv.height/2,1,1).data),Array.from(ct.getImageData(cv.width*3/4,cv.height/2,1,1).data)]:null};"""
checked=0
heights=set()
def hover(k):
 global checked
 coords=js(f"let r=window.qaTabs[{k}].getBoundingClientRect();return [Math.floor(r.x+r.width/2),Math.floor(r.y+r.height/2)]")
 call('WebDriver:PerformActions',{'actions':[{'type':'pointer','id':'mouse','parameters':{'pointerType':'mouse'},'actions':[{'type':'pointerMove','duration':80,'x':coords[0],'y':coords[1],'origin':'viewport'}]}]})
 # don't close between tabs; capture transient and settled after 0.9s
 time.sleep(.07);first=js(measure);time.sleep(.55);q=js(measure);
 for _ in range(10):
  if q["state"]=="open" and q["title"].startswith(f"Synthetic {k:02d}") and (k==5 or q["pixels"]==[[20,123,192,255],[228,35,97,255]]): break
  time.sleep(.2);q=js(measure)
 print('hover',k,coords,'first',first['state'],first['panel'],'settled',json.dumps(q),flush=True)
 assert q['state']=='open' and q['title'].startswith(f'Synthetic {k:02d}'),q
 if first['state'] in ('showing','open'):
  assert first['panel'][2]>=278,first
 checked+=1
 assert 278<=q['panel'][2]<=310 and q['panel'][3]>45 and q['text'][2]>=224,q
 assert q['panel'][0]>=-5 and q['panel'][0]+q['panel'][2]<=window[0]+5,q
 if k==5:
  assert q['hidden'] and not q['canvas'],q # Native Firefox omits the selected tab.
 else:
  assert not q['hidden'] and q['containerDisplay']!='none' and q['canvas'] and q['canvas'][2][2]>=250 and q['canvas'][2][3]>=120,q
  assert q['pixels']==[[20,123,192,255],[228,35,97,255]],q # Native, genuine local page pixels.
  heights.add(round(q['panel'][3],1))
  if k%2==0: assert q['text'][3]>40,q
 return q
for edge in [0,1]:
 js("document.getElementById('tabbrowser-arrowscrollbox').scrollByPixels("+('100000' if edge else '-100000')+",true);return true;");time.sleep(1.0)
 visible=js("""let b=document.getElementById('tabbrowser-arrowscrollbox').shadowRoot.querySelector('[part=scrollbox]').getBoundingClientRect();return window.qaTabs.map((t,i)=>[i,t.getBoundingClientRect()]).filter(([i,r])=>r.x>=b.x-2&&r.right<=b.right+2).map(([i,r])=>i)""")
 visible=sorted(set(visible[:2]+visible[len(visible)//2-1:len(visible)//2+1]+visible[-2:]+([5] if 5 in visible else [])));print('edge',edge,visible,flush=True)
 for n in range(2):
  for k in visible: hover(k)
  for k in reversed(visible): hover(k)
assert len(heights)==1,heights # Every loaded thumbnail used a stable panel height.
print('QA_PASS_NATIVE_HOVER_BIDIRECTIONAL',checked,'hover updates, panel height',next(iter(heights)),flush=True)
call('Marionette:Quit',{'flags':['eAttemptQuit']})
