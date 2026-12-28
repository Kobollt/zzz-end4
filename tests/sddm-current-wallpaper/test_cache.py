"""Synthetic owner-scoped SDDM current-wallpaper draft/cache regression tests."""
import importlib.util
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from PIL import Image

script = Path(__file__).resolve().parents[2] / 'scripts/sddm-options.py'
spec = importlib.util.spec_from_file_location('sddm_options', script)
helper = importlib.util.module_from_spec(spec)
spec.loader.exec_module(helper)


class CurrentWallpaper(unittest.TestCase):
    def test_preview_and_apply_draft_are_separate_from_private_cache(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            current = root / 'current.png'
            Image.new('RGB', (32, 18), 'blue').save(current)
            theme = root / 'theme'
            cache = root / 'owner-cache'
            preview = root / 'preview'
            apply = root / 'apply'
            for path in (theme, cache, preview, apply):
                path.mkdir(mode=0o750)
            values = {'follow': 1, 'background': 0, 'desktopPath': current.as_uri(), 'autoAccent': 1, 'sampled': '#225599'}
            with patch.object(helper, 'THEME', theme), patch.object(helper, 'CACHE', cache):
                helper.prepare(preview, values, True)
                self.assertIn('follow=0\n', (preview / helper.INI).read_text())
                self.assertIn('background=1\n', (preview / helper.INI).read_text())
                self.assertEqual(Image.open(preview / helper.WALL).getpixel((0,0)), (0,0,255))
                helper.prepare(apply, values, False)
                self.assertIn('follow=1\n', (apply / helper.INI).read_text())
                self.assertFalse((apply / helper.WALL).exists())
                self.assertEqual(list(cache.iterdir()), [])
                # Simulate the already-authorized installation of only Login.ini.
                (theme / helper.INI).write_bytes((apply / helper.INI).read_bytes())
                with patch.object(sys, 'argv', [str(script), 'sync', current.as_uri(), '#225599']):
                    helper.main()
                self.assertEqual(Image.open(cache / 'wall.png').getpixel((0,0)), (0,0,255))
                self.assertEqual((cache / 'wall.png').stat().st_mode & 0o777, 0o640)
                self.assertEqual((cache / 'session.ini').stat().st_mode & 0o777, 0o640)
                self.assertEqual(cache.stat().st_mode & 0o777, 0o750)
                Image.new('RGB', (32, 18), 'red').save(current)
                with patch.object(sys, 'argv', [str(script), 'sync', str(current), '#995522']):
                    helper.main()
                self.assertEqual(Image.open(cache / 'wall.png').getpixel((0,0)), (255,0,0))
                self.assertIn('#995522', (cache / 'session.ini').read_text())
                (theme / helper.INI).write_text('[General]\nfollow=0\n')
                Image.new('RGB', (32, 18), 'green').save(current)
                with patch.object(sys, 'argv', [str(script), 'sync', str(current)]):
                    helper.main()
                self.assertEqual(Image.open(cache / 'wall.png').getpixel((0,0)), (255,0,0))

    def test_missing_source_cannot_prepare_follow_config(self):
        with tempfile.TemporaryDirectory() as name:
            folder = Path(name)
            with self.assertRaises(ValueError):
                helper.prepare(folder, {'follow': 1, 'desktopPath': str(folder / 'missing.png')}, False)
            self.assertFalse((folder / helper.INI).exists())


if __name__ == '__main__':
    unittest.main()
