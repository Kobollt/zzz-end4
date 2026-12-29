import json,socket,time
from pathlib import Path
for _ in range(160):
    try:
        s=socket.create_connection(("127.0.0.1",2828),0.3);break
    except OSError: time.sleep(.25)
else: raise RuntimeError("Marionette not reachable")
s.settimeout(45);f=s.makefile("rb");i=0
def recv():
    n=b""
    while True:
        c=f.read(1)
        if c==b":":break
        if not c:raise RuntimeError("Marionette closed")
        n+=c
    return json.loads(f.read(int(n)))
def call(method,params=None):
    global i
    i+=1;p=json.dumps([0,i,method,params or {}]).encode()
    s.sendall(str(len(p)).encode()+b":"+p)
    r=recv()
    if r[2]:raise RuntimeError(str(r[2]))
    return r[3]
def js(script,async_=False):
    res=call("WebDriver:ExecuteAsyncScript" if async_ else "WebDriver:ExecuteScript",
             {"script":script,"args":[],"newSandbox":True,"sandbox":"default","line":0,"filename":"qa.js"})
    return res.get("value",res)
def context(value):
    call("Marionette:SetContext",{"value":value})
def wait(fn,timeout=20):
    end=time.time()+timeout
    while time.time()<end:
        result=fn()
        if result:return result
        time.sleep(.15)
    raise RuntimeError("condition timeout")
def install_previous():
    context("chrome")
    r=js("""let done=arguments[arguments.length-1];(async()=>{let {AddonManager}=ChromeUtils.importESModule('resource://gre/modules/AddonManager.sys.mjs');let {FileUtils}=ChromeUtils.importESModule('resource://gre/modules/FileUtils.sys.mjs');let f=new FileUtils.File('/tmp/qa/old-signed.xpi');let i=await AddonManager.getInstallForFile(f);let addon=await i.install();let policy=WebExtensionPolicy.getByID(addon.id);done({id:addon.id,version:addon.version,active:addon.isActive,signature:addon.signedState,root:policy.getURL('')});})().catch(e=>done({error:String(e)}));""",True)
    assert r.get("version")=="0.1.0" and r.get("active") and r.get("signature",0)>0,r
    print("Signed previous version installed in synthetic profile",r,flush=True)
    context("content")
    call("WebDriver:Navigate",{"url":r["root"]+"options.html"})
    wait(lambda:js("return !!document.querySelector('#enabled')&&!document.querySelector('#enabled').disabled;"))
    assert js("return !document.querySelector('#enabled').checked && document.querySelector('#delay').value==='20';")
    js("let d=document.querySelector('#delay');d.value='30';d.dispatchEvent(new Event('change',{bubbles:true}));")
    wait(lambda:js("return !document.querySelector('#delay').disabled&&document.querySelector('#delay').value==='30';"))
    js("document.querySelector('#enabled').click();")
    wait(lambda:js("return !document.querySelector('#enabled').disabled&&document.querySelector('#enabled').checked;"))
    call("WebDriver:Navigate",{"url":"about:blank"})
    context("chrome")
    print("Signed 0.1 options set enabled/30 min",flush=True)
