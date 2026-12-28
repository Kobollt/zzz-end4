"""Run theme installation and Apply in an isolated tree with no real sudo."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class SddmInstall(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        base = self.base = Path(temp.name)
        self.theme = base / "usr/share/sddm/themes/zzz-sddm-theme"
        self.theme.parent.mkdir(parents=True)
        self.main = base / "etc/sddm.conf"
        self.main.parent.mkdir()
        self.dropin = base / "etc/sddm.conf.d/zzzz-zzz-end4.conf"
        self.bootstrap = base / "scripts/sddm-presentation/bootstrap.sh"
        self.helper = base / "scripts/sddm-options.py"
        shutil.copytree(ROOT / "scripts/sddm-presentation", self.bootstrap.parent)
        shutil.copyfile(ROOT / "scripts/sddm-options.py", self.helper)
        for directory in ("Wallpapers", "assets", "modules"):
            (base / directory).symlink_to(ROOT / directory)
        for path in (self.bootstrap, self.helper):
            text = path.read_text()
            for prefix in ("/usr/share/sddm", "/var/lib/zzz-end4", "/etc/sddm.conf"):
                text = text.replace(prefix, str(base) + prefix)
            path.write_text(text)
        mock = base / "bin"
        mock.mkdir()
        self.env = dict(os.environ, PATH=str(mock) + os.pathsep + os.environ["PATH"])
        for name, body in {
            "getent": "exit 0",
            "sddm-greeter-qt6": "exit 0",
            "kitty": 'shift 2; exec "$@"',
            "sudo": '''case "$1" in
                install|/usr/bin/install)
                    shift
                    args=()
                    while (( $# )); do
                        case "$1" in
                            -o|-g) shift 2 ;;
                            *) args+=("$1"); shift ;;
                        esac
                    done
                    exec /usr/bin/install "${args[@]}" ;;
                mktemp|chmod|cp|mv) exec "$@" ;;
                *) exit 92 ;;
            esac''',
        }.items():
            script = mock / name
            script.write_text("#!/bin/bash\nset -eu\n" + body + "\n")
            script.chmod(0o755)

    def test_first_apply_and_repeat_install(self):
        subprocess.run([sys.executable, self.helper, "apply", json.dumps(
            dict(photo=0, video=0, spin=340, language="ru_RU"))], env=self.env, check=True)
        self.assertIn("Current=zzz-sddm-theme", self.dropin.read_text())
        self.assertIn("spin=340", (self.theme / "Login.ini").read_text())
        self.assertIn(f"/ui-locale-{os.getuid()}/", (self.theme / "Main.qml").read_text())
        (self.theme / "Assets/icons/avatar.png").write_bytes(b"existing avatar")
        subprocess.run(["bash", self.bootstrap], env=self.env, check=True)
        self.assertEqual((self.theme / "Assets/icons/avatar.png").read_bytes(), b"existing avatar")
        self.assertIn("spin=340", (self.theme / "Login.ini").read_text())

    def test_main_override_and_backup(self):
        original = "[Theme]\nCurrent = old\nCursorSize=24\n[Other]\nCurrent=keep\n"
        self.main.write_text(original)
        subprocess.run(["bash", self.bootstrap], env=self.env, check=True)
        self.assertEqual(self.main.read_text(), original.replace("Current = old", "Current=zzz-sddm-theme"))
        self.assertEqual((self.main.parent / "sddm.conf.~1~").read_text(), original)
        self.assertFalse(self.dropin.exists())


if __name__ == "__main__":
    unittest.main()
