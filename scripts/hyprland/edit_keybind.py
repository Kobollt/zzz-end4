"""Create and rebind literal Hyprland shortcuts in the two end4 Lua files."""
import ctypes
import hashlib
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


# Match only self-contained commands in custom/keybinds.lua, including entries
# saved by earlier versions. Never rewrite Lua expressions or extra options.
STRING = r'("(?:[^"\\]|\\.)*")'
CUSTOM = re.compile(
    rf'\s*hl\.bind\(\s*"[^"]+"\s*,\s*hl\.dsp\.exec_cmd\(\s*{STRING}\s*\)\s*,'
    rf'\s*\{{\s*description\s*=\s*{STRING}\s*\}}\s*\)\s*'
)


def custom_fields(path, line):
    if path.name != "keybinds.lua" or path.parent.name != "custom":
        return {}
    match = CUSTOM.fullmatch(line)
    if not match:
        return {}
    try:
        command, name = (json.loads(value) for value in match.groups())
    except ValueError:
        return {}
    if not all(c.isprintable() for c in name + command) or "[hidden]" in line:
        return {}
    return {"customCommand": command, "comment": name,
            "revision": hashlib.sha256(line.rstrip("\r\n").encode()).hexdigest()}


def binding_span(lines, index):
    """Return the end and revision of one standalone literal hl.bind call."""
    if not BIND.match(lines[index]):
        return None
    depth = 0
    tokens = re.compile(r""""(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|--.*|\[=*\[|["'()]""")
    for pos in range(index, len(lines)):
        line = lines[pos]
        for token in tokens.finditer(line):
            value = token[0]
            if value.startswith("--"):
                if re.match(r"--\[=*\[", value):
                    return None
                break
            if value.startswith("[") or value in ('"', "'"):
                return None
            if value == "(":
                depth += 1
            elif value == ")":
                depth -= 1
                if depth == 0:
                    if not re.fullmatch(r'\s*;?\s*(?:--(?!\[=*\[).*)?\s*', line[token.end():]):
                        return None
                    block = "\n".join(s.rstrip("\r\n") for s in lines[index:pos + 1])
                    return pos + 1, hashlib.sha256(block.encode()).hexdigest()
    return None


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


def update(path, index, old, chord, *, revision=None, name=None, command=None, delete=False):
    path = path.resolve(strict=True)
    source = path.read_bytes()
    lines = source.decode().splitlines(keepends=True)
    match = BIND.match(lines[index]) if 0 <= index < len(lines) else None
    if not match or match[1] != old:
        raise ValueError("File changed. Reopen shortcuts.")
    marker = DEFAULT.match(lines[index - 1]) if index else None
    editing_action = name is not None or command is not None
    if delete:
        span = binding_span(lines, index)
        if not span or span[1] != revision:
            raise ValueError("Binding changed or is not standalone. Reopen shortcuts.")
        del lines[index - int(bool(marker)):span[0]]
        commit(path, source, "".join(lines))
        return
    if editing_action:
        fields = custom_fields(path, lines[index])
        if not fields or revision != fields["revision"]:
            raise ValueError("Command changed or is not editable. Reopen shortcuts.")
        match_action = CUSTOM.fullmatch(lines[index])
        label, action = quote_action(name, command)
        # Work right to left to preserve offsets, indentation and line endings.
        for group, value in [(2, label), (1, action)]:
            start, end = match_action.span(group)
            lines[index] = lines[index][:start] + value + lines[index][end:]
    new = normalize(chord)
    original = marker[1] if marker else old
    if canonical(new) == canonical(old):
        if editing_action and "".join(lines).encode() != source:
            commit(path, source, "".join(lines))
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


def quote_action(name, command):
    name, command = (name or "").strip(), (command or "").strip()
    if not name or not command:
        raise ValueError("Enter a name and a command")
    if any(not c.isprintable() for c in name + command) or "[hidden]" in name + command:
        raise ValueError("Use a single line without control characters or [hidden]")
    # Printable JSON strings are valid Lua strings, including quotes and backslashes.
    return json.dumps(name, ensure_ascii=False), json.dumps(command, ensure_ascii=False)


def create(path, chord, name, command):
    path = path.resolve()
    label, action = quote_action(name, command)
    new = normalize(chord)
    check_available(path, None, new)
    path.parent.mkdir(parents=True, exist_ok=True)
    source = path.read_bytes() if path.exists() else None
    content = (source or b"").decode()
    if content and not content.endswith("\n"):
        content += "\n"
    content += f'hl.bind("{new}", hl.dsp.exec_cmd({action}), {{ description = {label} }})\n'
    commit(path, source, content)


if __name__ == "__main__":
    try:
        if sys.argv[1] == "--create":
            create(Path(sys.argv[2]), *sys.argv[3:])
        elif sys.argv[1] in ("--edit", "--delete"):
            mode, path, index, old, revision, *values = sys.argv[1:]
            if mode == "--delete":
                update(Path(path), int(index), old, old, revision=revision, delete=True)
            else:
                chord, name, command = values
                update(Path(path), int(index), old, chord, revision=revision, name=name, command=command)
        else:
            update(Path(sys.argv[1]), int(sys.argv[2]), *sys.argv[3:])
    except (ValueError, IndexError, OSError, subprocess.SubprocessError) as error:
        print(str(error))
        sys.exit(1)
    if subprocess.run(["hyprctl", "reload"], stdout=subprocess.DEVNULL).returncode:
        print("Saved. Reload Hyprland manually.")
