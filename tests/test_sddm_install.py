"""Run theme installation and Apply in an isolated tree with no real sudo."""
import json
import hashlib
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

    def test_tv_intro_upgrade_and_opt_out(self):
        def install():
            subprocess.run(["bash", self.bootstrap], env=self.env, check=True)

        install()
        video = self.theme / "Assets/videos/Lock Screen ZZZ.mp4"
        ini = self.theme / "Login.ini"
        self.assertIn("video=1", ini.read_text())
        self.assertGreater(video.stat().st_size, 0)
        self.assertTrue((self.theme / "zzz-intro.webp").is_file())
        video.unlink()
        (self.theme / "zzz-intro.webp").unlink()
        ini.write_text("[General]\nvideo=0\nspin=310\n")
        data = json.loads(subprocess.check_output([sys.executable, self.helper, "read"], env=self.env))
        self.assertTrue(data["hasVideo"])
        self.assertEqual(data["video"], 1)
        install()
        self.assertTrue(video.is_file())
        self.assertTrue((self.theme / "zzz-intro.webp").is_file())
        self.assertEqual(ini.read_text(), "[General]\nvideo=1\nspin=310\n")
        video.write_bytes(b"custom intro")
        ini.write_text("[General]\nvideo=0\n")
        install()
        self.assertEqual(video.read_bytes(), b"custom intro")
        self.assertIn("video=0", ini.read_text())

    def test_upgrade_all_reviewed_presentation_files_and_preserve_custom(self):
        subprocess.run(["bash", self.bootstrap], env=self.env, check=True)
        changed = ("Main.qml", "SessionBar.qml", "AccessStrings.js")
        normalized = "fixture /1001/ ui-locale-1001/"
        known = {"Main.qml": normalized, "SessionBar.qml": "old session bar", "AccessStrings.js": "old labels"}
        expected = {}
        for rel in changed:
            (self.theme / rel).write_text(
                known[rel].replace("/1001/", f"/{os.getuid()}/").replace("ui-locale-1001/", f"ui-locale-{os.getuid()}/"))
            expected[rel] = hashlib.sha256(known[rel].encode()).hexdigest()
        # Emulate an older reviewed install of all three files. The updater
        # must compare normalized Main hashes but exact non-user files.
        (self.bootstrap.parent / "before.sha256").write_text("".join(
            f"{digest}  {rel}\n" for rel, digest in expected.items()))
        current_ini = self.theme / "Login.ini"
        current_ini.write_text("[General]\nvideo=0\nspin=333\n")
        subprocess.run(["bash", self.bootstrap, "--preserve-selection"], env=self.env, check=True)
        for rel in changed:
            self.assertEqual((self.theme / rel).read_text(),
                             (self.bootstrap.parent / rel).read_text().replace("/1001/", f"/{os.getuid()}/").replace("ui-locale-1001/", f"ui-locale-{os.getuid()}/"))
            self.assertTrue((self.theme / (rel + ".~1~")).exists())
        self.assertEqual(current_ini.read_text(), "[General]\nvideo=0\nspin=333\n")
        # Never overwrite an unexpected local customization or follow a link.
        custom = self.theme / "SessionBar.qml"
        custom.write_text("custom dock")
        labels = self.theme / "AccessStrings.js"
        labels.unlink()
        sentinel = self.base / "untouched.js"
        sentinel.write_text("external sentinel")
        labels.symlink_to(sentinel)
        subprocess.run(["bash", self.bootstrap, "--preserve-selection"], env=self.env, check=True)
        self.assertEqual(custom.read_text(), "custom dock")
        self.assertEqual(sentinel.read_text(), "external sentinel")
        self.assertTrue(labels.is_symlink())

    def test_update_keeps_selected_sddm_theme(self):
        original = "[Theme]\nCurrent = my-theme\n"
        self.main.write_text(original)
        self.dropin.parent.mkdir()
        self.dropin.write_text("[Theme]\nCurrent=another-theme\n")
        subprocess.run(["bash", self.bootstrap, "--preserve-selection"], env=self.env, check=True)
        self.assertEqual(self.main.read_text(), original)
        self.assertEqual(self.dropin.read_text(), "[Theme]\nCurrent=another-theme\n")
        self.assertTrue((self.theme / "Main.qml").exists())

    def test_main_override_and_backup(self):
        original = "[Theme]\nCurrent = old\nCursorSize=24\n[Other]\nCurrent=keep\n"
        self.main.write_text(original)
        subprocess.run(["bash", self.bootstrap], env=self.env, check=True)
        self.assertEqual(self.main.read_text(), original.replace("Current = old", "Current=zzz-sddm-theme"))
        self.assertEqual((self.main.parent / "sddm.conf.~1~").read_text(), original)
        self.assertFalse(self.dropin.exists())


if __name__ == "__main__":
    unittest.main()
