import importlib.util
from pathlib import Path
import tempfile
import unittest
import hashlib
import json
import os
import shutil
import subprocess
from unittest.mock import patch
from PIL import Image

SCRIPT=Path(__file__).resolve().parents[1]/"sddm-options.py"
spec=importlib.util.spec_from_file_location("sddm_options",SCRIPT)
helper=importlib.util.module_from_spec(spec)
spec.loader.exec_module(helper)

class Presentation(unittest.TestCase):
    def test_locale_validation_and_atomic_cache(self):
        for v in ("ru_RU","en-US","zh_Hans_CN","de_DE"):
            self.assertTrue(helper.locale_code(v))
        for v in ("../../x","ru_RU\n[General]","$(whoami)","a/b",""):
            self.assertEqual(helper.locale_code(v),"")
        with tempfile.TemporaryDirectory() as name:
            folder=Path(name)
            helper.save_locale("ru_RU",folder)
            self.assertEqual((folder/"locale.ini").read_text(),"[General]\nlanguage=ru_RU\n")
            self.assertEqual((folder/"locale.ini").stat().st_mode & 0o777,0o640)
            helper.save_locale("en-US",folder)
            self.assertEqual((folder/"locale.ini").read_text(),"[General]\nlanguage=en_US\n")
            with self.assertRaises(ValueError):helper.save_locale("bad/path",folder)
            self.assertEqual((folder/"locale.ini").read_text(),"[General]\nlanguage=en_US\n")
    def test_clock_plate(self):
        for value in range(-1,4):
            self.assertEqual(helper.validated({"clockPlate":value})["clockPlate"],min(2,max(0,value)))
        self.assertEqual(helper.validated({})["clockPlate"],2)

    def test_settings_menu_uses_selected_translation(self):
        project=SCRIPT.parents[1]
        menu=(project/"modules/ii/settings/SettingsContent.qml").read_text()
        entries=[line for line in menu.splitlines() if 'key: "lock"' in line]
        self.assertEqual(len(entries),1)
        self.assertIn('name: Translation.tr("Login and lock")',entries[0])
        self.assertNotIn('Вход и блокировка',entries[0])
        labels={f.stem:json.loads(f.read_text())["Login and lock"] for f in (project/"translations").glob("*.json")}
        self.assertEqual(len(labels),14)
        self.assertEqual(labels["en_US"],"Login and lock")
        self.assertEqual(labels["ru_RU"],"Вход и блокировка")
        self.assertTrue(all(labels.values()))

    def test_explicit_locale_wins_and_auto_only_uses_system(self):
        env={"LC_ALL":"ru_RU.UTF-8","LANG":"de_DE.UTF-8"}
        self.assertEqual(helper.resolve_selected_locale("en_US",env),"en_US")
        self.assertEqual(helper.resolve_selected_locale("auto",env),"ru_RU")
        self.assertEqual(helper.resolve_selected_locale("auto",{"LC_MESSAGES":"C.UTF-8"}),"en_US")
        self.assertEqual(helper.resolve_selected_locale("auto",{}),"en_US")
        with self.assertRaises(ValueError):helper.resolve_selected_locale("bad/path",env)

    def test_public_locale_does_not_weaken_private_cache(self):
        with tempfile.TemporaryDirectory() as name:
            folder=Path(name)
            old=folder/"private";old.mkdir(mode=0o750)
            public=folder/"public"
            (old/"wall.png").write_bytes(b"synthetic-private-background")
            (old/"wall.png").chmod(0o640)
            with patch.object(helper,"CACHE",old),patch.object(helper,"PUBLIC_LOCALE",public):
                helper.save_locale("ru_RU")
                snapshot=(old/"locale.ini").read_bytes()
                mode=old.stat().st_mode & 0o777
                self.assertEqual((old/"locale.ini").stat().st_mode & 0o777,0o640)
                public.mkdir(mode=0o755)
                public.chmod(0o755)
                helper.save_locale("en_US")
                self.assertEqual((public/"locale.ini").read_text(),"[General]\nlanguage=en_US\n")
                self.assertEqual((public/"locale.ini").stat().st_mode & 0o777,0o644)
                helper.save_locale("ru_RU")
                self.assertEqual((public/"locale.ini").read_text(),"[General]\nlanguage=ru_RU\n")
                self.assertEqual((old/"locale.ini").read_bytes(),snapshot)
                self.assertEqual(old.stat().st_mode & 0o777,mode)
                self.assertEqual((old/"wall.png").stat().st_mode & 0o777,0o640)
                public.chmod(0o777)
                with self.assertRaises(ValueError):helper.save_locale("en_US")

    def test_synthetic_installer_then_explicit_locale_change(self):
        # The real script is copied with only its fixed destination paths
        # redirected to a private fixture; sudo is a guarded local no-op shim.
        with tempfile.TemporaryDirectory() as name:
            folder=Path(name)
            stage=folder/"scripts"/"sddm-presentation";stage.mkdir(parents=True)
            dest=folder/"installed";dest.mkdir()
            fake_cache=folder/"cache";fake_cache.mkdir()
            old=fake_cache/str(os.getuid());old.mkdir(mode=0o750)
            old_ini=old/"locale.ini";old_ini.write_text("[General]\nlanguage=ru_RU\n");old_ini.chmod(0o640)
            fake_bin=folder/"bin";fake_bin.mkdir()
            cfg=folder/"config"/"illogical-impulse";cfg.mkdir(parents=True)
            config=cfg/"config.json"
            stage_source=SCRIPT.parent/"sddm-presentation"
            names=("Main.qml","AccessFace.qml","SessionBar.qml","GearMask.js","AccessStrings.js","ClockPlate.qml")
            for n in names:
                file=stage_source/n
                text=file.read_text().replace("/var/lib/zzz-end4",str(fake_cache))
                (stage/n).write_text(text)
            lines=[]
            for n in names[:3]:
                f=dest/n;f.write_text("synthetic original "+n)
                lines.append(hashlib.sha256(f.read_bytes()).hexdigest()+"  "+n)
            (stage/"before.sha256").write_text("\n".join(lines)+"\n")
            script=(stage_source/"install.sh").read_text().replace("/usr/share/sddm/themes/zzz-sddm-theme",str(dest)).replace("/var/lib/zzz-end4",str(fake_cache))
            install=stage/"install.sh";install.write_text(script);install.chmod(0o700)
            source=SCRIPT.read_text().replace("/var/lib/zzz-end4",str(fake_cache))
            (stage.parent/"sddm-options.py").write_text(source)
            fake=fake_bin/"sudo"
            fake.write_text("""#!/usr/bin/env python3
import os,sys,subprocess
args=sys.argv[1:]
assert args.pop(0)=='/usr/bin/install'
root=os.environ['FIXTURE_ROOT']
for i in range(len(args)):
    if args[i].startswith('/'): assert args[i].startswith(root+'/')
out=[]
while args:
    v=args.pop(0)
    if v in ('-o','-g'):args.pop(0)
    else:out.append(v)
raise SystemExit(subprocess.call(['/usr/bin/install']+out))
""")
            fake.chmod(0o700)
            env={"PATH":str(fake_bin)+":/usr/bin:/bin","HOME":str(folder),"XDG_CONFIG_HOME":str(folder/"config"),"FIXTURE_ROOT":str(folder),"LANG":"C.UTF-8","PYTHONDONTWRITEBYTECODE":"1"}
            for selected,wanted in (("ru_RU","ru_RU"),("en_US","en_US"),("auto","en_US")):
                config.write_text(json.dumps({"language":{"ui":selected}}))
                res=subprocess.run([str(install)],env=env,capture_output=True,text=True,timeout=15)
                self.assertEqual(res.returncode,0,res.stderr)
                public=fake_cache/("ui-locale-"+str(os.getuid()))
                self.assertEqual((public/"locale.ini").read_text(),"[General]\nlanguage="+wanted+"\n")
                self.assertEqual(public.stat().st_mode & 0o777,0o755)
                self.assertEqual((public/"locale.ini").stat().st_mode & 0o777,0o644)
                self.assertEqual(old_ini.read_text(),"[General]\nlanguage=ru_RU\n")
                for n in names:self.assertEqual((dest/n).read_bytes(),(stage/n).read_bytes())
            # Unexpected change still fails closed, not overwritten.
            (dest/"Main.qml").write_text("different edit")
            res=subprocess.run([str(install)],env=env,capture_output=True,text=True,timeout=15)
            self.assertNotEqual(res.returncode,0)
            self.assertEqual((dest/"Main.qml").read_text(),"different edit")

    def test_login_blur_values_are_independent_validated_and_persisted(self):
        self.assertEqual(helper.validated({})['blurEnabled'],0)
        self.assertEqual(helper.validated({'blurSamples':0})['blurSamples'],1)
        self.assertEqual(helper.validated({'blurSamples':5})['blurSamples'],5)
        values=helper.validated({'blurEnabled':2,'blurSamples':999,'blurZoom':0,'blurRadius':-10})
        self.assertEqual([values[k] for k in ('blurEnabled','blurSamples','blurZoom','blurRadius')],[1,200,1,0])
        with tempfile.TemporaryDirectory() as name:
            p=Path(name); theme=p/'theme'; (theme/'Backgrounds').mkdir(parents=True)
            Image.new('RGB',(16,16),(40,60,90)).save(theme/'Backgrounds'/'laying.png')
            draft=p/'draft';draft.mkdir()
            with patch.object(helper,'THEME',theme):
                helper.prepare(draft,{'blurEnabled':1,'blurSamples':5,'blurZoom':125,'blurRadius':100,'autoAccent':0},True)
            with patch.object(helper,'THEME',draft):
                values=helper.read_config()
            self.assertEqual([values[k] for k in ('blurEnabled','blurSamples','blurZoom','blurRadius')],[1,5,125,100])

    def test_preview_without_system_theme(self):
        with tempfile.TemporaryDirectory() as name:
            folder = Path(name)
            with patch.object(helper, "THEME", folder/"absent"), patch.object(helper.subprocess, "call", return_value=0):
                helper.prepare(folder, {"photo": 0, "video": 0}, True)
                self.assertEqual(helper.preview(folder), 0)
            for asset in ("Components/Commons/MaterialShape.qml", "Backgrounds/laying.png",
                          "Assets/icons/equipment.png", "metadata.desktop", "theme.conf"):
                self.assertTrue((folder/asset).is_file())
            self.assertNotIn("sddm.login(", (folder/"Main.qml").read_text())

    def test_preview_actual_entry_uses_staged_locale_and_no_auth(self):
        with tempfile.TemporaryDirectory() as name:
            p=Path(name)
            theme=p/"fake-theme";background=theme/"Backgrounds";background.mkdir(parents=True)
            (theme/"Assets"/"icons").mkdir(parents=True)
            Image.new("RGB",(48,32),(25,32,68)).save(background/"laying.png")
            folder=p/"preview";folder.mkdir()
            values={"language":"ru_RU","video":0,"photo":0,"background":0,"autoAccent":0}
            with patch.object(helper,"THEME",theme):
                helper.prepare(folder,values,True)
                with patch.object(helper.subprocess,"call",return_value=0) as call:
                    self.assertEqual(helper.preview(folder),0)
                    self.assertEqual(call.call_args.args[0],["sddm-greeter-qt6","--test-mode","--theme",str(folder)])
            main=(folder/"Main.qml").read_text()
            self.assertIn('property bool introScreen: playIntro',main)
            self.assertIn('property real reveal: playIntro ? 0 : 1',main)
            self.assertNotIn('property bool introScreen: false',main)
            self.assertIn('if (!root.playIntro) { passwordBox.clear(); return }',main)
            self.assertIn('if (root.introScreen) root.forceActiveFocus()',main)
            self.assertIn('Qt.resolvedUrl("PreviewLocale.ini")',main)
            self.assertIn('AccessStrings.labels(root.languageCode).testClose',main)
            self.assertNotIn('sddm.login(',main)
            self.assertNotIn('sddm.powerOff()',main)
            self.assertNotIn('sddm.reboot()',main)
            self.assertEqual((folder/"PreviewLocale.ini").read_text(),"[General]\nlanguage=ru_RU\n")
            self.assertIn('language=ru_RU',(folder/"Login.ini").read_text())
            self.assertTrue((folder/"GearMask.js").is_file())
            self.assertTrue((folder/"ClockPlate.qml").is_file())
            self.assertTrue((folder/"AccessFace.qml").is_file())
if __name__=="__main__":unittest.main()
