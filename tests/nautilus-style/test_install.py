import importlib.util
from pathlib import Path
import unittest
import tempfile

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("installer", ROOT / "scripts/nautilus/install.py")
installer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(installer)


class InstallTests(unittest.TestCase):
    def setUp(self):
        self.style = installer.SOURCE.read_bytes()

    def test_is_scoped(self):
        import re
        source = re.sub(rb"/\*.*?\*/", b"", self.style, flags=re.S)
        for prefix in re.findall(rb"(^|\})([^{}]+)\{", source):
            for selector in prefix[1].split(b","):
                self.assertTrue(selector.strip().startswith(b"window.nautilus-window"), selector)

    def test_append_and_idempotency(self):
        before = b"/* user unrelated */\nbutton { color: red; }\n"
        actual = installer.managed_css(before, self.style)
        self.assertTrue(actual.startswith(before))
        self.assertEqual(installer.managed_css(actual, self.style), actual)

    def test_replace_exact_old_block(self):
        before, after = b"other rules \n", b"\n/* another unrelated rule */"
        old = installer.START + b" */\nold\n" + installer.END
        result = installer.managed_css(before + old + after, self.style)
        self.assertEqual(result, before + self.style.rstrip(b"\n") + after)

    def test_refuse_damaged_marker(self):
        for broken in (installer.START, installer.END, self.style * 2):
            with self.assertRaises(ValueError):
                installer.managed_css(broken, self.style)

    def test_preview_apply_and_preserve(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            config, state = root / "config", root / "state"
            target = config / "gtk-4.0/gtk.css"
            target.parent.mkdir(parents=True)
            existing = b"button { color: red; }"
            target.write_bytes(existing)
            installer.install(config, state)
            self.assertEqual(target.read_bytes(), existing)
            installer.install(config, state, apply=True)
            self.assertTrue(target.read_bytes().startswith(existing + b"\n"))
            backups = list(state.glob("zzz-end4/backups/nautilus-*/gtk.css"))
            self.assertEqual(len(backups), 1)
            self.assertEqual(backups[0].read_bytes(), existing)
            installer.install(config, state, apply=True)
            self.assertEqual(len(list(state.glob("zzz-end4/backups/nautilus-*/gtk.css"))), 1)

    def test_refuse_symlink(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            target = root / "config/gtk-4.0/gtk.css"
            target.parent.mkdir(parents=True)
            other = root / "preserve"
            other.write_bytes(b"untouched")
            target.symlink_to(other)
            with self.assertRaises(ValueError):
                installer.install(root / "config", root / "state", apply=True)
            self.assertEqual(other.read_bytes(), b"untouched")


if __name__ == "__main__":
    unittest.main()
