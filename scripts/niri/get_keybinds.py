#!/usr/bin/env python3
"""Read Niri's real KDL shortcuts for the shell's read-only cheatsheet.

This is not a config editor. Parse node boundaries rather than matching lines so
multiline actions, comments, raw strings and inline includes are not mistaken for
bindings. The compositor remains responsible for complete KDL validation.
"""

import argparse
import json
from dataclasses import dataclass, field
from pathlib import Path
import re
import sys


MAX_CONFIG_SIZE = 2 * 1024 * 1024
MAX_INCLUDE_DEPTH = 24


@dataclass
class Node:
    name: str
    args: list[str] = field(default_factory=list)
    props: dict[str, str] = field(default_factory=dict)
    children: list['Node'] = field(default_factory=list)


def tokens(text):
    """KDL v1/v2 token subset used by Niri, preserving node delimiters."""
    i = 0
    while i < len(text):
        c = text[i]
        if c in ' \t\r\ufeff':
            i += 1
        elif c == '\\' and re.match(r'\\[ \t]*(?://[^\n]*)?\n', text[i:]):
            i += re.match(r'\\[ \t]*(?://[^\n]*)?\n', text[i:]).end()
        elif text.startswith('//', i):
            end = text.find('\n', i + 2)
            i = len(text) if end < 0 else end
        elif text.startswith('/*', i):
            level = 1
            i += 2
            while level and i < len(text):
                if text.startswith('/*', i):
                    level += 1; i += 2
                elif text.startswith('*/', i):
                    level -= 1; i += 2
                else:
                    i += 1
            if level:
                raise ValueError('Unterminated block comment')
        elif text.startswith('/-', i):
            yield ('skip', '/-'); i += 2
        elif c in '{}=;\n()':
            yield (c, c); i += 1
        else:
            raw = re.match(r'(?:r(\#*)|(\#+))("{3}|\")', text[i:])
            if raw:
                endmark = raw[3] + (raw[1] if raw[1] is not None else raw[2])
                start = i + raw.end()
                end = text.find(endmark, start)
                if end < 0:
                    raise ValueError('Unterminated raw string')
                yield ('string', text[start:end]); i = end + len(endmark)
            elif c == '"':
                delim = '"""' if text.startswith('"""', i) else '"'
                start = i + len(delim)
                j = start
                while j < len(text) and not text.startswith(delim, j):
                    j += 2 if text[j] == '\\' else 1
                if j >= len(text):
                    raise ValueError('Unterminated quoted string')
                value = text[start:j]
                try:
                    value = json.loads('"' + value + '"')
                except ValueError:
                    pass  # KDL-specific escapes, not needed for action names.
                yield ('string', value); i = j + len(delim)
            else:
                j = i
                while (j < len(text) and text[j] not in '{}=;\n()" \t\r'
                       and not any(text.startswith(marker, j) for marker in ('//', '/*', '/-'))):
                    j += 1
                if j == i:
                    raise ValueError('Unexpected token in config')
                yield ('word', text[i:j]); i = j


class Reader:
    def __init__(self, text):
        self.items = list(tokens(text)) + [('eof', '')]
        self.index = 0

    def kind(self):
        return self.items[self.index][0]

    def pop(self):
        item = self.items[self.index]
        if item[0] != 'eof':
            self.index += 1
        return item

    def value(self):
        if self.kind() == '(':
            self.pop()
            self.value()
            if self.pop()[0] != ')':
                raise ValueError('Invalid type annotation')
        kind, value = self.pop()
        if kind not in ('word', 'string'):
            raise ValueError('Expected a node or argument')
        return value

    def document(self, nested=False):
        result = []
        while self.kind() != 'eof':
            if self.kind() in ('\n', ';'):
                self.pop(); continue
            if self.kind() == '}':
                if not nested:
                    raise ValueError('Unexpected closing brace')
                self.pop(); return result
            disabled = self.kind() == 'skip'
            if disabled:
                self.pop()
            node = self.node()
            if not disabled:
                result.append(node)
        if nested:
            raise ValueError('Unterminated child block')
        return result

    def node(self):
        node = Node(self.value())
        while self.kind() not in ('\n', ';', '}', 'eof'):
            disabled = self.kind() == 'skip'
            if disabled:
                self.pop()
            if self.kind() == '{':
                self.pop()
                children = self.document(nested=True)
                if not disabled:
                    node.children = children
                continue
            value = self.value()
            if self.kind() == '=':
                self.pop()
                assigned = self.value()
                if not disabled:
                    node.props[value] = assigned
            elif not disabled:
                node.args.append(value)
        return node


