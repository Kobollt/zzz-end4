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
print(recv(),flush=True)
call("WebDriver:NewSession",{"capabilities":{"alwaysMatch":{"acceptInsecureCerts":False}}})
call("Marionette:SetContext",{"value":"chrome"})
r=js("""let done=arguments[arguments.length-1];(async()=>{let {AddonManager}=ChromeUtils.importESModule('resource://gre/modules/AddonManager.sys.mjs');let {FileUtils}=ChromeUtils.importESModule('resource://gre/modules/FileUtils.sys.mjs');let addon=await AddonManager.installTemporaryAddon(new FileUtils.File('/tmp/qa/test-extension'));let policy=WebExtensionPolicy.getByID(addon.id);done({id:addon.id,active:addon.isActive,root:policy.getURL('')});})().catch(e=>done({error:String(e)}));""",True)
print("Temporary test-copy installation",r,flush=True)
assert r.get("active"),r
url=r["root"]+"qa-page.html"
call("Marionette:SetContext",{"value":"content"})
call("WebDriver:Navigate",{"url":url})
last=""
for _ in range(400):
    current=js("return document.getElementById('result')?.textContent || '';")
    if current and current!=last:
        print(current[len(last):] if current.startswith(last) else current,flush=True);last=current
    if current.startswith("QA_PASS_NATIVE_TAB_SLEEP"): break
    if current.startswith("QA_FAIL_NATIVE_TAB_SLEEP"):raise RuntimeError(current)
    time.sleep(.25)
else:raise RuntimeError("test timed out: "+last)
Path("/tmp/qa/native-result.txt").write_text(last)
print("QA_PASS all real WebExtension/native tests",flush=True)
