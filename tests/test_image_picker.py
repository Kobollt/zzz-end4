#!/usr/bin/env python3
"""Native image-picker contract tests; no personal files or live display."""
import importlib.util
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("picker", ROOT / "scripts/pick-image.py")
picker = importlib.util.module_from_spec(spec)
spec.loader.exec_module(picker)


class PickerTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.image = self.root / "test image # ü%.PNG"
        self.image.write_bytes(b"synthetic fixture")
        self.video = self.root / "video.MP4"
        self.video.write_bytes(b"synthetic fixture")

    def tearDown(self):
        self.temp.cleanup()

    def test_preferred_manager(self):
        available = lambda name: name in {"nautilus", "kdialog", "zenity"}
        self.assertEqual(picker.backend_order("org.kde.dolphin.desktop", "niri", available),
                         ["kdialog", "nautilus", "zenity", "portal"])
        self.assertEqual(picker.backend_order("org.gnome.Nautilus.desktop", "KDE", available),
                         ["nautilus", "kdialog", "zenity", "portal"])
        self.assertEqual(picker.backend_order("folio.desktop", "niri", available),
                         ["nautilus", "kdialog", "zenity", "portal"])
        self.assertEqual(picker.backend_order("", "KDE", available),
                         ["kdialog", "nautilus", "zenity", "portal"])

    def test_only_installed_or_portal(self):
        self.assertEqual(picker.backend_order("", "", lambda x: x == "kdialog"),
                         ["kdialog", "portal"])
        self.assertEqual(picker.backend_order("", "", lambda x: False), ["portal"])

    def test_safe_local_uri_roundtrip(self):
        selected = picker.selected_uri(0, {"uris": [self.image.as_uri()]}, picker.IMAGE_EXTENSIONS)
        self.assertEqual(selected, str(self.image))
        self.assertEqual(picker.local_path(str(self.video), picker.WALLPAPER_EXTENSIONS), str(self.video))
        with self.assertRaises(picker.PickerError):
            picker.local_path(str(self.video), picker.IMAGE_EXTENSIONS)

    def test_reject_remote_multiple_directory_and_ambiguous(self):
        for result in (
                ["https://example.invalid/x.png"],
                ["file://otherhost" + str(self.image)],
                [self.image.as_uri(), self.image.as_uri()],
                [self.root.as_uri()],
                [(self.root / "missing.png").as_uri()]):
            with self.assertRaises(picker.PickerError):
                picker.selected_uri(0, {"uris": result}, picker.IMAGE_EXTENSIONS)
        bad = self.root / "bad\nname.png"
        bad.write_bytes(b"synthetic")
        with self.assertRaises(picker.PickerError):
            picker.local_path(str(bad), picker.IMAGE_EXTENSIONS)

    def test_native_cancel_never_falls_through(self):
        with patch.object(picker, "backend_order", return_value=["nautilus", "kdialog", "portal"]), \
                patch.object(picker, "native_nautilus", side_effect=picker.Cancelled()), \
                patch.object(picker, "native_command") as command, \
                patch.object(picker, "public_portal") as portal:
            with self.assertRaises(picker.Cancelled):
                picker.choose("avatar", str(self.root))
            command.assert_not_called()
            portal.assert_not_called()

    def test_unavailable_native_falls_back(self):
        with patch.object(picker, "backend_order", return_value=["nautilus", "kdialog", "portal"]), \
                patch.object(picker, "native_nautilus", side_effect=picker.Unavailable()), \
                patch.object(picker, "native_command", return_value=str(self.image)) as command, \
                patch.object(picker, "public_portal") as portal:
            self.assertEqual(picker.choose("wallpaper", str(self.root)), str(self.image))
            command.assert_called_once_with("kdialog", self.root, "Choose wallpaper",
                                            picker.WALLPAPER_EXTENSIONS)
            portal.assert_not_called()

    def test_public_portal_is_last_resort(self):
        with patch.object(picker, "backend_order", return_value=["nautilus", "kdialog", "portal"]), \
                patch.object(picker, "native_nautilus", side_effect=picker.Unavailable()), \
                patch.object(picker, "native_command", side_effect=picker.Unavailable()), \
                patch.object(picker, "public_portal", return_value=str(self.image)) as portal:
            self.assertEqual(picker.choose("avatar", str(self.root)), str(self.image))
            portal.assert_called_once_with(self.root, "Choose avatar", picker.IMAGE_EXTENSIONS)

    def test_kdialog_and_zenity_arguments(self):
        for backend in ("kdialog", "zenity"):
            with patch.object(picker.subprocess, "run",
                              return_value=subprocess.CompletedProcess([], 0, str(self.image)+"\n", "")) as run:
                self.assertEqual(picker.native_command(backend, self.root, "Choose avatar",
                                                       picker.IMAGE_EXTENSIONS), str(self.image))
                args = run.call_args.args[0]
                self.assertIn("*.PNG", " ".join(args))
                self.assertNotIn("*.mp4", " ".join(args))
                self.assertIn("Choose avatar", " ".join(args))
                self.assertNotIn("shell", run.call_args.kwargs)

    def test_selection_start_directories(self):
        pictures = self.root / "Pictures"
        (pictures / "avatars").mkdir(parents=True)
        (pictures / "Wallpapers" / "showcase").mkdir(parents=True)
        with patch.object(picker, "command_value", return_value=str(pictures)):
            self.assertEqual(picker.start_directory("avatar"), pictures / "avatars")
            self.assertEqual(picker.start_directory("wallpaper"), pictures / "Wallpapers" / "showcase")
            self.assertEqual(picker.start_directory("avatar", str(self.root)), self.root)

    def test_picker_response_cancel_vs_error(self):
        with self.assertRaises(picker.Cancelled):
            picker.selected_uri(1, {}, picker.IMAGE_EXTENSIONS)
        with self.assertRaises(picker.PickerError):
            picker.selected_uri(2, {}, picker.IMAGE_EXTENSIONS)

    def test_wallpaper_cancel_does_not_change_config(self):
        # The real script should return before any theme operation after the
        # shared picker cancels, even when a manual accent exists.
        config = self.root / "config"
        state = self.root / "state"
        cache = self.root / "cache"
        (config / "illogical-impulse").mkdir(parents=True)
        original = '{"appearance":{"palette":{"type":"scheme-tonal-spot","accentColor":"#abcdef"}}}'
        conf = config / "illogical-impulse" / "config.json"
        conf.write_text(original)
        source = ROOT / "scripts/colors/switchwall.sh"
        fixture = self.root / "scripts"
        (fixture / "colors").mkdir(parents=True)
        (fixture / "colors/switchwall.sh").write_bytes(source.read_bytes())
        (fixture / "pick-image.sh").write_text("#!/bin/sh\nexit 1\n")
        env = dict(os.environ, HOME=str(self.root), XDG_CONFIG_HOME=str(config),
                   XDG_STATE_HOME=str(state), XDG_CACHE_HOME=str(cache))
        result = subprocess.run(["bash", str(fixture / "colors/switchwall.sh"), "--pick", "--mode", "dark"],
                                env=env, capture_output=True, timeout=5)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(conf.read_text(), original)


if __name__ == "__main__":
    unittest.main()
