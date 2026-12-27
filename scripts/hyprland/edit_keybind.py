"""Create and rebind literal Hyprland shortcuts in the two end4 Lua files."""
import ctypes
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

BIND = re.compile(r'^\s*hl\.bind\s*\(\s*"([^"]+)"\s*,')
DEFAULT = re.compile(r'^\s*-- zzz-default: (.+?)\s*$')
BUTTON = re.compile(r"mouse:(?:27[2-9]|28[0-7])")
WHEELS = {"mouse_up", "mouse_down", "mouse_left", "mouse_right"}
ALIASES = {"/": "Slash", ".": "Period", "esc": "Escape", "enter": "Return"}


def normalize(chord):
    parts = [s.strip() for s in chord.split("+")] if "+" in chord else chord.split()
    if not parts:
        raise ValueError("Enter a key combination")
    mods = ["SUPER" if s.upper() == "WIN" else s.upper() for s in parts[:-1]]
    if len(set(mods)) != len(mods) or set(mods) - {"SUPER", "CTRL", "SHIFT", "ALT"}:
        raise ValueError("Use WIN, CTRL, SHIFT or ALT")
    key = ALIASES.get(parts[-1].lower(), parts[-1])
    if not mods and key.lower() in {"mouse:272", "mouse:273"}:
        raise ValueError("Add WIN, CTRL, ALT or SHIFT to keep normal left and right clicks working")
    if BUTTON.fullmatch(key.lower()) or key.lower() in WHEELS:
        key = key.lower()
    elif not re.fullmatch(r"[a-zA-Z0-9_]+", key) or not ctypes.CDLL("libxkbcommon.so.0").xkb_keysym_from_name(key.encode(), 1):
        raise ValueError("Use a key name, mouse:272–287 or mouse_up / mouse_down")
    return " + ".join(mods + [key])


def canonical(chord):
    parts = [s.strip().lower() for s in chord.split("+")]
    return (*sorted(parts[:-1]), ALIASES.get(parts[-1], parts[-1]).lower())


def check_available(path, index, chord):
    for sibling in {path, path.parent.parent / "custom/keybinds.lua", path.parent.parent / "hyprland/keybinds.lua"}:
        if not sibling.exists():
            continue
        for i, line in enumerate(sibling.read_text().splitlines()):
            other = BIND.match(line)
            if other and (sibling.resolve() != path or i != index) and canonical(other[1]) == canonical(chord):
                raise ValueError("Shortcut already used")


def commit(path, source, content):
    with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
        staged = Path(tmp) / "bindings"
        staged.write_bytes(content.encode())
        if shutil.which("luac"):
            subprocess.run(["luac", "-p", staged], check=True, capture_output=True)
        if source is None:
            staged.chmod(0o600)
            os.link(staged, path)  # Fail safely if the file appeared in the meantime.
            return
        if path.read_bytes() != source:
            raise ValueError("File changed. Reopen shortcuts.")
        shutil.copymode(path, staged)
        backup = path.with_suffix(".lua.zzz-backup")
        if backup.is_symlink():
            raise ValueError("Invalid backup path")
        shutil.copy2(path, Path(tmp) / "backup")
        os.replace(Path(tmp) / "backup", backup)
        os.replace(staged, path)


def update(path, index, old, chord):
    path = path.resolve(strict=True)
    source = path.read_bytes()
    lines = source.decode().splitlines(keepends=True)
    match = BIND.match(lines[index]) if 0 <= index < len(lines) else None
    if not match or match[1] != old:
        raise ValueError("File changed. Reopen shortcuts.")
    new = normalize(chord)
    marker = DEFAULT.match(lines[index - 1]) if index else None
    original = marker[1] if marker else old
    if canonical(new) == canonical(old):
        return
    if BUTTON.fullmatch(old.split("+")[-1].strip()) and re.search(r'\bmouse\s*=\s*true', lines[index]):
        if not BUTTON.fullmatch(new.split("+")[-1].strip()):
            raise ValueError("Drag and resize require a mouse button")
    check_available(path, index, new)
    reset = canonical(original) == canonical(new)
    if reset:
        normalize(original)
        new = original
    lines[index] = lines[index][:match.start(1)] + new + lines[index][match.end(1):]
    if reset and marker:
        del lines[index - 1]
    elif not marker:
        indent = re.match(r'\s*', lines[index])[0]
        lines.insert(index, f"{indent}-- zzz-default: {old}\n")
    commit(path, source, "".join(lines))


def create(path, chord, name, command):
    path = path.resolve()
    name, command = name.strip(), command.strip()
    if not name or not command:
        raise ValueError("Enter a name and a command")
    if any(not c.isprintable() for c in name + command) or "[hidden]" in name + command:
        raise ValueError("Use a single line without control characters or [hidden]")
    new = normalize(chord)
    check_available(path, None, new)
    path.parent.mkdir(parents=True, exist_ok=True)
    source = path.read_bytes() if path.exists() else None
    content = (source or b"").decode()
    if content and not content.endswith("\n"):
        content += "\n"
    # JSON string quoting is valid Lua for printable Unicode, including quotes and backslashes.
    action = json.dumps(command, ensure_ascii=False)
    label = json.dumps(name, ensure_ascii=False)
    content += f'hl.bind("{new}", hl.dsp.exec_cmd({action}), {{ description = {label} }})\n'
    commit(path, source, content)


if __name__ == "__main__":
    try:
        if sys.argv[1] == "--create":
            create(Path(sys.argv[2]), *sys.argv[3:])
        else:
            update(Path(sys.argv[1]), int(sys.argv[2]), *sys.argv[3:])
    except (ValueError, IndexError, OSError, subprocess.SubprocessError) as error:
        print(str(error))
        sys.exit(1)
    if subprocess.run(["hyprctl", "reload"], stdout=subprocess.DEVNULL).returncode:
        print("Saved. Reload Hyprland manually.")
