#!/usr/bin/env python3
"""Edit ZZZ greeter assets without granting the shell administrative rights."""
import hashlib
import configparser, os, colorsys, fcntl, io, stat
from urllib.parse import unquote
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from PIL import Image, ImageOps

THEME = Path('/usr/share/sddm/themes/zzz-sddm-theme')
PRESENTATION = Path(__file__).resolve().parent / 'sddm-presentation'
ROOT = PRESENTATION.parents[1]
FALLBACK = ROOT / "Wallpapers/laying.png"
VIDEO = Path("Assets/videos/Lock Screen ZZZ.mp4")
INTRO = ROOT / "assets/videos/zzz-intro.mp4"
SOFTWARE_INTRO = Path("zzz-intro.webp")
AVATAR = Path('Assets/icons/avatar.png')
WALL = Path('Backgrounds/login-wall.png')
INI = Path('Login.ini')
DEFAULT = dict(photo=1, background=0, video=1, spin=285, clockPlate=2, follow=0, autoAccent=1, idle=30, blurEnabled=0, blurSamples=20, blurZoom=110, blurRadius=100, accent='#ff8457', language='')


def locale_code(value):
    # A presentation locale, not a command, OS locale or authentication setting.
    value = str(value).strip().replace("-", "_")
    if value in ("C", "POSIX"):
        return "en_US"
    if re.fullmatch(r"[a-zA-Z]{2,3}(?:_[a-zA-Z0-9]{2,8}){0,2}", value):
        return value
    return ""


def validated(values):
    result = DEFAULT.copy()
    for key, lo, hi in [('photo', 0, 1), ('video', 0, 1), ('background', 0, 1),
                        ('clockPlate', 0, 2), ('spin', 80, 450), ('follow', 0, 1), ('autoAccent', 0, 1), ('idle', 15, 300),
                        ('blurEnabled', 0, 1), ('blurSamples', 1, 200), ('blurZoom', 1, 150), ('blurRadius', 0, 234)]:
        result[key] = max(lo, min(hi, int(values.get(key, result[key]))))
    if re.fullmatch(r'#[0-9a-fA-F]{6}', values.get('accent', '')):
        result['accent'] = values['accent']
    result['language'] = locale_code(values.get('language', ''))
    return result


def read_config():
    conf = configparser.ConfigParser(interpolation=None)
    conf.optionxform = str
    conf.read(THEME / INI)
    data = validated(dict(conf['General']) if conf.has_section('General') else {})
    if not (THEME / AVATAR).is_file():
        data['photo'] = 0
    # Old static installs forced this switch off when no asset was present.
    if not (THEME / VIDEO).is_file() and INTRO.is_file():
        data['video'] = 1
    return data


CACHE = Path('/var/lib/zzz-end4') / str(os.getuid())
# Only the non-sensitive locale is shared with the SDDM process. The private
# wallpaper/session cache retains its original ownership and permissions.
PUBLIC_LOCALE = Path('/var/lib/zzz-end4') / ('ui-locale-' + str(os.getuid()))


def public_locale_ready(path):
    if path.is_symlink():
        raise ValueError("Unsafe UI locale directory")
    if not path.exists():
        return False
    info=path.stat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid!=os.getuid() or stat.S_IMODE(info.st_mode)!=0o755:
        raise ValueError("Unsafe UI locale directory")
    return True


def save_locale(language, cache=None):
    """Atomic locale-only cache, no sudo or login data."""
    language = locale_code(language)
    if not language:
        raise ValueError("Invalid UI locale")
    # Prior to owner-approved installation, keep the old private fallback
    # without weakening its mode; the real new greeter uses the separate dir.
    public = cache is None and public_locale_ready(PUBLIC_LOCALE)
    target = (PUBLIC_LOCALE if public else CACHE) if cache is None else Path(cache)
    with tempfile.TemporaryDirectory(dir=target) as name:
        draft = Path(name) / "locale.ini"
        draft.write_text("[General]\nlanguage=" + language + "\n", encoding="utf-8")
        draft.chmod(0o644 if public else 0o640)
        draft.replace(target / "locale.ini")


