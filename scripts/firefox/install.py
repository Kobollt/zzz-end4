#!/usr/bin/env python3
"""Opt-in install for an explicit Firefox profile, retaining existing custom CSS and prefs."""
import argparse
import datetime
import os
from pathlib import Path
import shutil
import tempfile
from palette import sync

BEGIN = '// BEGIN ZZZ Firefox appearance\n'
END = '// END ZZZ Firefox appearance\n'
PREFS = BEGIN + '''user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);
user_pref("browser.fullscreen.autohide", false);
user_pref("sidebar.verticalTabs", false);
user_pref("browser.tabs.tabMinWidth", 72);
user_pref("browser.tabs.hoverPreview.showThumbnails", true);
''' + END


def replace_file(path: Path, content: str):
    with tempfile.NamedTemporaryFile(mode='w', dir=path.parent, delete=False, encoding='utf-8') as fp:
        draft = Path(fp.name)
        fp.write(content)
    try:
        draft.chmod(0o600)
        draft.replace(path)
    finally:
        draft.unlink(missing_ok=True)


def install(profile: Path, base: Path):
    if not (profile / 'prefs.js').is_file():
        raise ValueError('Choose an existing Firefox profile directory with prefs.js')
    chrome = profile / 'chrome'
    bundle = chrome / 'zzz-firefox'
    for path in (chrome, bundle, profile / 'user.js', chrome / 'userChrome.css', chrome / 'userContent.css'):
        if path.is_symlink():
            raise ValueError(f'Refusing to overwrite linked configuration: {path.name}')
    backup = profile / ('zzz-style-backup-' + datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f'))
    backup.mkdir(mode=0o700)
    for old in (chrome / 'userChrome.css', chrome / 'userContent.css', profile / 'user.js'):
        if old.is_file():
            shutil.copy2(old, backup / old.name)
    if bundle.is_dir():
        shutil.copytree(bundle, backup / 'zzz-firefox', symlinks=True)
    state = base / 'firefox/colors.css'
    sync(base / 'colors.json', state)
    bundle.mkdir(parents=True, exist_ok=True)
    for name in ('chrome.css', 'content.css'):
        replace_file(bundle / name, Path(__file__).with_name(name).read_text())
    colors = bundle / 'colors.css'
    if colors.exists() or colors.is_symlink():
        colors.unlink()
    colors.symlink_to(state)
    for target, source in [('userChrome.css', 'chrome.css'), ('userContent.css', 'content.css')]:
        path = chrome / target
        old = path.read_text() if path.is_file() else ''
        marker = f'@import url("zzz-firefox/colors.css");\n@import url("zzz-firefox/{source}");\n'
        if marker not in old:
            # Our own opt-in style is loaded after existing imports but before
            # existing rules; old site/style overrides remain authoritative.
            replace_file(path, marker + old)
    user = profile / 'user.js'
    old = user.read_text() if user.is_file() else ''
    if BEGIN in old:
        if END not in old:
            raise ValueError('Existing ZZZ preference block is incomplete')
        start = old.index(BEGIN); end = old.index(END, start) + len(END)
        old = old[:start] + old[end:]
    replace_file(user, old.rstrip() + ('\n\n' if old.strip() else '') + PREFS)
    print('Backed up existing style/preferences to', backup)
    print('Restart Firefox normally when convenient; no browser processes were stopped.')

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('profile', type=Path, help='Explicit Firefox profile path')
    args = parser.parse_args()
    base = Path(os.environ.get('XDG_STATE_HOME', Path.home() / '.local/state')) / 'quickshell/user/generated'
    install(args.profile.resolve(), base)
