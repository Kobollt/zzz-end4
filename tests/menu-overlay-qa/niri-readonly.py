#!/usr/bin/python3
"""QA-only Niri CLI adapter: actual isolated compositor IPC, read-only requests."""
import json,os,socket,stat,sys
from pathlib import Path
runtime=Path(os.environ['XDG_RUNTIME_DIR']);address=Path(os.environ['NIRI_SOCKET'])
if not str(runtime).startswith('/tmp/zm.') or address.parent!=runtime or not stat.S_ISSOCK(address.lstat().st_mode):
    raise SystemExit('Not a private QA Niri socket')
requests={'windows':'Windows','workspaces':'Workspaces','outputs':'Outputs','keyboard-layouts':'KeyboardLayouts','event-stream':'EventStream'}
if len(sys.argv)!=4 or sys.argv[1:3]!=['msg','-j'] or sys.argv[3] not in requests:raise SystemExit(2)
request=requests[sys.argv[3]]
with socket.socket(socket.AF_UNIX) as s:
    s.connect(str(address));s.sendall(json.dumps(request).encode()+b'\n')
    with s.makefile('r') as source:
        response=json.loads(source.readline())['Ok']
        if request=='EventStream':
            if response!='Handled':raise SystemExit(3)
            for line in source:print(line,end='',flush=True)
        else:print(json.dumps(response[request]),flush=True)