def resolve_selected_locale(selected, environment=None):
    """Use OS locale only for explicit Auto, not as fallback for a stale selection."""
    if selected != "auto":
        result=locale_code(selected)
        if not result: raise ValueError("Invalid selected interface locale")
        return result
    env=os.environ if environment is None else environment
    value=next((env.get(k) for k in ("LC_ALL","LC_MESSAGES","LANG") if env.get(k)), "C")
    return locale_code(value.split(".")[0].split("@")[0]) or "en_US"



def wallpaper(path):
    if path.startswith("file://"):
        path = unquote(path[7:])
    if not Path(path).is_file():
        raise ValueError("Missing wallpaper")
    if Path(path).suffix.lower() in (".mp4", ".webm", ".mkv", ".avi", ".mov"):
        path = io.BytesIO(subprocess.check_output(
            ["ffmpeg", "-nostdin", "-loglevel", "error", "-protocol_whitelist", "file,pipe",
             "-i", path, "-frames:v", "1", "-f", "image2pipe", "-vcodec", "png", "-"], timeout=20))
    with Image.open(path) as source:
        if source.width * source.height > 50000000:
            raise ValueError("Image exceeds 50 megapixels")
        image = ImageOps.exif_transpose(source).convert('RGB')
        image.thumbnail((3840, 3840), Image.Resampling.LANCZOS)
        image.info.clear()
        return image


def accent(image):
    colors = image.resize((64,64)).quantize(16, method=Image.Quantize.FASTOCTREE).convert("RGB").getcolors()
    choices = [colorsys.rgb_to_hls(*(v/255 for v in rgb)) for _, rgb in colors]
    h,l,s = max(choices, key=lambda c: c[2]*(1-1.8*abs(c[1]-0.5)))
    if s < .015:
        return "#e6e5e3"
    rgb = colorsys.hls_to_rgb(h, .73 if .58<h<.82 else .64, min(.95,max(.66,s*1.2)))
    return "#" + "".join(f"{round(c*255):02x}" for c in rgb)


def sampled_accent(image, sample):
    return sample if re.fullmatch(r"#[a-fA-F0-9]{6}", sample) else accent(image)


def sync(path, sample=""):
    with (CACHE / ".sync").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        image = wallpaper(path)
        with tempfile.TemporaryDirectory(dir=CACHE) as name:
            folder = Path(name)
            image.save(folder / "wall.png", compress_level=2)
            (folder / "session.ini").write_text("[General]\naccent=" + sampled_accent(image, sample) + "\n")
            for file in ("wall.png", "session.ini"):
                (folder / file).chmod(0o640)
                (folder / file).replace(CACHE / file)


def prepare(folder, values, preview_mode):
    data = validated(values)
    for key, enabled, rel in [('avatarPath', 'photo', AVATAR), ('wallPath', 'background', WALL)]:
        path = values.get(key, '')
        if not path or not data[enabled]:
            continue
        target = folder / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        with Image.open(path, formats=['PNG', 'JPEG', 'WEBP']) as source:
            if source.width * source.height > 50000000:
                raise ValueError('Image exceeds 50 megapixels')
            image = ImageOps.exif_transpose(source).convert('RGB')
            if rel == AVATAR:
                image = ImageOps.fit(image, (448, 448), Image.Resampling.LANCZOS)
            else:
                image.thumbnail((3840, 3840), Image.Resampling.LANCZOS)
            image.info.clear()
            image.save(target, format='PNG')
    if data['follow']:
        image = wallpaper(values['desktopPath'])
        if preview_mode:
            (folder / WALL).parent.mkdir(exist_ok=True)
            image.save(folder / WALL)
            data.update(follow=0, background=1)
    else:
        selected = WALL if data['background'] else Path('Backgrounds/laying.png')
        path = (folder if (folder / selected).exists() else THEME) / selected
        image = wallpaper(str(FALLBACK if not path.exists() and not data['background'] else path))
    if data['autoAccent']:
        data['accent'] = sampled_accent(image, values.get('sampled', ''))
    (folder / INI).write_text('[General]\n' + ''.join(f'{k}={v}\n' for k, v in data.items()))
    if preview_mode:
        (folder / 'PreviewLocale.ini').write_text('[General]\nlanguage=' + data['language'] + '\n')


