#!/usr/bin/env python3
import json
from pathlib import Path
import sys
import time

cmd=sys.argv[-1]
windows=[dict(id=i,workspace_id=w,app_id='kitty' if i==10 else 'firefox',title=f'Synthetic window {i}',is_focused=i==10,is_floating=False,layout={'window_size':[450,300]}) for i,w in [(10,101),(11,101),(12,102),(13,103)]]
if 'action' in sys.argv:
    with Path('/tmp/qa/state/actions').open('a') as result:
        result.write(' '.join(sys.argv[sys.argv.index('action')+1:])+'\n')
elif cmd=='event-stream':
    print(json.dumps({'WindowsChanged':{'windows':windows}}),flush=True)
    while True: time.sleep(1)
elif cmd=='windows': print(json.dumps(windows))
elif cmd=='workspaces':
    print(json.dumps([{'id':i,'idx':n,'output':output,'is_focused':i==101,'is_active':i in (101,103),'name':None} for i,n,output in [(101,1,'headless'),(102,2,'headless'),(103,1,'other-output')]]))
elif cmd=='outputs': print(json.dumps({'headless':{'logical':{'width':1280,'height':800,'scale':1,'x':0,'y':0}},'other-output':{'logical':{'width':1280,'height':800,'scale':1,'x':1280,'y':0}}}))
else: print('{}')
