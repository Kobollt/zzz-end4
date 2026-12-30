#!/usr/bin/env python3
"""Run the actual installer in isolated homes; never access the live profile."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
INSTALLER = ROOT / "scripts/install-dotfiles.py"
SOURCE = ROOT / "dotfiles/.config/niri"
NIRI_FILES = {p.relative_to(SOURCE) for p in SOURCE.rglob("*.kdl")}


class NiriInstallTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.home = Path(self.tmp.name)
        self.env = os.environ.copy()
        self.env.pop("XDG_CONFIG_HOME", None)
        self.env["HOME"] = str(self.home)
        self.niri = self.home / ".config/niri"

    def run_installer(self, *args):
        result = subprocess.run([sys.executable, str(INSTALLER), *args], env=self.env,
                                capture_output=True, text=True, check=True)
        return result.stdout

    def test_preview_fresh_and_repeat(self):
        output = self.run_installer("--niri-only")
        self.assertIn("Preview only", output)
        self.assertFalse(self.niri.exists())
        self.run_installer("--niri-only", "--apply")
        self.assertEqual(NIRI_FILES, {p.relative_to(self.niri) for p in self.niri.rglob("*.kdl")})
        for name in NIRI_FILES:
            self.assertEqual((SOURCE / name).read_bytes(), (self.niri / name).read_bytes())
        self.assertEqual(list((self.home / ".config").iterdir()), [self.niri])
        markers = (b"/home/", b"open-on-workspace", b"open-on-output", b"Mod+F1 ", b"Mod+F2 ")
        for name in NIRI_FILES:
            for marker in markers:
                self.assertNotIn(marker, (self.niri / name).read_bytes())
        startup = [line.strip() for line in (self.niri / "config.kdl").read_text().splitlines() if line.strip().startswith("spawn-at-startup ")]
        self.assertEqual(startup, ['spawn-at-startup "qs" "-c" "zzz-end4"'])
        for local in (self.niri / "zzz-end4-local").iterdir():
            self.assertTrue(all(not line.strip() or line.lstrip().startswith("//")
                                for line in local.read_text().splitlines()))
        self.assertEqual("Nothing to update.\n", self.run_installer("--niri-only", "--apply"))

    def test_existing_config_and_custom_files_never_overwritten(self):
        self.niri.mkdir(parents=True)
        personal = {
            "config.kdl": 'spawn-at-startup "my-personal-app"\n',
            "zzz-end4-defaults/keybinds.kdl": '// My own changes to base binds\n',
            "zzz-end4-defaults/window-rules.kdl": '// My own changes to base rules\n',
            "zzz-end4-local/keybinds.kdl": 'binds { Mod+F12 { spawn "my-app"; }; }\n',
            "zzz-end4-local/window-rules.kdl": 'window-rule { match app-id="my-app"; open-floating true; }\n',
            "zzz-end4-local/autostart.kdl": 'spawn-at-startup "my-personal-app"\n',
            "zzz-keybinds.kdl": '// existing legacy custom file\n',
            "qssettings/binds.kdl": '// existing Options-generated settings\n',
        }
        for name, value in personal.items():
            path = self.niri / name
            path.parent.mkdir(exist_ok=True, parents=True)
            path.write_text(value)
        self.assertEqual("Nothing to update.\n", self.run_installer("--niri-only", "--apply"))
        for name, value in personal.items():
            self.assertEqual((self.niri / name).read_text(), value)

    def test_symlink_skipped(self):
        target = self.home / "outside"
        target.mkdir()
        self.niri.parent.mkdir()
        self.niri.symlink_to(target, target_is_directory=True)
        self.assertEqual("Nothing to update.\n", self.run_installer("--niri-only", "--apply"))
        self.assertEqual(list(target.iterdir()), [])

    def test_custom_xdg_config_home(self):
        alternate = self.home / "alternate"
        self.env["XDG_CONFIG_HOME"] = str(alternate)
        self.run_installer("--niri-only", "--apply")
        self.assertTrue((alternate / "niri/config.kdl").is_file())
        self.assertFalse(self.niri.exists())

    def test_hyprland_profile_does_not_install_niri(self):
        output = self.run_installer()
        self.assertNotIn("/niri/", output)
        self.assertIn("/hypr/", output)
        self.run_installer("--hyprland-only", "--apply")
        self.assertFalse(self.niri.exists())
        self.assertTrue((self.home / ".config/hypr/hyprland.lua").is_file())


if __name__ == "__main__":
    unittest.main()