def for_user(text):
    return text.replace('/1001/', f'/{os.getuid()}/').replace('ui-locale-1001/', f'ui-locale-{os.getuid()}/')


def upgrade_intro():
    """Only replace known stock presentation code, never a custom Main.qml."""
    uid = os.getuid()
    stock = {}
    for line in (PRESENTATION / "before.sha256").read_text().splitlines():
        digest, rel = line.split()
        stock.setdefault(rel, set()).add(digest)
    # Reviewed previously shipped revisions, including the portable source at
    # fbc3471. Main.qml is stored with a device-specific UID in installed themes.
    stock.setdefault("Main.qml", set()).update({
        "3a4b850501c807a86a278f9b6cb7cc74019ca871401e339e027eb220adef0010",
        "186d6e0b7089ebdd7183b1947f03dc7ad3a3b0836c81600fcc4f57e1f234e5d6",
    })
    stock.setdefault("SessionBar.qml", set()).add(
        "3de06ab6e7bda0cf67335b6ddbd39aa3d77ffacfd5445ba99946df9cb7aa8ef6")
    stock.setdefault("AccessStrings.js", set()).add(
        "4affbf1abedc9fd93141340f71486ed9a2550a0aec950e4003e134c232ca9d22")
    with tempfile.TemporaryDirectory() as name:
        def update(rel, text):
            draft = Path(name) / rel
            draft.write_text(text)
            subprocess.run(['sudo', '/usr/bin/install', '--backup=numbered', '-m', '0644',
                            '--', str(draft), str(THEME / rel)], check=True)

        if not (THEME / SOFTWARE_INTRO).is_file():
            subprocess.run(['sudo', '/usr/bin/install', '-m', '0644', '--',
                            str(INTRO.with_suffix('.webp')), str(THEME / SOFTWARE_INTRO)], check=True)
        for rel in ("Main.qml", "SessionBar.qml", "AccessStrings.js"):
            target = THEME / rel
            if target.is_symlink() or not target.is_file():
                continue
            original = target.read_text()
            normalized = original.replace(f'/{uid}/', '/1001/').replace(f'ui-locale-{uid}/', 'ui-locale-1001/') if rel == "Main.qml" else original
            revised = for_user((PRESENTATION / rel).read_text())
            if original == revised:
                continue
            if hashlib.sha256(normalized.encode()).hexdigest() in stock[rel]:
                update(Path(rel), revised)
            else:
                print(f"Preserved customized SDDM presentation: {rel}")
        if not (THEME / VIDEO).is_file():
            ini = THEME / INI
            if ini.is_file():
                old = ini.read_text()
                enabled = re.sub(r'(?m)^video\s*=\s*0[ \t]*$', 'video=1', old)
                if enabled != old:
                    update(INI, enabled)
            subprocess.run(['sudo', '/usr/bin/install', '-D', '-m', '0644', '--',
                            str(INTRO), str(THEME / VIDEO)], check=True)


def stage(folder, preview_mode=False):
    """Assemble a minimal self-contained Qt6 theme without private account data."""
    commons = folder / 'Components/Commons'
    commons.mkdir(parents=True, exist_ok=True)
    widgets = ROOT / 'modules/common/widgets'
    shutil.copytree(widgets / 'shapes', commons / 'shapes', dirs_exist_ok=True)
    shape = (widgets / 'MaterialShape.qml').read_text()
    (commons / 'MaterialShape.qml').write_text(shape.replace('import qs.modules.common.widgets.shapes', 'import "shapes"'))
    (folder / 'Components/Avatar.qml').write_text(
        'import QtQuick\nText { text: "person"; font.family: "Material Symbols Rounded"; font.pixelSize: height; color: "white" }\n')
    for source in [*PRESENTATION.glob('*.qml'), *PRESENTATION.glob('*.js')]:
        (folder / source.name).write_text(for_user(source.read_text()))
    (folder / 'Assets/icons').mkdir(parents=True, exist_ok=True)
    (folder / 'Backgrounds').mkdir(exist_ok=True)
    shutil.copyfile(ROOT / 'assets/icons/equipment.png', folder / 'Assets/icons/equipment.png')
    shutil.copyfile(FALLBACK, folder / 'Backgrounds/laying.png')
    (folder / 'metadata.desktop').write_text('[SddmGreeterTheme]\nName=ZZZ\nTheme-Id=zzz-sddm-theme\nMainScript=Main.qml\nConfigFile=theme.conf\nTheme-API=2.0\nQtVersion=6\n')
    (folder / 'theme.conf').write_text('[General]\nBackground=Backgrounds/laying.png\n')
    shutil.copyfile(INTRO.with_suffix('.webp'), folder / SOFTWARE_INTRO)
    if not preview_mode:
        (folder / VIDEO).parent.mkdir(exist_ok=True)
        shutil.copyfile(INTRO, folder / VIDEO)
    if not (folder / INI).exists():
        (folder / INI).write_text('[General]\nphoto=0\nvideo=1\n')


