#!/usr/bin/env python3
"""Synthetic Niri msg interface used only inside the isolated dock fixture."""
import json
from pathlib import Path
import sys
import time

state_path = Path("/tmp/qa/state/ipc-state")
def current():
    return state_path.read_text().strip() if state_path.exists() else "tiled"
def window(id, ws, floating=False, fullscreen=False):
    return {"id": id, "workspace_id": ws, "is_floating": floating,
            "is_focused": id == 10, "app_id": "test.synthetic",
            "layout": {"window_size": [1280,800] if fullscreen else [500,350]}}
def windows(state):
    if state=="empty": return []
    if state=="floating": return [window(10,1,True)]
    if state=="other-workspace": return [window(10,2),window(11,3)]
    if state=="fullscreen-float": return [window(10,1,True,True)]
    return [window(10,1)]
cmd=sys.argv[-1]
if cmd=="event-stream":
    last=None
    while True:
        state=current()
        if state!=last:
            print(json.dumps({"WindowsChanged":{"windows":windows(state)}}),flush=True)
            last=state
        time.sleep(0.08)
elif cmd=="windows":
    print(json.dumps(windows(current())))
elif cmd=="workspaces":
    active=2 if current()=="switch-workspace" else 1
    print(json.dumps([{"id":i,"idx":i,"output":"headless" if i<3 else "other-output",
                       "is_active":i==active or i==3,"is_focused":i==active} for i in [1,2,3]]))
elif cmd=="outputs":
    print(json.dumps({"headless":{"logical":{"width":1280,"height":800,"scale":1,"x":0,"y":0}},
                      "other-output":{"logical":{"width":1280,"height":800,"scale":1,"x":1280,"y":0}}}))
else:
    print("{}")
