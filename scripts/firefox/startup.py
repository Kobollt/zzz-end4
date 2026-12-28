#!/usr/bin/env python3
"""Opt in to the already installed Custom New Tab on normal Firefox startup."""
import argparse
import datetime
import json
from pathlib import Path
import re
import shutil
import uuid
from install import replace_file

BEGIN = '// BEGIN ZZZ Custom New Tab startup\n'
END = '// END ZZZ Custom New Tab startup\n'
ADDON_ID = 'custom_new_tab@example.com'


def configure(profile: Path):
    user = profile / 'user.js'
    if user.is_symlink():
        raise ValueError('Refusing to overwrite linked user.js')
    addons = json.loads((profile / 'extensions.json').read_text())['addons']
    if not any(a.get('id') == ADDON_ID and a.get('active') and a.get('signedState', -1) > 0 for a in addons):
        raise ValueError('Install and enable signed Custom New Tab first')
    old = user.read_text() if user.is_file() else ''
    if BEGIN in old:
        start = old.index(BEGIN)
        end = old.index(END, start) + len(END)
        old = old[:start] + old[end:]
    # Firefox treats literal about:newtab as the native about page at startup;
    # only BrowserOpenTab normally resolves the extension override. Resolve the
    # installed extension UUID locally, never persist a specific ID in Git.
    # Preserve restore-previous-session preference (3).
    prefs = (profile / 'prefs.js').read_text()
    match = re.search(r'^\s*user_pref\("extensions\.webextensions\.uuids",\s*(".*")\);$', prefs, re.M)
    if not match:
        raise ValueError('Firefox has no local extension UUID mapping yet')
    extension_uuid = str(uuid.UUID(json.loads(json.loads(match.group(1)))[ADDON_ID]))
    homepage = f'moz-extension://{extension_uuid}/index.html'
    modes = re.findall(r'^\s*user_pref\("browser\.startup\.page",\s*(\d+)\);', prefs+'\n'+old, re.M)
    mode = int(modes[-1]) if modes else 1
    block = BEGIN + f'user_pref("browser.startup.homepage", {json.dumps(homepage)});\n'
    if mode == 0:
        block += 'user_pref("browser.startup.page", 1);\n'
    block += END
    backup = profile / ('zzz-startup-backup-' + datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f'))
    backup.mkdir(mode=0o700)
    if user.is_file():
        shutil.copy2(user, backup / 'user.js')
    replace_file(user, old.rstrip() + ('\n\n' if old.strip() else '') + block)
    print('Custom New Tab homepage selected; startup mode:', 1 if mode == 0 else mode)
    print('Backed up old user.js to', backup)
    print('Restart Firefox normally. Session restore preference and data are preserved.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('profile', type=Path)
    configure(parser.parse_args().profile.resolve())
