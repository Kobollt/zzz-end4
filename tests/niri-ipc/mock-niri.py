#!/usr/bin/env python3
import json
from pathlib import Path
import sys
import time

state=Path("/tmp/qa/state")
def read(name, default=""):
    p=state/name
    return p.read_text().strip() if p.exists() else default

def log(text):
    with (state/"queries").open("a") as out: out.write(text+"\n")

def active(): return int(read("active","101"))
def keyboard(): return int(read("keyboard","0"))
def emit(event): print(json.dumps(event),flush=True)

cmd=sys.argv[-1]
if "action" in sys.argv:
    log("action "+" ".join(sys.argv[sys.argv.index("action")+1:]))
elif cmd=="event-stream":
    log("event-stream")
    past=None
    key=None
    while True:
        if read("disconnect")=="yes":
            (state/"disconnect").write_text("done")
            break
        a=active(); k=keyboard()
        if a!=past:
            emit({"WorkspacesChanged":{"active":a}});past=a
        if k!=key:
            emit({"KeyboardLayoutsChanged":{"current_idx":k}});key=k
        emit({"ZoomChanged":{"output":"headless","scale":1.5}})
        emit({"CastsChanged":{"casts":[]}})
        emit({"OverviewOpenedOrClosed":{"is_open":False}})
        if read("meaningful-flood")=="yes": emit({"WindowOpenedOrChanged":{"id":10}})
        time.sleep(.012)
elif cmd=="windows":
    log(cmd)
    print(json.dumps([{"id":10,"workspace_id":101,"app_id":"kitty","title":"Fixture","is_focused":active()==101,"layout":{"window_size":[400,300]}}]))
elif cmd=="workspaces":
    log(cmd)
    print(json.dumps([{"id":101,"idx":1,"output":"headless","is_active":active()==101,"is_focused":active()==101,"name":None},
                      {"id":102,"idx":3,"output":"headless","is_active":active()==102,"is_focused":active()==102,"name":None},
                      {"id":201,"idx":1,"output":"other","is_active":True,"is_focused":False,"name":"reading"}]))
elif cmd=="outputs":
    log(cmd)
    print(json.dumps({"headless":{"logical":{"width":1280,"height":800,"scale":1,"x":0,"y":0}},
                      "other":{"logical":{"width":1280,"height":800,"scale":1,"x":1280,"y":0}}}))
elif cmd=="keyboard-layouts":
    log(cmd)
    print(json.dumps({"names":["English (US)","Russian"],"current_idx":keyboard()}))
else:
    log("unexpected "+cmd); print("{}")
