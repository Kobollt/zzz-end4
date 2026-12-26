import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts/hyprland"))
from edit_keybind import update
from get_keybinds import parse_keys


class EditorTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        base = Path(folder.name)
        self.path = base / "hyprland/keybinds.lua"
        self.path.parent.mkdir()
        self.original = '-- Shell\nhl.bind("SUPER + Slash", hl.dsp.global("quickshell:cheatsheetToggle"))\n'
        self.path.write_text(self.original)
        custom = base / "custom/keybinds.lua"
        custom.parent.mkdir()
        custom.write_text('hl.bind("CTRL + SUPER + Q", hl.dsp.window.close())\n')

    def test_edit_and_backup(self):
        bind = parse_keys(str(self.path))["keybinds"][0]
        update(self.path, bind["line"], bind["chord"], "SUPER + F10")
        self.assertEqual(self.path.read_text(), self.original.replace("Slash", "F10"))
        self.assertEqual(self.path.with_suffix(".lua.zzz-backup").read_text(), self.original)

    def test_reject_conflict_invalid_or_stale(self):
        for old, new in [("SUPER + Slash", "SUPER + CTRL + q"),
                         ("SUPER + Slash", 'Tab")'),
                         ("SUPER + Slash", "NoSuchKey"),
                         ("SUPER + Tab", "F9")]:
            with self.assertRaises(ValueError):
                update(self.path, 1, old, new)
            self.assertEqual(self.path.read_text(), self.original)
