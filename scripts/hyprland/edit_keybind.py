"""Replace one literal hl.bind chord without rewriting other Lua code."""
import ctypes
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


def canonical(chord):
    parts = [s.strip().lower() for s in chord.split("+")]
    return (*sorted(parts[:-1]), parts[-1])


def update(path, index, old, chord):
    path = path.resolve(strict=True)
    source = path.read_bytes()
    lines = source.decode().splitlines(keepends=True)
    pattern = re.compile(r'^\s*hl\.bind\s*\(\s*"([^"]+)"')
    match = pattern.match(lines[index])
    if not match or match[1] != old:
        raise ValueError("File changed. Reopen shortcuts.")
    parts = [s.strip() for s in chord.split("+")]
    mods, key = [s.upper() for s in parts[:-1]], parts[-1]
    if len(set(mods)) != len(mods) or set(mods) - {"SUPER", "CTRL", "SHIFT", "ALT"}:
        raise ValueError("Use SUPER, CTRL, SHIFT or ALT")
    if not re.fullmatch(r"[a-zA-Z0-9_]+", key) or not ctypes.CDLL("libxkbcommon.so.0").xkb_keysym_from_name(key.encode(), 1):
        raise ValueError("Use a key name like Tab, Slash or F4")
    new = " + ".join(mods + [key])
    for sibling in {path, path.parent.parent / "custom/keybinds.lua", path.parent.parent / "hyprland/keybinds.lua"}:
        if not sibling.exists():
            continue
        for i, line in enumerate(sibling.read_text().splitlines()):
            other = pattern.match(line)
            if other and (sibling.resolve() != path or i != index) and canonical(other[1]) == canonical(new):
                raise ValueError("Shortcut already used")
    lines[index] = lines[index][:match.start(1)] + new + lines[index][match.end(1):]
    with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
        staged = Path(tmp) / "bindings"
        staged.write_bytes("".join(lines).encode())
        shutil.copymode(path, staged)
        if shutil.which("luac"):
            subprocess.run(["luac", "-p", staged], check=True)
        if path.read_bytes() != source:
            raise ValueError("File changed. Reopen shortcuts.")
        backup = path.with_suffix(".lua.zzz-backup")
        if backup.is_symlink():
            raise ValueError("Invalid backup path")
        shutil.copy2(path, Path(tmp) / "backup")
        os.replace(Path(tmp) / "backup", backup)
        os.replace(staged, path)


if __name__ == "__main__":
    try:
        update(Path(sys.argv[1]), int(sys.argv[2]), *sys.argv[3:])
    except (ValueError, IndexError, OSError, subprocess.SubprocessError) as error:
        print(str(error))
        sys.exit(1)
    if subprocess.run(["hyprctl", "reload"], stdout=subprocess.DEVNULL).returncode:
        print("Saved. Reload Hyprland manually.")
