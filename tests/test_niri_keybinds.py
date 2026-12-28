#!/usr/bin/env python3
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / 'scripts/niri/get_keybinds.py'
spec = importlib.util.spec_from_file_location('niri_keybinds', SCRIPT)
module = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = module
spec.loader.exec_module(module)


class TestNiriKeybinds(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.config = self.root / 'config.kdl'

    def write(self, text):
        self.config.write_text(text)

    def rows(self):
        return {r['chord']: r for r in module.read_bindings(self.config)}

    def test_actual_laptop_style_and_safe_titles(self):
        self.write('''
input { keyboard { xkb { layout "us,ru"; }; }; }
window-rule { match app-id=r#"^kitty{0,1}$"#; open-floating true; }
binds {
    Mod+A repeat=false { spawn "/home/qa/.config/niri/scripts/zzz-keybind.py" "scratchpad"; }
    Mod+Shift+X repeat=false { spawn "/home/qa/.config/niri/scripts/zzz-keybind.py" "show-minimized"; }
    Mod+Slash repeat=false { spawn "qs" "-c" "zzz-end4" "ipc" "call" "cheatsheet" "toggle"; }
    Mod+Return { spawn "kitty" "-1"; }
    XF86AudioRaiseVolume allow-when-locked=true { spawn-sh "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+ -l 1.5"; }
    Mod+Ctrl+Left { focus-workspace-up; }
    Mod+3 { focus-workspace 3; }
    Mod+Shift+WheelScrollDown { move-window-to-workspace-up focus=false; }
    Mod+B hotkey-overlay-title="Custom title" { spawn "a-command" "private-token="; }
    Mod+F { spawn "custom-app" "private-token="; }
}
''')
        rows = self.rows()
        self.assertEqual(len(rows), 10)
        self.assertEqual(rows['SUPER + A']['comment'], 'Toggle terminal scratchpad')
        self.assertEqual(rows['SUPER + SHIFT + X']['comment'], 'Toggle minimized windows')
        self.assertEqual(rows['SUPER + Slash']['comment'], 'Toggle shortcuts')
        self.assertEqual(rows['SUPER + Enter']['comment'], 'Open kitty')
        self.assertEqual(rows['Vol ↑']['comment'], 'Volume up')
        self.assertEqual(rows['SUPER + CTRL + ←']['category'], 'Workspaces')
        self.assertEqual(rows['SUPER + 3']['comment'], 'Focus workspace 3')
        self.assertEqual(rows['SUPER + SHIFT + Wheel ↓']['category'], 'Workspaces')
        self.assertEqual(rows['SUPER + B']['comment'], 'Custom title')
        self.assertEqual(rows['SUPER + F']['comment'], 'Launch custom-app')
        self.assertNotIn('private-token', json.dumps(rows))

    def test_includes_order_hidden_and_aliases(self):
        (self.root / 'a.kdl').write_text('''
binds {
    Win+Shift+A hotkey-overlay-title="Old A" { close-window; }
    Mod+B hotkey-overlay-title="Old B" { close-window; }
    Mod+C { close-window; }
}
include "sub/b.kdl"
''')
        (self.root / 'sub').mkdir()
        (self.root / 'sub/b.kdl').write_text('''
binds {
    Shift+Mod+A hotkey-overlay-title="New A" { fullscreen-window; }
    Mod+B hotkey-overlay-title=null { close-window; }
    Mod+D { focus-workspace 4; }
}
''')
        self.write('''
include "a.kdl"
include optional=true "missing.kdl"
// includes are expanded in order; config owns final C
binds { Mod+C hotkey-overlay-title="New C" { close-window; }; }
''')
        rows = self.rows()
        self.assertEqual(set(rows), {'SUPER + SHIFT + A', 'SUPER + C', 'SUPER + D'})
        self.assertEqual(rows['SUPER + SHIFT + A']['comment'], 'New A')
        self.assertEqual(rows['SUPER + C']['comment'], 'New C')

    def test_multiline_comments_and_escaped_strings(self):
        self.write('''
// binds { Mod+A { fake; }; }
/* outer /* nested */ binds { Mod+B { fake; }; } */
/-binds { Mod+C { fake; }; }
binds {
    /- Mod+D { fake; }
    Mod+E hotkey-overlay-title="Quotes \\"hello\\"; { }" {
        spawn-sh r#"echo '}; // /* private'"#;
    }
    Mod+F /-hotkey-overlay-title="Wrong" { focus-column-left; }
    "Mod+G" repeat=false \\
        hotkey-overlay-title="Line continued" { close-window; }
}
''')
        rows = self.rows()
        self.assertEqual(set(rows), {'SUPER + E', 'SUPER + F', 'SUPER + G'})
        self.assertEqual(rows['SUPER + E']['comment'], 'Quotes "hello"; { }')
        self.assertEqual(rows['SUPER + F']['comment'], 'Focus column left')
        self.assertEqual(rows['SUPER + G']['comment'], 'Line continued')

    def test_configured_mod_key(self):
        self.write('input { mod-key "Control"; }\nbinds { Mod+Shift+Q { close-window; }; }')
        self.assertEqual(set(self.rows()), {'CTRL + SHIFT + Q'})

    def test_invalid_config_and_recursive_include_fail_cleanly(self):
        self.write('include "config.kdl"')
        result = subprocess.run([sys.executable, '-B', str(SCRIPT), '--path', str(self.config)],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(json.loads(result.stdout)['rows'], [])
        self.assertTrue(json.loads(result.stdout)['error'])
        self.write('binds { Mod+A { close-window; }')
        with self.assertRaises(ValueError):
            self.rows()


if __name__ == '__main__':
    unittest.main()
