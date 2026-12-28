"""Clipboard watcher session locks, event handling and actual isolated history."""
import os
from pathlib import Path
import selectors
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
WATCH = ROOT / "scripts/clipboard/watch.sh"


@unittest.skipUnless(shutil.which("cliphist") and shutil.which("flock"), "cliphist and flock are required")
class ClipboardWatchers(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.runtime = self.root / "run"
        self.runtime.mkdir(mode=0o700)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        fake = self.bin / "wl-paste"
        # Weston does not implement data-control; simulate only the transport.
        # The real watcher script and actual cliphist store/decoder still run.
        fake.write_text('''#!/usr/bin/env python3
import os, subprocess, sys, time
assert sys.argv[1:3] in (["--type", "text"], ["--type", "image"])
assert sys.argv[3] == "--watch"
payload = b"synthetic event " + sys.argv[2].encode() + b"\\n"
for state, data in [("data", payload), ("sensitive", b"DO NOT SAVE"), ("clear", b"")]:
    subprocess.run(sys.argv[4:], input=data, env=dict(os.environ, CLIPBOARD_STATE=state), check=True)
while True: time.sleep(1)
''')
        fake.chmod(0o755)
        self.env = dict(os.environ, HOME=tmp.name, XDG_RUNTIME_DIR=str(self.runtime),
                        XDG_CACHE_HOME=str(self.root / "cache"), XDG_CONFIG_HOME=str(self.root / "config"),
                        PATH=f"{self.bin}:{os.environ['PATH']}", WAYLAND_DISPLAY="test-socket")
        self.payload = b"synthetic event text\n"

    def start(self, kind, display=None):
        env = self.env if display is None else dict(self.env, WAYLAND_DISPLAY=display)
        p = subprocess.Popen(["bash", str(WATCH), kind, "cliphist"], env=env,
                             stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        self.addCleanup(self.stop, p)
        with selectors.DefaultSelector() as selector:
            selector.register(p.stdout, selectors.EVENT_READ)
            self.assertTrue(selector.select(4), "watcher did not report store event")
            self.assertEqual(p.stdout.readline(), b"stored\n", p.stderr.read() if p.poll() is not None else b"")
        self.assertIsNone(p.poll())
        return p

    @staticmethod
    def stop(p):
        if p.poll() is None:
            p.terminate()
            try:
                p.wait(timeout=2)
            except subprocess.TimeoutExpired:
                p.kill()
                p.wait(timeout=2)
        p.stdout.close()
        p.stderr.close()

    def test_exact_history_and_sensitive_skip(self):
        self.start("text")
        entries = subprocess.check_output(["cliphist", "list"], env=self.env)
        self.assertEqual(len(entries.splitlines()), 1)
        decoded = subprocess.check_output(["cliphist", "decode"], input=entries, env=self.env)
        self.assertEqual(decoded, self.payload)
        self.assertNotIn(b"DO NOT SAVE", entries)

    def test_same_socket_and_kind_dedup(self):
        p = self.start("text")
        # Relative and absolute names of the exact same socket must collide.
        env = dict(self.env, WAYLAND_DISPLAY=str(self.runtime / "test-socket"))
        duplicate = subprocess.run(["bash", str(WATCH), "text", "cliphist"], env=env,
                                   capture_output=True, timeout=3)
        self.assertEqual(duplicate.returncode, 75)
        self.assertEqual(duplicate.stdout, b"")
        self.assertIsNone(p.poll())

    def test_other_kinds_and_sessions_independent(self):
        self.start("text")
        self.start("image")
        self.start("text", "another-socket")
        self.assertEqual(len(list(self.runtime.glob("zzz-clipboard-*.lock"))), 3)

    def test_lock_released_after_exit(self):
        p = self.start("text")
        self.stop(p)
        self.start("text")


if __name__ == "__main__":
    unittest.main()