def handle_permission(grant):
    # Open a normal, top-level extension options tab just as a user would.
    current=call("WebDriver:GetWindowHandle")
    caller=current.get("value",current) if isinstance(current,dict) else current
    context("chrome")
    root=js("return WebExtensionPolicy.getByID('zzz-tab-sleep@kobollt.dev').getURL('');")
    context("content")
    created=call("WebDriver:NewWindow",{"type":"tab","focus":True})
    created=created.get("value",created)
    call("WebDriver:SwitchToWindow",{"handle":created["handle"],"focus":True})
    call("WebDriver:Navigate",{"url":root+"options.html"})
    wait(lambda:js("return !!document.querySelector('#domain-access')&&!document.querySelector('#domain-access').disabled;"))
    element_key="element-6066-11e4-a52e-4f735466cecf"
    button=call("WebDriver:FindElement",{"using":"css selector","value":"#domain-access"})
    button=button.get("value",button)
    print("Native top-level permission button",js("return {disabled:document.getElementById('domain-access').disabled,label:document.getElementById('domain-access').textContent};"),flush=True)
    call("WebDriver:ElementClick",{"id":button[element_key]})
    context("chrome")
    notification="""let n=PopupNotifications.getNotification('addon-webext-permissions',gBrowser.selectedBrowser);"""
    prompt=wait(lambda:js(notification+"""
      if(!n)return null;return {id:n.id,message:n.message,name:n.options?.name,permissions:n.options?.customElementOptions?.strings?.msgs,
      primary:n.mainAction?.label,secondary:n.secondaryActions?.[0]?.label,panel:PopupNotifications.panel.state};"""),10)
    print("Actual optional permission prompt",prompt,flush=True)
    assert prompt["id"]=="addon-webext-permissions" and prompt["name"]=="Tab Sleep" and any("tabs" in x.lower() for x in prompt["permissions"]),prompt
    # The pending native notification is the actual browser permission request.
    # Headless Firefox may not paint a doorhanger; use its own accept/deny
    # button if present, otherwise the native notification action callback.
    js(notification+"""let p=PopupNotifications.panel;let ui=p.querySelector('popupnotification#addon-webext-permissions-notification');
      if(p.state==='open'&&ui) {"""+("ui.button.click();" if grant else "ui.secondaryButton.click();")+"""}
      else {"""+("n.mainAction.callback();" if grant else "n.secondaryActions[0].callback();")+""" n.remove(); }""")
    context("content")
    wait(lambda:js("return !document.getElementById('domain-access').disabled;"))
    call("WebDriver:CloseWindow")
    call("WebDriver:SwitchToWindow",{"handle":caller,"focus":True})
    context("content")
    js("document.getElementById('permission-response').textContent="+json.dumps("grant" if grant else "deny")+";")
    print("Test accepted actual optional permission" if grant else "Test denied actual optional permission",flush=True)

print(recv(),flush=True)
call("WebDriver:NewSession",{"capabilities":{"alwaysMatch":{"acceptInsecureCerts":False}}})
context("chrome")
upgrade=Path("/tmp/qa/old-signed.xpi").exists()
if upgrade: install_previous()
r=js("""let done=arguments[arguments.length-1];(async()=>{let {AddonManager}=ChromeUtils.importESModule('resource://gre/modules/AddonManager.sys.mjs');let {FileUtils}=ChromeUtils.importESModule('resource://gre/modules/FileUtils.sys.mjs');let addon=await AddonManager.installTemporaryAddon(new FileUtils.File('/tmp/qa/test-extension'));let policy=WebExtensionPolicy.getByID(addon.id);done({id:addon.id,version:addon.version,active:addon.isActive,root:policy.getURL('')});})().catch(e=>done({error:String(e)}));""",True)
print("Temporary test-copy installation",r,flush=True)
assert r.get("active") and r.get("version")=="0.2.0",r
url=r["root"]+"qa-page.html"+("?upgrade=1" if upgrade else "")
context("content")
call("WebDriver:Navigate",{"url":url})
last=""; handled=set()
for _ in range(720):
    current=js("return document.getElementById('result')?.textContent || '';")
    if current and current!=last:
        print(current[len(last):] if current.startswith(last) else current,flush=True);last=current
    if current.startswith("WAIT_PERMISSION_DENY") and "deny" not in handled:
        handled.add("deny");handle_permission(False)
    if current.startswith("WAIT_PERMISSION_GRANT") and "grant" not in handled:
        handled.add("grant");handle_permission(True)
    if current.startswith("QA_PASS_NATIVE_TAB_SLEEP"): break
    if current.startswith("QA_FAIL_NATIVE_TAB_SLEEP"):raise RuntimeError(current)
    time.sleep(.25)
else:raise RuntimeError("test timed out: "+last)
assert handled=={"deny","grant"}
Path("/tmp/qa/native-result.txt").write_text(last)
print("QA_PASS all real WebExtension/native tests",flush=True)
