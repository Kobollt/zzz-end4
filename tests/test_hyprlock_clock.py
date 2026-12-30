#!/usr/bin/env python3
"""Presentation generation tests; use fake providers only, no real lock."""
import datetime as dt
import importlib.util
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
PATH = ROOT / "scripts/hyprlock-clock.py"
spec = importlib.util.spec_from_file_location("clock", PATH)
clock = importlib.util.module_from_spec(spec)
spec.loader.exec_module(clock)
STOCK = clock.STOCK.read_text()


class ClockTests(unittest.TestCase):
    def test_styles_preserve_other_config(self):
        previous = STOCK.replace("$TIME12", "$TIME").rstrip() + "\n# personal settings\nsource=custom.conf\n"
        begin = previous.index("label { # Clock")
        end = previous.index("label { # User")
        labels = ("Week", "Stickers", "Time of day")
        for i, label in enumerate(labels):
            result = clock.derive(previous, i, "C")
            self.assertTrue(result.startswith(previous[:begin]))
            self.assertTrue(result.endswith(previous[end:]))
            self.assertIn(f"# ZZZ shared clock plate: {label}", result)
            self.assertIn("text = <", result)
            self.assertIn("$TIME", result)
            self.assertNotIn("$TIME12", result)
            self.assertNotIn("label { # Clock", result)
            self.assertIn("# Caps Lock Warning", result)
            self.assertIn("text = $LAYOUT", result)
            self.assertEqual(result.count("input-field {"), previous.count("input-field {"))
        self.assertIn("$TIME12", clock.derive(STOCK, 0, "C"))
        self.assertIn("--text week", clock.derive(STOCK, 0, "C"))
        self.assertIn("--text sticker-date", clock.derive(STOCK, 1, "C"))
        self.assertIn("--text sun-moon", clock.derive(STOCK, 2, "C"))

    def test_edited_or_ambiguous_clock_is_not_changed(self):
        self.assertIsNone(clock.derive(STOCK.replace("font_size = 65", "font_size = 40"), 2, "C"))
        self.assertIsNone(clock.derive(STOCK.replace("# Date", "# Custom date"), 2, "C"))
        self.assertIsNone(clock.derive(STOCK + "\nlabel { # Date\n text = foo\n}\n", 2, "C"))
        self.assertIsNone(clock.derive("label { text = $TIME }", 2, "C"))

    def test_dates_and_locale_safety(self):
        now = dt.datetime(2026, 12, 31, 17, 20)
        self.assertEqual(clock.dynamic_text("month", "C", now), "DECEMBER 2026")
        self.assertEqual(clock.dynamic_text("date", "C", now), "December 31")
        self.assertEqual(clock.dynamic_text("weekday", "C", now), "THURSDAY")
        self.assertEqual(clock.dynamic_text("sticker-date", "C", now), "THU, DECEMBER 31")
        self.assertEqual(clock.dynamic_text("sun-moon", "C", now), "☀")
        self.assertEqual(clock.dynamic_text("sun-moon", "C", now.replace(hour=18)), "☾")
        self.assertEqual(clock.dynamic_text("sun-moon", "C", now.replace(hour=5)), "☾")
        self.assertEqual(clock.dynamic_text("sun-moon", "C", now.replace(hour=6)), "☀")
        week = clock.dynamic_text("week", "C", now)
        self.assertIn("SUN", week)
        self.assertIn("01", week) # week crosses the new year
        self.assertEqual(week.count('background="#b9e7ae"'), 2)
        result = clock.derive(STOCK, 1, "C; touch malicious")
        self.assertNotIn("malicious", result)
        self.assertIn("--language C", result)
        self.assertEqual(clock.clean_language("ru_RU"), "ru_RU")

    def test_fake_provider_uses_private_temporary_config_and_cleans(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp); config = base / "hypr/hyprlock.conf"
            config.parent.mkdir(); config.write_text(STOCK)
            calls = []
            def run(args, **kw):
                calls.append(args)
                if args[0] == "pidof": return subprocess.CompletedProcess(args, 1)
                self.assertEqual(args[0], "hyprlock")
                self.assertEqual(args[1], "--config")
                candidate = Path(args[2])
                self.assertEqual(candidate.parent, config.parent)
                self.assertEqual(candidate.stat().st_mode & 0o777, 0o600)
                self.assertIn("ZZZ shared clock plate: Stickers", candidate.read_text())
                self.assertEqual(config.read_text(), STOCK)
                return subprocess.CompletedProcess(args, 0)
            with patch.object(clock, "config_home", return_value=base), patch.object(clock.subprocess, "run", side_effect=run):
                self.assertEqual(clock.launch(1, "C"), 0)
            self.assertEqual(len(calls), 2)
            self.assertEqual(list(config.parent.iterdir()), [config])

    def test_custom_unchanged_and_duplicate_guard(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp); config = base / "hypr/hyprlock.conf"
            config.parent.mkdir(); config.write_text("label { text = custom }\n")
            calls = []
            def run(args, **kw):
                calls.append(args)
                return subprocess.CompletedProcess(args, 1 if args[0] == "pidof" else 0)
            with patch.object(clock, "config_home", return_value=base), patch.object(clock.subprocess, "run", side_effect=run):
                self.assertEqual(clock.launch(0, "C"), 0)
            self.assertEqual(calls, [["pidof", "hyprlock"], ["hyprlock"]])
            self.assertEqual(config.read_text(), "label { text = custom }\n")
            with patch.object(clock.subprocess, "run", return_value=subprocess.CompletedProcess([], 0)) as run:
                self.assertEqual(clock.launch(0, "C"), 0)
                self.assertEqual(run.call_count, 1)

    def test_generated_failure_fallback_once(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp); config = base / "hypr/hyprlock.conf"
            config.parent.mkdir(); config.write_text(STOCK)
            calls = []
            def run(args, **kw):
                calls.append(args)
                return subprocess.CompletedProcess(args, 1 if args[0] == "pidof" or len(args) == 3 else 0)
            with patch.object(clock, "config_home", return_value=base), patch.object(clock.subprocess, "run", side_effect=run):
                self.assertEqual(clock.launch(2, "C"), 0)
            self.assertEqual(len(calls), 4)
            self.assertEqual(calls[-1], ["hyprlock"])
            self.assertEqual(list(config.parent.iterdir()), [config])

    def test_symlink_refused(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp); real = base / "real"; real.write_text(STOCK)
            linked = base / "linked"; linked.symlink_to(real)
            with self.assertRaises(ValueError):
                clock.read_owned(linked)


if __name__ == "__main__":
    unittest.main()
