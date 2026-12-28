import importlib.util
import pathlib
import tempfile
import unittest

script = pathlib.Path(__file__).resolve().parents[2] / "scripts/dolphin/install.py"
spec = importlib.util.spec_from_file_location("style", script)
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


class DolphinStyleTests(unittest.TestCase):
    def test_scoped_scheme_preserves_config(self):
        original = "[General]\nShowFullPath=true\n[UiSettings]\nOther=1\nColorScheme=Custom\n[MainWindow]\nMenuBar=Disabled\n"
        want = original.replace("ColorScheme=Custom", "ColorScheme=ZZZDolphin")
        self.assertEqual(m.scoped_scheme(original), want)
        self.assertEqual(m.scoped_scheme(want), want)

    def test_add_scoped_key_only(self):
        self.assertEqual(m.scoped_scheme("[General]\nKeep=1\n"), "[General]\nKeep=1\n\n[UiSettings]\nColorScheme=ZZZDolphin\n")
        self.assertEqual(m.scoped_scheme("[UiSettings]\n[Other]\nKey=1\n"), "[UiSettings]\nColorScheme=ZZZDolphin\n[Other]\nKey=1\n")

    def test_immutable_or_duplicate_config_refused(self):
        for original in ("[UiSettings]\nColorScheme[$i]=Custom\n", "[UiSettings]\n[UiSettings]\n"):
            with self.assertRaises(ValueError):
                m.scoped_scheme(original)

    def test_desktop_native_exec_only(self):
        wrapper = pathlib.Path('/home/qa/.local/bin/zzz-dolphin')
        original = '[Desktop Entry]\nName=Dolphin\nName[ru]=Проводник\nExec=dolphin %u\nIcon=org.kde.dolphin\nDBusActivatable=true\n[Desktop Action NewWindow]\nExec=/usr/bin/dolphin --new-window %u\n'
        changed = m.desktop_override(original, wrapper)
        self.assertIn('Name[ru]=Проводник', changed)
        self.assertIn('Exec=/home/qa/.local/bin/zzz-dolphin %u', changed)
        self.assertIn('Exec=/home/qa/.local/bin/zzz-dolphin --new-window %u', changed)
        self.assertIn('DBusActivatable=false', changed)
        self.assertEqual(m.desktop_override(changed, wrapper), changed)
        with self.assertRaises(ValueError):
            m.desktop_override(original.replace('Exec=dolphin', 'Exec=flatpak run'), wrapper)

    def test_wrapper_path_spaces_quoted(self):
        value = m.desktop_override('[Desktop Entry]\nExec=dolphin %u\n', pathlib.Path('/home/QA User/zzz-dolphin'))
        self.assertIn('Exec="/home/QA User/zzz-dolphin" %u', value)

    def test_install_backup_no_unrelated_config(self):
        with tempfile.TemporaryDirectory() as path:
            home = pathlib.Path(path)
            config, data, state = home / '.config', home / '.local/share', home / '.local/state'
            config.mkdir()
            rc = config / 'dolphinrc'
            rc.write_text('[General]\nKeep=1\n')
            other = config / 'kdeglobals'
            other.write_text('leave me alone\n')
            desktop = home / 'native.desktop'
            desktop.write_text('[Desktop Entry]\nName=Dolphin\nExec=dolphin %u\nIcon=org.kde.dolphin\n')
            old = rc.read_bytes()
            plan = m.create_plan(home, config, data, desktop)
            self.assertIsNone(m.apply_plan(plan, state, home, False))
            self.assertEqual(rc.read_bytes(), old)
            backup = m.apply_plan(plan, state, home, True)
            self.assertEqual((backup / '.config/dolphinrc').read_bytes(), old)
            self.assertEqual(other.read_text(), 'leave me alone\n')
            self.assertIn('ColorScheme=ZZZDolphin', rc.read_text())
            wrapper = home / '.local/bin/zzz-dolphin'
            self.assertEqual(wrapper.stat().st_mode & 0o777, 0o755)
            self.assertIsNone(m.apply_plan(m.create_plan(home, config, data, desktop), state, home, True))

    def test_symlink_and_custom_wrapper_preserved(self):
        with tempfile.TemporaryDirectory() as path:
            home = pathlib.Path(path)
            config, data = home / '.config', home / '.local/share'
            config.mkdir()
            desktop = home / 'native.desktop'
            desktop.write_text('[Desktop Entry]\nExec=dolphin %u\n')
            (config / 'dolphinrc').symlink_to(desktop)
            with self.assertRaises(ValueError):
                m.create_plan(home, config, data, desktop)
            (config / 'dolphinrc').unlink()
            wrapper = home / '.local/bin/zzz-dolphin'
            wrapper.parent.mkdir(parents=True)
            wrapper.write_text('custom launcher')
            with self.assertRaises(ValueError):
                m.create_plan(home, config, data, desktop)
            self.assertEqual(wrapper.read_text(), 'custom launcher')


if __name__ == '__main__':
    unittest.main()
