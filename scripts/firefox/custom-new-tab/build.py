#!/usr/bin/env python3
"""Build an unsigned development update from an explicitly supplied original XPI.

The original bundled resources and weather configuration never enter the repo.
Ordinary Firefox releases still require a Mozilla-signed update before installation.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path
import tempfile
import zipfile

ORIGINAL_SHA256 = 'a17cb41a202c28cb421f56996c29867ecf36a264a2b4937bca05159eac2aedc1'
EXTENSION_ID = 'custom_new_tab@example.com'
VERSION = '1.2.0'
ASSETS = ['static/background.png', *(f'static/background{i}.jpg' for i in range(2, 7))]
OVERLAY = Path(__file__).resolve().parent


def build(original: Path, output: Path, force: bool = False) -> str:
    original=original.resolve(strict=True);output=output.resolve()
    if original==output:
        raise ValueError('Never overwrite the original signed XPI')
    if 'extensions' in output.parts:
        raise ValueError('Build into a development directory, not a Firefox extensions directory')
    if output.exists():
        if not force:raise ValueError('Output exists; choose a fresh path or use --force for the unsigned test artifact only')
        try:
            with zipfile.ZipFile(output) as old:
                om=json.loads(old.read('manifest.json'))
                if any(n.startswith('META-INF/') for n in old.namelist()) or om.get('browser_specific_settings',{}).get('gecko',{}).get('id')!=EXTENSION_ID:
                    raise ValueError('Refusing to overwrite a signed or different extension')
        except zipfile.BadZipFile as exc:raise ValueError('Refusing to overwrite a non-XPI file') from exc
    with original.open('rb') as signed: digest=hashlib.file_digest(signed,'sha256').hexdigest()
    if digest!=ORIGINAL_SHA256:
        raise ValueError('Expected the verified original v1.0 signed XPI; this file differs')
    with zipfile.ZipFile(original) as z:
        manifest=json.loads(z.read('manifest.json'))
        if manifest.get('version')!='1.0' or manifest.get('browser_specific_settings',{}).get('gecko',{}).get('id')!=EXTENSION_ID or not any(n.startswith('META-INF/') for n in z.namelist()):
            raise ValueError('Original extension ID/version/signature records mismatch')
        manifest['version']=VERSION
        manifest['icons']={'48':'icon.svg','96':'icon.svg'}
        if 'storage' not in manifest['permissions']:manifest['permissions'].append('storage')
        main=z.read('main.js').decode('utf-8')
        marker='\n\t// ---------- Weather ----------'
        if main.count(marker)!=1:raise ValueError('Unrecognized original weather script')
        # Preserve the exact existing local weather configuration without copying
        # it into the repository or exposing it in build logs.
        local=[]
        for name in ['API_KEY','LOCATION']:
            match=re.search(r'^\s*const '+name+r'\s*=\s*[\"\'][^\"\']+[\"\'];\s*$',main,re.M)
            if not match:raise ValueError('Unrecognized original local weather configuration')
            local.append(match.group(0).strip())
        main=main[:main.index(marker)]+'\n});\n'
        weather=(OVERLAY/'weather-template.js').read_text()
        if weather.count('/*__LOCAL_WEATHER_CONFIG__*/')!=1:raise ValueError('Unrecognized weather template')
        weather=weather.replace('/*__LOCAL_WEATHER_CONFIG__*/','\n  '.join(local))
        original_vars="\n\tconst bgPanel = document.getElementById('bg-panel');\n\tconst btn = document.getElementById('change-bg-btn');\n\n\tconst runtime = (typeof browser !== 'undefined') ? browser.runtime : chrome.runtime;\n"
        if main.count(original_vars)!=1:raise ValueError('Unrecognized original background variables')
        main=main.replace(original_vars,'\n')
        entries={name:z.read(name) for name in ASSETS}
    entries.update({'manifest.json':(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n').encode(),'main.js':main.encode(),'weather.js':weather.encode()})
    entries.update({name:(OVERLAY/name).read_bytes() for name in ['index.html','settings.js','settings.css','icon.svg']})
    output.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.NamedTemporaryFile(prefix='.custom-new-tab-',dir=output.parent,delete=False) as f:tmp=Path(f.name)
    try:
        with zipfile.ZipFile(tmp,'w',zipfile.ZIP_DEFLATED) as z:
            for name,data in sorted(entries.items()):
                info=zipfile.ZipInfo(name,date_time=(2026,1,1,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED;info.external_attr=0o600<<16;z.writestr(info,data)
        with zipfile.ZipFile(tmp) as z:
            if z.testzip() is not None or any(n.startswith('META-INF/') for n in z.namelist()):raise ValueError('Failed unsigned test package validation')
        tmp.chmod(0o600);tmp.replace(output)
    finally:tmp.unlink(missing_ok=True)
    with output.open('rb') as built:return hashlib.file_digest(built,'sha256').hexdigest()


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('original',type=Path,help='Exact local signed v1.0 XPI; read-only input')
    p.add_argument('output',type=Path,help='Output unsigned development XPI, separate from the browser profile')
    p.add_argument('--force',action='store_true',help='Replace an existing unsigned test artifact only; never the original')
    a=p.parse_args();print('Unsigned development package SHA256:',build(a.original,a.output,a.force))
