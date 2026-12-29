#!/usr/bin/env python3
"""Synthetic nonbootable AArch64 PE containers; no real EFI, keys, or initrd."""
import struct
import subprocess
import sys
from pathlib import Path


def cpio(files):
    out = bytearray()
    for i, (name, value) in enumerate([*files.items(), ('TRAILER!!!', b'')]):
        name = name.encode()+b'\0'
        fields = (i, 0o100644, 0, 0, 1, 0, len(value), 0, 0, 0, 0, len(name), 0)
        out.extend(b'070701'+b''.join(f'{v:08x}'.encode() for v in fields)+name)
        out.extend(b'\0'*(-len(out)%4)); out.extend(value); out.extend(b'\0'*(-len(out)%4))
    out.extend(b'\0'*(-len(out)%512))
    return bytes(out)


def initrd(theme, marker=b'', assets=None):
    early = cpio({'early_cpio': b'1'})
    members = {'etc/plymouth/plymouthd.conf': f'[Daemon]\nTheme={theme}\n'.encode(), 'fixture-marker': marker}
    if assets:
        members.update({'usr/share/plymouth/themes/zenless-unlock/'+name: value for name,value in assets.items()})
    main = cpio(members)
    return early+subprocess.run(['zstd','-q','-c'], input=main, stdout=subprocess.PIPE, check=True).stdout


def pe(path, theme, kernel=b'kernel-placeholder', line=b'root=/dev/synthetic quiet splash\n\0', signed=False, marker=b'', assets=None):
    sections = {'.linux': kernel, '.uname': b'7.3.0-synthetic', '.cmdline': line, '.osrel': b'NAME=Synthetic\n', '.initrd': initrd(theme, marker, assets)}
    data = bytearray(512)
    data[:2] = b'MZ';struct.pack_into('<I',data,60,64);data[64:68]=b'PE\0\0'
    struct.pack_into('<HHIIIHH',data,68,0xAA64,len(sections),0,0,0,240,0)
    struct.pack_into('<H',data,88,0x20B)
    if signed: struct.pack_into('<II',data,88+112+4*8,512,32)
    for i,(name,content) in enumerate(sections.items()):
        header=88+240+i*40
        if len(data)<header+40:data.extend(b'\0'*(header+40-len(data)))
        data[header:header+8]=name.encode().ljust(8,b'\0')
        # Put payloads after headers; offsets need no PE loader alignment for parser tests.
    data.extend(b'\0'*(1024-len(data)))
    for i,content in enumerate(sections.values()):
        header=88+240+i*40
        struct.pack_into('<IIII',data,header+8,len(content),0,len(content),len(data))
        data.extend(content)
    path.write_bytes(data)


if __name__ == '__main__':
    dest=Path(sys.argv[1]);dest.mkdir(parents=True,exist_ok=True)
    source=Path(__file__).resolve().parents[2]/'scripts/plymouth-zenless/theme'
    approved={p.name:p.read_bytes() for p in source.iterdir() if p.is_file()}
    old_assets=approved.copy();old_assets['setup.png']+=b'old fixture bytes'
    wrong_assets=approved.copy();wrong_assets['panel.png']+=b'corrupt fixture bytes'
    old_dir=dest/'old-theme';old_dir.mkdir()
    for name,value in old_assets.items(): (old_dir/name).write_bytes(value)
    pe(dest/'old.efi','omarchy')
    pe(dest/'old-zenless.efi','zenless-unlock',assets=old_assets)
    pe(dest/'new.efi','zenless-unlock',line=b'root=/dev/synthetic quiet splash \n\0',assets=approved)
    pe(dest/'redesign.efi','zenless-unlock',marker=b'redesign',assets=approved)
    pe(dest/'wrong-asset.efi','zenless-unlock',assets=wrong_assets)
    pe(dest/'missing-asset.efi','zenless-unlock',assets={n:v for n,v in approved.items() if n!='bullet.png'})
    pe(dest/'wrong-kernel.efi','zenless-unlock',kernel=b'wrong-kernel',assets=approved)
    pe(dest/'wrong-cmdline.efi','zenless-unlock',line=b'root=/dev/not-allowed splash\0',assets=approved)
    pe(dest/'wrong-theme.efi','omarchy')
    pe(dest/'signed.efi','omarchy',signed=True)
    (dest/'loose-old.img').write_bytes(initrd('zenless-unlock',assets=old_assets))
    (dest/'loose-new.img').write_bytes(initrd('zenless-unlock',assets=approved))
    (dest/'loose-wrong.img').write_bytes(initrd('zenless-unlock',assets=wrong_assets))
