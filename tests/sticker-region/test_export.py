#!/usr/bin/env python3
import os,sys,subprocess,tempfile,json,importlib.util
from pathlib import Path
from PIL import Image,ImageChops
root=Path(__file__).resolve().parents[2];helper=root/'scripts/capture/sticker-export.py'
spec=importlib.util.spec_from_file_location('sticker',helper);m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
with tempfile.TemporaryDirectory(prefix='sticker-document-') as td:
 p=Path(td);runtime=p/'run';runtime.mkdir(mode=0o700);bin=p/'bin';bin.mkdir();copy=bin/'wl-copy';copy.write_text('#!/bin/sh\n[ "$1" = --type ] && [ "$2" = image/png ] || exit 2\ncat > "$CAPTURE_COPY"\n');copy.chmod(0o700)
 source=p/'source.png';im=Image.new('RGB',(800,600));im.putdata([(x%256,y%256,(x+y)%256) for y in range(600) for x in range(800)]);im.save(source)
 env=dict(os.environ,XDG_RUNTIME_DIR=str(runtime),PATH=str(bin)+':'+os.environ['PATH'],CAPTURE_COPY=str(p/'copy.png'),PYTHONDONTWRITEBYTECODE='1');session=runtime/'zzz-sticker-123-456';base=[sys.executable,str(helper),'--source',str(source),'--session',str(session),'--logical','[400,300]','--crop','[20,30,150,100]'];expected=im.crop((40,60,340,260))
 def run(mode,marks=[],revision=0):
  args=[*base,'--mode',mode,'--marks',json.dumps(marks),'--revision',str(revision)]
  if mode=='save':args+=['--save-dir',str(p/'saved')]
  return json.loads(subprocess.check_output(args,env=env,text=True))
 plain=run('preview');assert [plain['width'],plain['height']]==[300,200];assert ImageChops.difference(Image.open(plain['preview']),expected).getbbox() is None;assert not (p/'copy.png').exists()
 marklist=[{'kind':'pen','points':[[.1,.1],[.3,.3]],'color':'#ff0000'},{'kind':'arrow','points':[[.1,.5],[.4,.4]],'color':'#00ff00'},{'kind':'rect','points':[[.5,.1],[.9,.4]],'color':'#ffffff'},{'kind':'circle','points':[[.5,.5],[.9,.9]],'color':'#ff00ff'},{'kind':'text','points':[[.1,.7]],'color':'#ffab6a','text':'QA Текст'},{'kind':'blur','points':[[.43,.45],[.58,.65]],'color':'#ffab6a'}]
 marked=run('preview',marklist,1);out=Image.open(marked['preview']);assert out.size==expected.size and ImageChops.difference(out,expected).getbbox() is not None;assert not (p/'copy.png').exists()
 run('copy',marklist,1);assert ImageChops.difference(Image.open(p/'copy.png'),out).getbbox() is None
 one=run('save',marklist,1);two=run('save',marklist,1);assert one['saved']!=two['saved'] and ImageChops.difference(Image.open(one['saved']),out).getbbox() is None;assert os.stat(one['saved']).st_mode&0o777==0o600
 blur=expected.copy();m.render(blur,2,[marklist[-1]]);diff=ImageChops.difference(blur,expected).getbbox();assert diff and diff[0]>=128 and diff[2]<=175 and diff[1]>=89 and diff[3]<=131,diff
 undo=run('preview',[],2);assert ImageChops.difference(Image.open(undo['preview']),expected).getbbox() is None
 # Screen-space document marks do not translate/stretch when the crop moves.
 # Include every tool and an annotation outside the first crop; expanding the
 # crop recovers marks, shrinking clips them rather than clamping endpoints.
 anchored=[dict(mark,points=[[.05+x*.375,.1+y/3] for x,y in mark['points']]) for mark in marklist]
 anchored.append({'kind':'pen','points':[[.7,.7],[.9,.8]],'color':'#ffffff'})
 full=im.copy();m.render(full,2,anchored)
 for rev,crop in enumerate(([20,30,150,100],[80,55,150,100],[0,0,400,300]),20):
  box,_=m.crop_geometry(im,[400,300],crop); args=[*base,'--mode','preview','--crop',json.dumps(crop),'--marks',json.dumps(anchored),'--marks-space','screen','--revision',str(rev)]; result=json.loads(subprocess.check_output(args,env=env,text=True)); assert ImageChops.difference(Image.open(result['preview']),full.crop(box)).getbbox() is None
 assert ImageChops.difference(Image.open(source).convert('RGB'),im).getbbox() is None
 print('STICKER_SCREEN_ANCHORED_PASS all 6 tools, move/resize/clipping and immutable source')
 subprocess.run([sys.executable,str(helper),'--mode','cleanup','--session',str(session)],env=env,check=True);assert not session.exists() and source.exists() and Path(one['saved']).exists()
 print('STICKER_EXPORT_PASS exact fractional physical crop, 6 tools, bounded blur, explicit clipboard/save, no automatic copy, undo, private cleanup')
