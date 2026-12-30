#!/usr/bin/env python3
"""Local, bounded screenshot document renderer. Never copies except --mode copy."""
import argparse, datetime, json, math, os, re, stat, subprocess, tempfile
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter

MAX_PIXELS=32_000_000
MAX_MARKS=128
MAX_POINTS=4096

def rounded(v): return math.floor(v+.5)
def finite(v): return isinstance(v,(int,float)) and not isinstance(v,bool) and math.isfinite(v)
def clamp(v,lo,hi): return min(hi,max(lo,v))
def safe_session(path, create=True):
    runtime=Path(os.environ.get('XDG_RUNTIME_DIR',''))
    if not runtime.is_absolute() or path.parent!=runtime or not re.fullmatch(r'zzz-sticker-[0-9]+-[0-9]+',path.name): raise ValueError('Invalid private session')
    st=runtime.lstat()
    if not stat.S_ISDIR(st.st_mode) or st.st_uid!=os.getuid() or st.st_mode&0o077: raise ValueError('Private runtime directory required')
    if create:
        try: path.mkdir(mode=0o700)
        except FileExistsError: pass
    if not path.exists():return False
    st=path.lstat()
    if not stat.S_ISDIR(st.st_mode) or st.st_uid!=os.getuid() or st.st_mode&0o077:raise ValueError('Invalid private session directory')
    return True

def cleanup(path):
    if not safe_session(path,False):return
    # Only files created by this renderer; never traverse or delete unrelated data.
    for child in path.iterdir():
        if re.fullmatch(r'(?:preview-[0-9]+|copy-[A-Za-z0-9_-]+|\.sticker-[A-Za-z0-9_-]+)\.png',child.name) and child.is_file() and not child.is_symlink():child.unlink()
    try:path.rmdir()
    except OSError:pass

def source_image(path):
    fd=os.open(path,os.O_RDONLY|os.O_CLOEXEC|os.O_NOFOLLOW)
    with os.fdopen(fd,'rb') as f:
        st=os.fstat(f.fileno())
        if not stat.S_ISREG(st.st_mode) or st.st_uid!=os.getuid() or st.st_size>160_000_000:raise ValueError('Unsafe screenshot source')
        with Image.open(f) as im:
            if im.format!='PNG' or im.width<1 or im.height<1 or im.width*im.height>MAX_PIXELS:raise ValueError('Unsupported screenshot dimensions')
            im.load();return im.convert('RGB')

def crop_geometry(src,logical,crop):
    if len(logical)!=2 or len(crop)!=4 or not all(finite(v) for v in [*logical,*crop]):raise ValueError('Invalid region')
    sw,sh=logical;x,y,w,h=crop
    if not (0<sw<=32768 and 0<sh<=32768 and w>0 and h>0):raise ValueError('Invalid region dimensions')
    sx=src.width/sw;sy=src.height/sh
    l=clamp(rounded(x*sx),0,src.width);t=clamp(rounded(y*sy),0,src.height);r=clamp(rounded((x+w)*sx),0,src.width);b=clamp(rounded((y+h)*sy),0,src.height)
    if r<=l or b<=t:raise ValueError('Region is empty')
    return (l,t,r,b),(sx+sy)/2

def crop_image(src,logical,crop):
    box,scale=crop_geometry(src,logical,crop)
    return src.crop(box),scale

def font(size):
    for name in ('/usr/share/fonts/TTF/DejaVuSans.ttf','/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'):
        if Path(name).is_file():return ImageFont.truetype(name,size)
    try:
        result=subprocess.run(['fc-match','-f','%{file}','Inter'],capture_output=True,text=True,timeout=2,check=True).stdout.strip()
        if result:return ImageFont.truetype(result,size)
    except (OSError,subprocess.SubprocessError):pass
    return ImageFont.load_default(size=size)

