#!/usr/bin/env python3
"""Translate the shell's current Matugen colors, atomically, without touching profiles."""
import json
from pathlib import Path
import os
import re
import sys
import tempfile

ROLES = {
    'surface': 'surface', 'low': 'surface_container_low', 'container': 'surface_container',
    'high': 'surface_container_high', 'on-surface': 'on_surface', 'muted': 'on_surface_variant',
    'primary': 'primary', 'on-primary': 'on_primary', 'secondary-container': 'secondary_container',
    'on-secondary-container': 'on_secondary_container', 'outline-variant': 'outline_variant', 'error': 'error',
}


def sync(source: Path, destination: Path):
    roles = json.loads(source.read_text())
    values = {css: roles[role] for css, role in ROLES.items()}
    if not all(isinstance(value, str) and re.fullmatch(r'#[0-9a-fA-F]{6}', value) for value in values.values()):
        raise ValueError('Matugen returned invalid color values')
    channels = [int(values['surface'][i:i+2],16)/255 for i in (1,3,5)]
    rgb = [v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4 for v in channels]
    luminance = sum(v*w for v,w in zip(rgb,(.2126,.7152,.0722)))
    scheme = 'light' if luminance > .179 else 'dark'
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode='w', dir=destination.parent, delete=False, encoding='utf-8') as fp:
        draft = Path(fp.name)
        fp.write('/* Generated from Matugen; edit chrome.css for layout. */\n:root {\n')
        fp.writelines(f'  --zzz-{key}: {value};\n' for key, value in values.items())
        fp.write(f'  --zzz-scheme: {scheme};\n')
        fp.write('}\n')
    try:
        draft.chmod(0o644)
        draft.replace(destination)
    finally:
        draft.unlink(missing_ok=True)


def main():
    base = Path(os.environ.get('XDG_STATE_HOME', Path.home() / '.local/state')) / 'quickshell/user/generated'
    destination = base / 'firefox/colors.css'
    # The wallpaper hook is no-op unless Firefox styling was explicitly installed.
    if len(sys.argv) > 1 and sys.argv[1] == '--installed-only' and not destination.is_file():
        return
    sync(base / 'colors.json', destination)

if __name__ == '__main__':
    main()