def root_nodes(path, stack=()):
    path = path.expanduser().resolve()
    if path in stack or len(stack) >= MAX_INCLUDE_DEPTH:
        raise ValueError('Recursive or too-deep Niri include')
    with path.open(encoding='utf-8') as config:
        text = config.read(MAX_CONFIG_SIZE + 1)
    if len(text) > MAX_CONFIG_SIZE:
        raise ValueError('Niri config too large')
    for node in Reader(text).document():
        if node.name == 'include' and node.args:
            target = Path(node.args[0]).expanduser()
            if not target.is_absolute():
                target = path.parent / target
            if node.props.get('optional') in ('true', '#true') and not target.exists():
                continue
            yield from root_nodes(target, (*stack, path))
        else:
            yield node


MODS = {'super': 'SUPER', 'win': 'SUPER', 'alt': 'ALT', 'ctrl': 'CTRL',
        'control': 'CTRL', 'shift': 'SHIFT', 'mod5': 'ALTGR',
        'iso_level3_shift': 'ALTGR', 'iso_level5_shift': 'LEVEL5'}
MOD_ORDER = ['SUPER', 'CTRL', 'ALT', 'SHIFT', 'ALTGR', 'LEVEL5']
KEY_LABELS = {'return': 'Enter', 'space': 'Space', 'escape': 'Esc',
              'backspace': 'Backspace', 'left': '←', 'right': '→', 'up': '↑', 'down': '↓',
              'wheelscrollup': 'Wheel ↑', 'wheelscrolldown': 'Wheel ↓',
              'wheelscrollleft': 'Wheel ←', 'wheelscrollright': 'Wheel →',
              'mouseleft': 'Mouse L', 'mouseright': 'Mouse R', 'mousemiddle': 'Middle',
              'mouseforward': 'Mouse 5', 'mouseback': 'Mouse 4',
              'xf86audioraisevolume': 'Vol ↑', 'xf86audiolowervolume': 'Vol ↓',
              'xf86audiomute': 'Mute', 'xf86audioplay': 'Play', 'xf86audiopause': 'Pause',
              'xf86audioprev': 'Prev', 'xf86audionext': 'Next',
              'xf86monbrightnessup': 'Light ↑', 'xf86monbrightnessdown': 'Light ↓'}


def chord_parts(name, mod_key):
    parts = name.split('+')
    if not parts or not parts[-1]:
        return None
    mods = []
    for part in parts[:-1]:
        lower = part.lower()
        key = MODS.get(mod_key.lower() if lower == 'mod' else lower)
        if key is None:
            return None
        mods.append(key)
    key = parts[-1]
    return sorted(set(mods), key=MOD_ORDER.index), key


