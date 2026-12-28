#!/usr/bin/env python3
import json
from pathlib import Path
import sys
import time

cmd=sys.argv[-1]
# Put two internal stashes between ordinary workspaces, using distinct IPC
# numeric identities. A visual slot 2 must refer to actual index 3, not 2/102.
windows=[dict(id=i,workspace_id=w,app_id=app,title=f'Synthetic window {i}',is_focused=i==10,is_floating=app=='kitty-dropterm',layout={'window_size':[450,300]}) for i,w,app in [
    (10,101,'kitty'),(11,101,'firefox'),(12,102,'firefox'),(13,103,'other'),
    (20,900,'kitty-dropterm'),(21,901,'org.example.minimized'),(14,104,'reader')]]
active_file=Path('/tmp/qa/state/active-workspace')
def current():
    return int(active_file.read_text()) if active_file.exists() else 101
spec=[(101,1,'headless',None),(900,2,'headless','zzz-term-scratchpad'),
      (102,3,'headless',None),(901,4,'headless','zzz-minimized'),
      (104,5,'headless','reading'),(103,1,'other-output',None)]
def workspaces():
    active=current()
    return [{'id':i,'idx':n,'output':output,'is_focused':i==active,'is_active':i in (active,103),'name':name} for i,n,output,name in spec]
if 'action' in sys.argv:
    with Path('/tmp/qa/state/actions').open('a') as result:
        result.write(' '.join(sys.argv[sys.argv.index('action')+1:])+'\n')
elif cmd=='event-stream':
    prior=None
    while True:
        active=current()
        if active!=prior:
            print(json.dumps({'WorkspacesChanged':{'workspaces':workspaces()}}),flush=True)
            prior=active
        time.sleep(.08)
elif cmd=='windows': print(json.dumps(windows))
elif cmd=='workspaces': print(json.dumps(workspaces()))
elif cmd=='outputs': print(json.dumps({'headless':{'logical':{'width':1280,'height':800,'scale':1,'x':0,'y':0}},'other-output':{'logical':{'width':1280,'height':800,'scale':1,'x':1280,'y':0}}}))
else: print('{}')
