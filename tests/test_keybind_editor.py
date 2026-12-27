import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts/hyprland"))
from edit_keybind import create, update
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
        self.assertEqual(self.path.read_text(), self.original.replace("Slash", "F10").replace("hl.bind", "-- zzz-default: SUPER + Slash\nhl.bind"))
        self.assertEqual(self.path.with_suffix(".lua.zzz-backup").read_text(), self.original)

    def test_reject_conflict_invalid_or_stale(self):
        for old, new in [("SUPER + Slash", "SUPER + CTRL + q"),
                         ("SUPER + Slash", 'Tab")'),
                         ("SUPER + Slash", "NoSuchKey"),
                         ("SUPER + Tab", "F9")]:
            with self.assertRaises(ValueError):
                update(self.path, 1, old, new)
            self.assertEqual(self.path.read_text(), self.original)

    def test_reset_after_multiple_edits(self):
        update(self.path, 1, "SUPER + Slash", "WIN + F8")
        update(self.path, 2, "SUPER + F8", "CTRL + F9")
        binding = parse_keys(str(self.path))["keybinds"][0]
        self.assertEqual(binding["defaultChord"], "SUPER + Slash")
        update(self.path, binding["line"], binding["chord"], binding["defaultChord"])
        self.assertEqual(self.path.read_text(), self.original)
        self.assertNotIn("defaultChord", parse_keys(str(self.path))["keybinds"][0])

    def test_custom_command_mouse_and_reset(self):
        path = self.path.parent.parent / "custom/keybinds.lua"
        name = 'Пример "test"'
        create(path, "WIN + mouse:275", name, 'printf "(hello"')
        initial = path.read_text()
        create(path, "ALT + mouse_up", "Next", "true")
        rows = parse_keys(str(path))["keybinds"]
        self.assertEqual([b["comment"] for b in rows[-2:]], [name, "Next"])
        update(path, rows[-2]["line"], "SUPER + mouse:275", "ALT + mouse_down")
        row = parse_keys(str(path))["keybinds"][-2]
        self.assertEqual(row["defaultChord"], "SUPER + mouse:275")
        update(path, row["line"], row["chord"], row["defaultChord"])
        self.assertTrue(path.read_text().startswith(initial))

    def test_conflict_with_default_and_invalid_inputs(self):
        path = self.path.parent.parent / "custom/keybinds.lua"
        initial = path.read_text()
        for chord in ["WIN + /", "mouse:272", "mouse:273", "CTRL + mouse:0", 'WIN + mouse:272")', "WIN + F999"]:
            with self.assertRaises(ValueError):
                create(path, chord, "Action", "true")
        for label, command in [("", "true"), ("Action", ""), ("Action", "a\nb")]:
            with self.assertRaises(ValueError):
                create(path, "WIN + F10", label, command)
        self.assertEqual(initial, path.read_text())

    def test_drag_preserves_mouse_option(self):
        self.path.write_text('hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })\n')
        with self.assertRaises(ValueError):
            update(self.path, 0, "SUPER + mouse:272", "ALT + F6")
        update(self.path, 0, "SUPER + mouse:272", "WIN + ALT + mouse:274")
        self.assertIn('hl.bind("SUPER + ALT + mouse:274", hl.dsp.window.drag(), { mouse = true })', self.path.read_text())

    def test_new_file_and_conflict_on_restore(self):
        path = self.path.parent.parent / "custom/keybinds.lua"
        path.unlink()
        create(path, "WIN + F9", "Test", "true")
        update(path, 0, "SUPER + F9", "WIN + F10")
        create(path, "WIN + F9", "Other", "true")
        with self.assertRaises(ValueError):
            update(path, 1, "SUPER + F10", "WIN + F9")
        self.assertEqual(len(parse_keys(str(path))["keybinds"]), 2)
