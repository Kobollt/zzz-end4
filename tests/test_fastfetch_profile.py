"""Exercise the zsh startup profile with synthetic terminal dimensions."""
import json
import os
import pty
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
DOTFILES = ROOT / "dotfiles"
PRESETS = DOTFILES / ".local/share/fastfetch/presets"


@unittest.skipUnless(shutil.which("zsh"), "zsh is required")
class FastfetchProfile(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.bin = self.home / "bin"
        self.bin.mkdir()
        self.log = self.home / "calls.jsonl"
        stub = self.bin / "fastfetch"
        stub.write_text("#!/usr/bin/env python3\nimport json, os, sys\nfrom pathlib import Path\n"
                        "with open(os.environ['FF_LOG'], 'a') as f:\n"
                        "    args=sys.argv[1:]\n"
                        "    if '--config' in args and 'zzz-fastfetch.' in args[1]:\n"
                        "        source=Path(args[1]); args[1]='GENERATED'; args.append(json.loads(source.read_text()))\n"
                        "    f.write(json.dumps(args) + '\\n')\n")
        stub.chmod(0o755)
        self.data = self.home / ".local/share/fastfetch"
        self.presets = self.data / "presets"
        self.presets.mkdir(parents=True)
        for name in ("custom.jsonc", "medium.jsonc", "compact.jsonc"):
            shutil.copy(PRESETS / name, self.presets / name)
        shutil.copy(PRESETS.parent / "compact-profile.py", self.data / "compact-profile.py")
        photos = self.data / "images/random"
        photos.mkdir(parents=True)
        for i in range(1, 6):
            (photos / f"{i}.jpg").write_bytes(b"mock image")
        rc = (DOTFILES / ".zshrc").read_text()
        self.block = self.home / "block.zsh"
        self.block.write_text(rc[rc.index("# fastfetch ("):rc.index("# p10k cache config")])

    def start(self, columns, rows, term="xterm-kitty", photo=True):
        if self.log.exists():
            self.log.unlink()
        env = dict(os.environ, HOME=str(self.home), PATH=f"{self.bin}:{os.environ['PATH']}",
                   TERM=term, FF_LOG=str(self.log), BLOCK=str(self.block))
        env.pop("KITTY_WINDOW_ID", None)
        env.pop("NIRI_SOCKET", None)
        env.pop("XDG_CURRENT_DESKTOP", None)
        if not photo:
            shutil.rmtree(self.data / "images")
        master, slave = pty.openpty()
        try:
            subprocess.run(["zsh", "-f", "-i", "-c",
                            f'COLUMNS={columns}; LINES={rows}; source "$BLOCK"; fastfetch; fastfetch --version'],
                           stdout=slave, stderr=subprocess.PIPE, text=True, env=env,
                           check=True, timeout=10)
        finally:
            os.close(slave)
            os.close(master)
        calls = [json.loads(line) for line in self.log.read_text().splitlines()]
        self.assertEqual(len(calls), 3)
        self.assertEqual(calls[0], calls[1])  # Same picture through the session.
        self.assertEqual(calls[2], ["--version"])  # Native CLI options are unmodified.
        return calls[0]

    def test_adaptive_width(self):
        for cols, expected in ((55, 10), (57, 12), (65, 20), (77, 32), (89, 38), (90, 25), (95, 30), (115, 38)):
            with self.subTest(columns=cols):
                call = self.start(cols, 24)
                self.assertEqual(call[call.index("--logo-width") + 1], str(expected))
                self.assertEqual(call[call.index("--logo-type") + 1], "kitty")
                self.assertTrue(call[call.index("--logo") + 1].startswith(str(self.data / "images/random")))
                self.assertLessEqual(expected + (65 if cols >= 90 else 45), cols)
        for name in ("custom.jsonc", "medium.jsonc", "compact.jsonc"):
            self.assertEqual((self.presets / name).read_bytes(), (PRESETS / name).read_bytes())

    def test_narrow_and_short_fallbacks(self):
        for cols, rows, expected in ((32, 24, 14), (37, 24, 18), (40, 24, 18),
                                      (45, 24, 18), (49, 24, 18), (100, 16, 24)):
            with self.subTest(columns=cols, rows=rows):
                call = self.start(cols, rows)
                self.assertEqual(call[1], "GENERATED")
                module = call[-1]["modules"][0]
                self.assertIn("\x1b_Ga=T,f=100", module["format"])
                footer=call[-1]["modules"][-1]["key"]
                self.assertTrue(footer and set(footer)=={"█"})
                self.assertEqual(len(footer), int(module["format"].split(",c=")[1].split(",")[0]))
                self.assertNotIn("KOBOLLT", [m.get("key") for m in call[-1]["modules"] if isinstance(m,dict)])
                self.assertEqual(call[call.index("--logo-type") + 1], "kitty")
                self.assertEqual(call[call.index("--logo-width") + 1], str(expected))
                self.assertLessEqual(expected + 18, cols)
        call = self.start(24, 24)
        self.assertEqual(call[1], "GENERATED")
        self.assertEqual(call[2:4], ["--logo-type", "none"])

    def test_no_graphics_or_missing_photos(self):
        for term, photo in (("foot", True), ("xterm-kitty", False)):
            with self.subTest(term=term, photo=photo):
                call = self.start(95, 35, term=term, photo=photo)
                self.assertEqual(call[2:], ["--logo-type", "none"])

    @unittest.skipUnless(shutil.which("fastfetch"), "fastfetch is required")
    def test_actual_fastfetch_accepts_presets(self):
        for preset, width in (("custom", 62), ("medium", 41), ("compact", 8)):
            out = subprocess.check_output(["fastfetch", "--config", str(PRESETS / f"{preset}.jsonc"),
                                           "--pipe", "true", "--logo-type", "none"], text=True)
            self.assertNotIn("Error:", out)
            lines = [line.rstrip() for line in out.splitlines()]
            if preset != "compact":
                self.assertEqual(len([s for s in lines if s == "█"*width]), 2)
                self.assertEqual(len([s for s in lines if s.startswith(("█","╚")) and s != "█"*width]), 6)
                self.assertLessEqual(max(map(len, lines)), width)
            else:
                self.assertIn("████████", out)
                self.assertIn("h ", out)



if __name__ == "__main__":
    unittest.main()