def preview(folder):
    if not (THEME / 'Components').is_dir():
        stage(folder, preview_mode=True)
    if not (folder / SOFTWARE_INTRO).exists():
        (folder / SOFTWARE_INTRO).symlink_to(INTRO.with_suffix('.webp'))
    # Only the small draft is copied. Reuse videos, fonts and other theme assets.
    for rel in ['Assets', 'Assets/icons', 'Backgrounds']:
        (folder / rel).mkdir(exist_ok=True)
    (folder / VIDEO).parent.mkdir(exist_ok=True)
    (folder / VIDEO).symlink_to(THEME / VIDEO if (THEME / VIDEO).is_file() else INTRO)
    for rel in ['.', 'Assets', 'Assets/icons', 'Backgrounds']:
        if not (THEME / rel).is_dir(): continue
        for source in (THEME / rel).iterdir():
            dest = folder / rel / source.name
            if source.name != 'Main.qml' and not dest.exists():
                dest.symlink_to(source)
    # Preview the reviewed presentation even if the system files await sudo.
    # No shell code is installed just by opening the preview.
    for name in ('AccessFace.qml', 'SessionBar.qml', 'AccessStrings.js', 'GearMask.js', 'ClockPlate.qml'):
        source = PRESENTATION / name
        if source.is_file():
            target = folder / name
            if target.is_symlink(): target.unlink()
            shutil.copyfile(source, target)
    source = PRESENTATION / 'Main.qml'
    qml = (source if source.is_file() else THEME / 'Main.qml').read_text()
    qml = qml.replace('"file:///var/lib/zzz-end4/ui-locale-1001/locale.ini"', 'Qt.resolvedUrl("PreviewLocale.ini")')
    # Replay the real intro/shutter only when the current preview draft enables
    # video. Keep the fast still/password preview for a disabled intro.
    qml = qml.replace('property bool introScreen: true', 'property bool introScreen: playIntro')
    qml = qml.replace('property real reveal: 0', 'property real reveal: playIntro ? 0 : 1')
    qml = qml.replace('Component.onCompleted: {\n        root.forceActiveFocus()',
                      'Component.onCompleted: {\n        if (root.introScreen) root.forceActiveFocus()\n        else passwordBox.forceActiveFocus()')
    qml = qml.replace('function exitTvScreen() {',
                      'function exitTvScreen() {\n        if (!root.playIntro) { passwordBox.clear(); return }')
    qml = qml.replace('sddm.login(user, passwordBox.text, root.currentSessionIndex)',
                      'passwordBox.clear(); root.failed = true; ')
    qml = qml.replace('sddm.powerOff()', 'root.Window.window.close()').replace('sddm.reboot()', 'root.Window.window.close()')
    qml = qml.replace('    id: root\n', '''    id: root
    Shortcut { sequence: "Ctrl+Q"; onActivated: root.Window.window.close() }
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: Math.max(54, parent.height * .075)
        anchors.leftMargin: Math.max(14, parent.width * .035)
        width: hint.implicitWidth + 34; height: 36; radius: 18; color: "#ed101012"; z: 300
        Text {
            id: hint
            anchors.centerIn: parent
            color: "#fff"
            font.bold: true
            text: AccessStrings.labels(root.languageCode).testClose
        }
    }
''', 1)
    (folder / 'Main.qml').write_text(qml)
    return subprocess.call(['sddm-greeter-qt6', '--test-mode', '--theme', str(folder)])


