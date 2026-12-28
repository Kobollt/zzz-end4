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

    def test_add_missing_files_and_preserve_local_configs(self):
        history = self.home / ".zsh/.zsh_history"
        history.parent.mkdir()
        history.write_text("unchanged")
        (self.home / ".zshrc").write_text("original")
        settings = self.home / ".config/illogical-impulse/config.json"
        settings.parent.mkdir(parents=True)
        settings.write_text('{"existing":true}')
        local_configs = {
            ".zshrc": b"original",
            ".config/kitty/kitty.conf": b"font_size 18",
            ".config/matugen/config.toml": b"# local theme",
            ".config/matugen/config.toml.orig": b"# original theme",
            ".config/hypr/hyprland/keybinds.lua": b"-- my shortcuts",
            "Pictures/Wallpapers/laying.png": b"custom wallpaper",
        }
        for relative, content in local_configs.items():
            dest = self.home / relative
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(content)
        self.deploy()
        self.assertEqual((self.home / ".zshrc").read_text(), "original")
        self.deploy("--apply")
        for relative, content in local_configs.items():
            self.assertEqual((self.home / relative).read_bytes(), content)
        self.assertFalse((self.home / ".local/state/zzz-end4/backups").exists())
        self.assertEqual(history.read_text(), "unchanged")
        for source in (ROOT / "dotfiles").rglob("*.in"):
            installed = self.home / source.relative_to(ROOT / "dotfiles").with_suffix(".conf")
            expected = local_configs.get(str(installed.relative_to(self.home)), source.read_bytes())
            self.assertEqual(installed.read_bytes(), expected)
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
        base_general = hypr / "hyprland/general.lua"
        base_general.write_text("-- My main Hyprland config\n")
        old = 'hl.config({ input = { touchpad = { scroll_factor = 1.4 } } })\n'
        (legacy / "main.lua").write_text(old)
        animation = 'hl.animation({ leaf = "windowsIn", enabled = false })\n'
        (legacy / "animations.lua").write_text(animation)
        self.deploy()
        self.assertTrue(legacy.is_dir())
        self.deploy("--apply")
        self.assertFalse(legacy.exists())
        self.assertTrue((self.home / ".zshrc").is_file())
        self.assertEqual(base_general.read_text(), "-- My main Hyprland config\n")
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

    def test_preserve_symlink_and_add_other_files(self):
        (self.home / ".zshrc").symlink_to(self.home / "other")
        self.deploy("--apply")
        self.assertTrue((self.home / ".zshrc").is_symlink())
        self.assertFalse((self.home / "other").exists())
        self.assertTrue((self.home / ".config/hypr/hyprland.lua").is_file())


if __name__ == "__main__":
    unittest.main()
