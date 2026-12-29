#!/usr/bin/env python3
"""Synthetic-only instrumentation: block weather fetch, delay local decode.

This never modifies the production artifact or reads a real Firefox profile.
"""
import sys,zipfile
from pathlib import Path
source,out=map(Path,sys.argv[1:]);assert source.resolve()!=out.resolve()
STUB=b'''(() => {
  'use strict';
  const queries=[];window.__qaWeatherQueries=queries;
  window.fetch=(input,init)=>{
    const u=new URL(typeof input==='string'?input:input.url);
    if(u.origin!=='https://api.weatherapi.com'||u.pathname!=='/v1/current.json')return Promise.reject(new Error('QA prevents external fetch'));
    if(init?.signal?.aborted)return Promise.reject(new DOMException('Aborted','AbortError'));
    const query=u.searchParams.get('q');const safeQuery=query==='auto:ip'||query==='QA City'?query:'original-default';queries.push(safeQuery);
    return Promise.resolve(new Response(JSON.stringify({location:{name:query==='QA City'?'QA City':'Synthetic Weather'},current:{temp_c:12.4,feelslike_c:10.1,condition:{text:'Synthetic clear'}}}),{status:200,headers:{'Content-Type':'application/json'}}));
  };
  const decode=HTMLImageElement.prototype.decode;window.__qaDecodeDelays=0;
  HTMLImageElement.prototype.decode=function(){const self=this;if(!self.src.startsWith('blob:'))return decode.call(self);window.__qaDecodeDelays++;return new Promise(r=>setTimeout(r,1800)).then(()=>decode.call(self));};
  const frames=[];window.__qaPaintFrames=frames;
  function sample(kind){const raw=getComputedStyle(document.body).backgroundImage,ready=document.documentElement.dataset.backgroundReady==='true';frames.push({ready,kind,image:raw==='none'?'none':raw.includes('blob:')?'blob':raw.includes('static/background')?'bundled':'other'});return ready;}
  sample('initial');const timer=setInterval(()=>{if(sample('timer')||frames.length>=2400)clearInterval(timer);},50);
  function frame(){if(!sample('frame')&&frames.length<2400)requestAnimationFrame(frame);}requestAnimationFrame(frame);
})();\n'''
with zipfile.ZipFile(source) as read,zipfile.ZipFile(out,'w',zipfile.ZIP_DEFLATED) as write:
    for name in read.namelist():
        data=read.read(name)
        if name=='index.html':
            target=b'<script src="main.js"></script>';assert data.count(target)==1;data=data.replace(target,b'<script src="qa-stub.js"></script>\n\t'+target)
        write.writestr(name,data)
    write.writestr('qa-stub.js',STUB)