def selected_config(text):
    """Change only Current in [Theme], preserving all unrelated settings."""
    lines = text.splitlines(keepends=True)
    in_theme = False
    found = False
    result = []
    for line in lines:
        header = re.match(r"^\s*\[([^\]]+)\]", line)
        if header:
            in_theme = header[1].strip() == "Theme"
        if in_theme and re.match(r"^\s*Current\s*=", line):
            line = "Current=zzz-sddm-theme\n"
            found = True
        result.append(line)
    return "".join(result) if found else None


def select_theme():
    # /etc/sddm.conf overrides the drop-ins. Only edit it if it already
    # sets the theme. Otherwise own a dedicated local drop-in.
    main = Path("/etc/sddm.conf")
    target = Path("/etc/sddm.conf.d/zzzz-zzz-end4.conf")
    replacement = selected_config(main.read_text()) if main.is_file() else None
    if replacement is not None:
        target = main
    else:
        replacement = "[Theme]\nCurrent=zzz-sddm-theme\n"
    if target.is_symlink():
        raise ValueError(f"Refusing a linked SDDM config: {target}")
    mode = "0644"
    if target.exists():
        if target.read_text() == replacement:
            return
        mode = format(target.stat().st_mode & 0o777, "04o")
    with tempfile.TemporaryDirectory() as work:
        draft = Path(work) / "theme.conf"
        draft.write_text(replacement)
        subprocess.run(["sudo", "/usr/bin/install", "-D", "--backup=numbered", "-m", mode,
                        "-o", "root", "-g", "root", "--", str(draft), str(target)], check=True)


def apply(folder):
    # The privileged command can install only these specific data files.
    for rel in (AVATAR, WALL, INI):
        if (folder / rel).is_file():
            subprocess.run(['sudo', '/usr/bin/install', '-m', '0644', '-o', 'root', '-g', 'root',
                            '--', str(folder / rel), str(THEME / rel)], check=True)
    print('SDDM settings saved.')


def main():
    mode = sys.argv[1]
    if mode == 'select-theme':
        select_theme()
        return 0
    if mode == 'upgrade-intro':
        upgrade_intro()
        return 0
    if mode == 'stage':
        stage(Path(sys.argv[2]))
        return 0
    if mode == 'locale':
        save_locale(sys.argv[2])
        return 0
    if mode == 'seed-locale':
        # Installer already validated/created the dedicated public locale dir.
        if not public_locale_ready(PUBLIC_LOCALE):
            raise ValueError("UI locale directory not installed")
        save_locale(resolve_selected_locale(sys.argv[2]))
        return 0
    if mode == 'sync':
        if read_config()['follow']:
            sync(sys.argv[2], sys.argv[3] if len(sys.argv)>3 else "")
        return 0
    if mode == 'read':
        print(json.dumps(dict(read_config(), installed=(THEME / 'Main.qml').is_file(),
                              hasVideo=(THEME / VIDEO).is_file() or INTRO.is_file(), greeter=bool(shutil.which('sddm-greeter-qt6')),
                              terminal=bool(shutil.which('kitty')))))
        return 0
    if mode == 'install-data':
        # Run in Kitty, where sudo has a terminal, never from read/preview.
        subprocess.run(["bash", str(PRESENTATION / "bootstrap.sh")], check=True)
        apply(Path(sys.argv[2]))
        (Path(sys.argv[2]) / ".saved").touch()
        return 0
    if mode not in ('apply', 'preview'):
        raise ValueError('Invalid mode')
    with tempfile.TemporaryDirectory(prefix='zzz-greeter-') as name:
        folder = Path(name)
        values = json.loads(sys.argv[2])
        prepare(folder, values, mode == 'preview')
        if mode == 'preview':
            return preview(folder)
        result = subprocess.call(['kitty', '--title', 'SDDM · Save', 'python3', str(Path(__file__).resolve()),
                                'install-data', str(folder)])
        if not (folder / '.saved').is_file(): return 1
        if not result and read_config()['follow']:
            sync(values['desktopPath'], values.get('sampled', ''))
        return result


if __name__ == '__main__':
    sys.exit(main())
