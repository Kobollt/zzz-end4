import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts/hyprland"))
from edit_keybind import create, restore, update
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

    def test_conflict_identifies_multiline_app_binding(self):
        self.path.write_text(self.original + '''hl.bind("SUPER + D", function()
    dofile(os.getenv("HOME") .. "/.config/hypr/hyprland/scripts/apps/discord.lua")
end)
''')
        path = self.path.parent.parent / "custom/keybinds.lua"
        before = path.read_bytes()
        rows = parse_keys(str(self.path))["keybinds"]
        self.assertEqual(rows[-1]["comment"], "Launch Discord")
        with self.assertRaisesRegex(ValueError, r"Shortcut already used: Launch Discord \(SUPER \+ D\)"):
            create(path, "WIN + D", "Scratchpad", "pypr toggle term")
        self.assertEqual(path.read_bytes(), before)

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

    def test_edit_fields_in_nested_custom_section_and_delete(self):
        path = self.path.parent.parent / "custom/keybinds.lua"
        before = path.read_text() + "--##! Custom actions\n"
        path.write_text(before)
        create(path, "WIN + F8", "Original", 'printf "(old"')
        def read_row():
            return parse_keys(str(path))["children"][0]["keybinds"][0]
        row = read_row()
        self.assertEqual(row["customCommand"], 'printf "(old"')
        command = 'printf "Тест (1)" && echo \\done'
        update(path, row["line"], row["chord"], "ALT + mouse:275",
               revision=row["revision"], name='New "name"', command=command)
        row = read_row()
        self.assertEqual(row["customCommand"], command)
        self.assertEqual(row["comment"], 'New "name"')
        self.assertEqual(row["defaultChord"], "SUPER + F8")
        update(path, row["line"], row["chord"], row["chord"],
               revision=row["revision"], name="Updated", command="true")
        row = read_row()
        self.assertEqual(row["comment"], "Updated")
        self.assertEqual(row["customCommand"], "true")
        self.assertEqual(row["defaultChord"], "SUPER + F8")
        last = path.read_bytes()
        update(path, row["line"], row["chord"], "", revision=row["revision"], delete=True)
        self.assertEqual(path.read_text(), before)
        self.assertEqual(path.with_suffix(".lua.zzz-backup").read_bytes(), last)

    def test_cannot_modify_stale_commands(self):
        path = self.path.parent.parent / "custom/keybinds.lua"
        create(path, "WIN + F8", "Original", "true")
        row = parse_keys(str(path))["keybinds"][-1]
        for target, replacement in [
                (path, 'hl.dsp.exec_cmd("false")'),
                (path, 'hl.dsp.exec_cmd("true" .. variable)')]:
            target.write_text('hl.bind("SUPER + F8", ' + replacement + ', { description = "Original" })\n')
            before = target.read_bytes()
            for options in [dict(delete=True), dict(name="new", command="false")]:
                with self.assertRaises(ValueError):
                    update(target, 0, "SUPER + F8", "ALT + F8", revision=row["revision"], **options)
                self.assertEqual(target.read_bytes(), before)

    def test_delete_standalone_bindings_in_both_files(self):
        for folder in ("custom", "hyprland"):
            path = self.path.parent.parent / folder / "keybinds.lua"
            block = 'hl.bind("ALT + A", function()\n    run(")") -- )\nend)\n'
            path.write_text(self.original + block)
            first, second = parse_keys(str(path))["keybinds"]
            path.write_text(self.original + block.replace("run", "other"))
            with self.assertRaises(ValueError):
                update(path, second["line"], second["chord"], "", revision=second["deleteRevision"], delete=True)
            path.write_text(self.original + block)
            for row in (second, first):
                update(path, row["line"], row["chord"], "", revision=row["deleteRevision"], delete=True)
                self.assertEqual(path.read_text(), self.original if row is second else "-- Shell\n")
            path.write_text(self.original.rstrip() + "; other()\n")
            self.assertNotIn("deleteRevision", parse_keys(str(path))["keybinds"][0])

    def test_edit_lua_and_shell_preserves_options(self):
        for folder in ("hyprland", "custom"):
            path = self.path.parent.parent / folder / "keybinds.lua"
            path.write_text('hl.bind("SUPER + mouse:272", function()\n    run(")")\nend, { mouse = true }) -- note\n')
            def edit(command, lua):
                row = parse_keys(str(path))["keybinds"][0]
                update(path, row["line"], row["chord"], row["chord"], revision=row["revision"],
                       name='Action "A"', command=command, lua=lua)
                saved = parse_keys(str(path))["keybinds"][0]
                self.assertEqual(saved["comment"], 'Action "A"')
                self.assertEqual(saved["customCommand"], command)
                self.assertIn("mouse = true }) -- note", path.read_text())
            edit('function() run(")") end', True)
            self.assertIn("function()\n", path.read_text())
            edit('echo "hi"', False)
            edit('hl.dsp.focus({ direction = "l" })', True)
            before = path.read_bytes()
            with self.assertRaises(ValueError):
                edit("hl.dsp.focus(", True)
            self.assertEqual(path.read_bytes(), before)

    def test_restore_action_after_multiple_edits(self):
        for initial in (self.original, 'hl.bind("ALT + F8", function()\n    run(")")\nend, { locked = true })\n'):
            self.path.write_text(initial)
            def row():
                return parse_keys(str(self.path))["keybinds"][0]
            for key in (row()["chord"], "ALT + F9", "ALT + F10"):
                b = row()
                update(self.path, b["line"], b["chord"], key, revision=b["revision"],
                       name="Changed " + key, command="echo test")
                self.assertIn("defaultChord", row())
            b = row()
            with self.assertRaises(ValueError):
                restore(self.path, b["line"], b["chord"], "stale")
            restore(self.path, b["line"], b["chord"], b["revision"])
            self.assertEqual(self.path.read_text(), initial)

    def test_restore_created_shortcut_with_legacy_marker(self):
        path = self.path.parent.parent / "custom/keybinds.lua"
        create(path, "WIN + F8", "Test", "true")
        original = path.read_bytes()
        update(path, 1, "SUPER + F8", "ALT + F8")
        b = parse_keys(str(path))["keybinds"][-1]
        update(path, b["line"], b["chord"], b["chord"], name="Other",
               command="true", revision=b["revision"])
        b = parse_keys(str(path))["keybinds"][-1]
        restore(path, b["line"], b["chord"], b["revision"])
        self.assertEqual(path.read_bytes(), original)

    def test_conflicting_chord_does_not_change_action(self):
        path = self.path.parent.parent / "custom/keybinds.lua"
        create(path, "WIN + F9", "Before", "true")
        before = path.read_bytes()
        row = parse_keys(str(path))["keybinds"][-1]
        with self.assertRaises(ValueError):
            update(path, row["line"], row["chord"], "WIN + /",
                   revision=row["revision"], name="After", command="false")
        self.assertEqual(path.read_bytes(), before)