def command_label(action):
    name, args = action.name, action.args
    if name not in ('spawn', 'spawn-sh'):
        label = name.replace('-', ' ').capitalize()
        # Numeric workspace ids and other non-sensitive action selectors are useful.
        if (name.startswith(('focus-workspace', 'move-window-to-workspace', 'move-column-to-workspace',
                             'switch-layout')) and args):
            label += ' ' + args[0]
        category = ('Workspaces' if 'workspace' in name else
                    'Windows' if any(word in name for word in ('window', 'column', 'floating', 'fullscreen', 'monitor')) else
                    'Capture' if 'screenshot' in name else
                    'System' if name in ('quit', 'power-off-monitors', 'power-on-monitors', 'switch-layout') else
                    'Shell' if 'overview' in name or 'hotkey' in name else 'Custom')
        return label, category
    if not args:
        return 'Launch command', 'Custom'
    executable = Path(args[0]).name if name == 'spawn' else ''
    if executable == 'qs' and 'call' in args:
        idx = args.index('call')
        if idx + 2 < len(args):
            target, method = args[idx + 1:idx + 3]
            labels = {('cheatsheet', 'toggle'): 'Toggle shortcuts', ('settings', 'toggle'): 'Toggle settings',
                      ('search', 'clipboardToggle'): 'Clipboard history', ('search', 'workspacesToggle'): 'Window overview',
                      ('sidebarLeft', 'toggle'): 'Toggle left sidebar', ('sidebarRight', 'toggle'): 'Toggle right sidebar',
                      ('wallpaperSelector', 'toggle'): 'Choose wallpaper', ('wallpaperSelector', 'random'): 'Random wallpaper',
                      ('lock', 'activate'): 'Lock screen', ('session', 'toggle'): 'Session menu'}
            return labels.get((target, method), re.sub(r'(?<=[a-z])(?=[A-Z])', ' ', target + ' ' + method).capitalize()), 'Shell'
    if executable == 'zzz-keybind.py' and len(args) > 1:
        target = args[1]
        if target == 'launch' and len(args) > 2:
            return 'Launch ' + args[2], 'Apps'
        labels = {'scratchpad': 'Toggle terminal scratchpad', 'minimize': 'Minimize window',
                  'show-minimized': 'Toggle minimized windows', 'zoom': 'Toggle zoom', 'zoom-in': 'Zoom in'}
        return labels.get(target, target.replace('-', ' ').capitalize()), 'Windows'
    combined = args[0] if name == 'spawn-sh' else ' '.join(args)
    for needle, label, category in (
        ('playerctl play-pause', 'Play / pause', 'Media'), ('playerctl previous', 'Previous track', 'Media'),
        ('playerctl next', 'Next track', 'Media'), ('wpctl set-volume', 'Adjust volume', 'Media'),
        ('wpctl set-mute', 'Toggle mute', 'Media'), ('brightnessctl', 'Adjust brightness', 'Media'),
        ('systemctl suspend', 'Suspend', 'System'), ('record.sh', 'Record screen', 'Capture'),
        ('hyprpicker', 'Color picker', 'Capture'), ('qs -c zzz-end4 kill', 'Restart shell', 'Shell')):
        if needle in combined:
            if needle == 'wpctl set-volume':
                label = 'Volume up' if re.search(r'%\+', combined) else 'Volume down' if re.search(r'%-', combined) else label
            if needle == 'brightnessctl':
                label = 'Brightness up' if re.search(r'%\+', combined) else 'Brightness down' if re.search(r'%-', combined) else label
            return label, category
    # Do not publish arbitrary argument strings; they may contain private paths or tokens.
    if executable in ('kitty', 'foot', 'alacritty', 'xdg-terminal-exec'):
        return 'Open terminal' if executable == 'xdg-terminal-exec' else 'Open ' + executable, 'Apps'
    return ('Launch ' + executable, 'Apps') if executable else ('Run shell command', 'Custom')


def read_bindings(path):
    nodes = list(root_nodes(path))
    mod_key = 'Super'
    for node in nodes:
        if node.name == 'input':
            for option in node.children:
                if option.name == 'mod-key' and option.args:
                    mod_key = option.args[0]
    bindings = {}
    for node in nodes:
        if node.name != 'binds':
            continue
        for bind in node.children:
            parts = chord_parts(bind.name, mod_key)
            if parts is None or not bind.children:
                continue
            mods, key = parts
            identity = (tuple(mods), key.lower())
            title = bind.props.get('hotkey-overlay-title')
            if title in ('null', '#null') or title == '':
                bindings.pop(identity, None)
                continue
            label, category = command_label(bind.children[0])
            display_key = KEY_LABELS.get(key.lower(), key.upper() if len(key) == 1 else key)
            bindings[identity] = {'key': display_key, 'mods': mods,
                                  'chord': ' + '.join((*mods, display_key)),
                                  'comment': title or label, 'category': category}
    return list(bindings.values())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--path', type=Path, required=True)
    args = parser.parse_args()
    try:
        print(json.dumps({'rows': read_bindings(args.path), 'error': ''}, ensure_ascii=False))
    except (OSError, ValueError, RecursionError):
        # The panel reports a non-sensitive error without leaking command config.
        print(json.dumps({'rows': [], 'error': 'Could not read the Niri shortcut configuration'}))
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