def render(image,scale,marks):
    if not isinstance(marks,list) or len(marks)>MAX_MARKS:raise ValueError('Too many annotations')
    total=0;stroke=clamp(rounded(3*scale),2,18);w,h=image.size
    for mark in marks:
        if not isinstance(mark,dict):raise ValueError('Invalid annotation')
        kind=mark.get('kind');pts=mark.get('points');color=mark.get('color','#ffab6a')
        if kind not in ('pen','arrow','rect','circle','text','blur') or not isinstance(pts,list) or not pts or not isinstance(color,str) or not re.fullmatch(r'#[0-9A-Fa-f]{6}',color):raise ValueError('Invalid annotation')
        total+=len(pts)
        if total>MAX_POINTS:raise ValueError('Too many annotation points')
        points=[]
        for p in pts:
            if not isinstance(p,list) or len(p)!=2 or not all(finite(v) and 0<=v<=1 for v in p):raise ValueError('Invalid annotation coordinates')
            points.append((clamp(rounded(p[0]*(w-1)),0,w-1),clamp(rounded(p[1]*(h-1)),0,h-1)))
        a,b=points[0],points[-1];l,t,r,bt=min(a[0],b[0]),min(a[1],b[1]),max(a[0],b[0]),max(a[1],b[1]);draw=ImageDraw.Draw(image)
        if kind=='blur':
            if r>l and bt>t:
                region=image.crop((l,t,r+1,bt+1));radius=clamp(min(region.size)//12,3,18);image.paste(region.filter(ImageFilter.BoxBlur(radius)),(l,t))
        elif kind=='pen':
            if len(points)>1:draw.line(points,fill=color,width=stroke,joint='curve')
            for x,y in (points[0],points[-1]):draw.ellipse((x-stroke//2,y-stroke//2,x+stroke//2,y+stroke//2),fill=color)
        elif kind=='arrow':
            draw.line((a,b),fill=color,width=stroke);angle=math.atan2(b[1]-a[1],b[0]-a[0]);head=stroke*4
            p1=(b[0]-head*math.cos(angle-.55),b[1]-head*math.sin(angle-.55));p2=(b[0]-head*math.cos(angle+.55),b[1]-head*math.sin(angle+.55));draw.line((p1,b,p2),fill=color,width=stroke,joint='curve')
        elif kind=='rect':draw.rectangle((l,t,r,bt),outline=color,width=stroke)
        elif kind=='circle':draw.ellipse((l,t,r,bt),outline=color,width=stroke)
        elif kind=='text':
            text=mark.get('text','')
            if not isinstance(text,str) or len(text)>512 or '\x00' in text or text.count('\n')>3:raise ValueError('Invalid annotation text')
            draw.multiline_text(a,text,font=font(clamp(rounded(18*scale),12,72)),fill=color,spacing=2)
    return image

def atomic_png(image,path):
    fd,tmp=tempfile.mkstemp(prefix='.sticker-',suffix='.png',dir=path.parent)
    try:
        with os.fdopen(fd,'wb') as f:image.save(f,'PNG');f.flush();os.fsync(f.fileno())
        # Never overwrite an existing screenshot, even if a timestamp collides.
        os.link(tmp,path)
    finally:os.unlink(tmp)

def main():
    p=argparse.ArgumentParser();p.add_argument('--mode',choices=('preview','copy','save','cleanup'),required=True);p.add_argument('--source',type=Path);p.add_argument('--session',type=Path,required=True);p.add_argument('--logical');p.add_argument('--crop');p.add_argument('--marks',default='[]');p.add_argument('--marks-space',choices=('crop','screen'),default='crop');p.add_argument('--revision',type=int,default=0);p.add_argument('--save-dir',type=Path);a=p.parse_args()
    if a.mode=='cleanup':cleanup(a.session);return
    if not (0<=a.revision<=100000 and a.source and a.logical and a.crop and len(a.marks)<=250000):raise ValueError('Invalid render request')
    safe_session(a.session);src=source_image(a.source);box,scale=crop_geometry(src,json.loads(a.logical),json.loads(a.crop));marks=json.loads(a.marks)
    # Screen-space marks retain their exact position while the crop changes.
    # Render once on the decoded immutable source; clipping happens by crop,
    # never by clamping annotation endpoints into a newly selected rectangle.
    if a.marks_space=='screen':render(src,scale,marks);im=src.crop(box)
    else:im=src.crop(box);render(im,scale,marks)
    src.close();result={'ok':True,'width':im.width,'height':im.height}
    if a.mode=='preview':
        path=a.session/f'preview-{a.revision}.png'
        if path.exists():
            if not path.is_file() or path.is_symlink():raise ValueError('Unsafe preview file')
            path.unlink()
        atomic_png(im,path);result['preview']=str(path)
        for old in a.session.glob('preview-*.png'):
            if old!=path and re.fullmatch(r'preview-[0-9]+\.png',old.name) and old.is_file() and not old.is_symlink():old.unlink()
    elif a.mode=='copy':
        fd,name=tempfile.mkstemp(prefix='copy-',suffix='.png',dir=a.session);path=Path(name)
        try:
            with os.fdopen(fd,'wb') as f:im.save(f,'PNG');f.flush();os.fsync(f.fileno())
            with path.open('rb') as f:subprocess.run(['wl-copy','--type','image/png'],stdin=f,check=True,timeout=10,stdout=subprocess.DEVNULL)
        finally:path.unlink(missing_ok=True)
    else:
        if not a.save_dir or not a.save_dir.is_absolute():raise ValueError('Choose an absolute local screenshot folder')
        a.save_dir.mkdir(parents=True,exist_ok=True,mode=0o700)
        stamp=datetime.datetime.now().strftime('%Y-%m-%d_%H.%M.%S.%f');path=a.save_dir/f'screenshot-{stamp}.png';atomic_png(im,path);result['saved']=str(path)
    print(json.dumps(result,ensure_ascii=False))

if __name__=='__main__':
    try:main()
    except (OSError,ValueError,TypeError,subprocess.SubprocessError) as error:
        print(json.dumps({'ok':False,'error':str(error)},ensure_ascii=False));raise SystemExit(1)
