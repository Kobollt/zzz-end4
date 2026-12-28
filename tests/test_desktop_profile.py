import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class DesktopProfile(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.env = dict(os.environ, HOME=tmp.name, XDG_CONFIG_HOME=str(self.home / ".config"),
                        XDG_STATE_HOME=str(self.home / ".local/state"), ZZZ_OFFLINE="1")

    def deploy(self, *args, check=True):
        return subprocess.run([sys.executable, str(ROOT / "scripts/install-dotfiles.py"), *args],
                              env=self.env, check=check, text=True, capture_output=True)

    def test_backup_and_personal_files(self):
        history = self.home / ".zsh/.zsh_history"
        history.parent.mkdir()
        history.write_text("unchanged")
        (self.home / ".zshrc").write_text("original")
        settings = self.home / ".config/illogical-impulse/config.json"
        settings.parent.mkdir(parents=True)
        settings.write_text('{"existing":true}')
        self.deploy()
        self.assertEqual((self.home / ".zshrc").read_text(), "original")
        self.deploy("--apply")
        saved, = self.home.glob(".local/state/zzz-end4/backups/*/.zshrc")
        self.assertEqual(saved.read_text(), "original")
        self.assertEqual(history.read_text(), "unchanged")
        for source in (ROOT / "dotfiles").rglob("*.in"):
            installed = self.home / source.relative_to(ROOT / "dotfiles").with_suffix(".conf")
            self.assertEqual(installed.read_bytes(), source.read_bytes())
        self.assertEqual(settings.read_text(), '{"existing":true}')
        self.assertTrue(os.access(self.home / ".config/hypr/custom/scripts/Wallpaper.sh", os.X_OK))
        self.assertIn("Nothing to update", self.deploy("--apply").stdout)

    def test_relocate_legacy_hyprland_settings(self):
        hypr = self.home / ".config/hypr"
        legacy = hypr / "hyprland/shellOverrides"
        legacy.mkdir(parents=True)
        general = hypr / "custom/general.lua"
        general.parent.mkdir()
        general.write_text('-- local general configuration\n')
        entry = hypr / "hyprland.lua"
        entry.write_text('require("custom.general")\nrequire("hyprland.shellOverrides.main")\n'
                         'require("hyprland/shellOverrides/animations")\n-- local entry\n')
        old = 'hl.config({ input = { touchpad = { scroll_factor = 1.4 } } })\n'
        (legacy / "main.lua").write_text(old)
        animation = 'hl.animation({ leaf = "windowsIn", enabled = false })\n'
        (legacy / "animations.lua").write_text(animation)
        self.deploy("--hyprland-only")
        self.assertTrue(legacy.is_dir())
        self.deploy("--hyprland-only", "--apply")
        self.assertFalse(legacy.exists())
        self.assertFalse((self.home / ".zshrc").exists())
        self.assertEqual(entry.read_text(), 'require("custom.general")\n-- local entry\n')
        self.assertIn('-- local general configuration', general.read_text())
        self.assertIn('-- zzz-end4 option: input:touchpad:scroll_factor', general.read_text())
        self.assertIn(animation, general.read_text())
        saved, = self.home.glob(".local/state/zzz-end4/backups/*/.config/hypr/hyprland/shellOverrides/main.lua")
        self.assertEqual(saved.read_text(), old)
        subprocess.run([sys.executable, str(ROOT / "scripts/hyprland/hyprconfigurator.py"),
                        "--reset", "input:touchpad:scroll_factor"], env=self.env, check=True)
        self.assertNotIn("scroll_factor", general.read_text())
        self.assertIn(animation, general.read_text())
        self.assertIn("Nothing to update", self.deploy("--hyprland-only", "--apply").stdout)

    def test_unmanaged_link_aborts_before_modifying_any_file(self):
        (self.home / ".zshrc").symlink_to(self.home / "other")
        self.assertNotEqual(self.deploy("--apply", check=False).returncode, 0)
        self.assertFalse((self.home / ".config/hypr/hyprland.lua").exists())


if __name__ == "__main__":
    unittest.main()
