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
DEFAULT = re.compile(r'^\s*-- zzz-default: (.+?)(?: \| (".*"))?\s*$')
BUTTON = re.compile(r"mouse:(?:27[2-9]|28[0-7])")
WHEELS = {"mouse_up", "mouse_down", "mouse_left", "mouse_right"}
ALIASES = {"/": "Slash", ".": "Period", "esc": "Escape", "enter": "Return"}


STRING = r'("(?:[^"\\]|\\.)*")'
EXEC = re.compile(rf'hl\.dsp\.exec_cmd\(\s*{STRING}\s*\)')
TOKENS = re.compile(r""""(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|--[^\n]*|[(){},]|\bdescription\b""")


def action_parts(block):
    """Locate the action and optional literal description without rebuilding the options."""
    start = BIND.match(block).end()
    depth = 0
    separator = label = None
    for token in TOKENS.finditer(block, start):
        value = token[0]
        if value in ("(", "{"):
            depth += 1
        elif value in (")", "}"):
            if depth == 0:
                end = separator if separator is not None else token.start()
                action = block[start:end].strip()
                left = block.index(action, start)
                if separator is None:
                    label = (end, end, ', { description = ', ' }')
                elif label is None:
                    options = re.match(r'\s*\{', block[separator+1:])
                    if not options:
                        return None
                    pos = separator + 1 + options.end()
                    label = (pos, pos, ' description = ', ', ')
                return left, left + len(action), label
            depth -= 1
        elif value == "," and depth == 0:
            if separator is not None:
                return None
            separator = token.start()
        elif value == "description" and depth == 1 and separator is not None:
            match = re.compile(rf'description\s*=\s*{STRING}(?=\s*[,;}}])').match(block, token.start())
            if not match:
                return None
            label = (*match.span(1), '', '')


def action_fields(block, revision):
    parts = action_parts(block)
    if not parts:
        return {}
    left, right, _ = parts
    action = block[left:right]
    match = EXEC.fullmatch(action)
    if match:
        try:
            return dict(customCommand=json.loads(match[1]), revision=revision, lua=False)
        except ValueError:
            pass
    return dict(customCommand=" ".join(line.strip() for line in action.splitlines()),
                revision=revision, lua=True)


def lua_expression(command):
    if not shutil.which("luac"):
        raise ValueError("Install luac to validate Lua actions")
    result = subprocess.run(["luac", "-p", "-"], input=f"return ({command})",
                            text=True, capture_output=True)
    if result.returncode:
        raise ValueError("Invalid Lua action. Enter a dispatcher or function.")
    return command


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
        lines = sibling.read_text().splitlines()
        for i, line in enumerate(lines):
            other = BIND.match(line)
            if other and (sibling.resolve() != path or i != index) and canonical(other[1]) == canonical(chord):
                # Use the same label as the shortcuts list, even if a search
                # or category filter currently hides that row. Import lazily
                # because the reader also uses our binding-span helpers.
                from get_keybinds import parse_lua_bind

                span = binding_span(lines, i)
                block = "\n".join(lines[i:span[0]]) if span else line
                row = parse_lua_bind(block)
                label = row["comment"] if row else f"Hidden binding in {sibling.parent.name}/{sibling.name}:{i + 1}"
                raise ValueError(f"Shortcut already used: {label} ({other[1]})")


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


def restore(path, index, old, revision):
    path = path.resolve(strict=True)
    source = path.read_bytes()
    lines = source.decode().splitlines(keepends=True)
    marker = DEFAULT.match(lines[index - 1]) if 0 < index < len(lines) else None
    span = binding_span(lines, index) if marker else None
    if not span or span[1] != revision or BIND.match(lines[index])[1] != old:
        raise ValueError("Shortcut changed. Reopen shortcuts.")
    if not marker[2]:  # Earlier versions stored just the chord.
        return update(path, index, old, marker[1])
    block = json.loads(marker[2])
    saved = block.splitlines()
    original = binding_span(saved, 0) if saved else None
    if not original or original[0] != len(saved) or BIND.match(saved[0])[1] != marker[1]:
        raise ValueError("Invalid shortcut snapshot")
    if canonical(old) != canonical(marker[1]):
        check_available(path, index, marker[1])
    lines[index - 1:span[0]] = [block]
    commit(path, source, "".join(lines))


def update(path, index, old, chord, *, revision=None, name=None, command=None, delete=False, lua=False):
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
        span = binding_span(lines, index)
        if not span or revision != span[1]:
            raise ValueError("Command changed. Reopen shortcuts.")
        block = "".join(lines[index:span[0]])
        # Save the original Lua call once, including options and multiline functions.
        if not marker or not marker[2]:
            baseline = block[:match.start(1)] + (marker[1] if marker else old) + block[match.end(1):]
        fields = action_fields(block, revision)
        if not fields:
            raise ValueError("Cannot safely rewrite this action")
        left, right, (start, end, prefix, suffix) = action_parts(block)
        label, quoted = quote_action(name, command)
        block = block[:start] + prefix + label + suffix + block[end:]
        if command != fields["customCommand"] or lua != fields["lua"]:
            action = lua_expression(command) if lua else f"hl.dsp.exec_cmd({quoted})"
            block = block[:left] + action + block[right:]
        if not action_parts(block):
            raise ValueError("Unsupported Lua expression")
        lines[index:span[0]] = [block]
    new = normalize(chord)
    original = marker[1] if marker else old
    changed = canonical(new) != canonical(old)
    if changed:
        if BUTTON.fullmatch(old.split("+")[-1].strip()) and re.search(r'\bmouse\s*=\s*true', lines[index]):
            if not BUTTON.fullmatch(new.split("+")[-1].strip()):
                raise ValueError("Drag and resize require a mouse button")
        check_available(path, index, new)
        if canonical(original) == canonical(new):
            normalize(original)
            new = original
        lines[index] = lines[index][:match.start(1)] + new + lines[index][match.end(1):]
    if "".join(lines).encode() == source:
        return
    snapshot = marker[2] if marker else None
    if editing_action and not snapshot:
        snapshot = json.dumps(baseline, ensure_ascii=False)
    if snapshot and editing_action and lines[index] == json.loads(snapshot):
        snapshot = None
    if snapshot or canonical(original) != canonical(new):
        indent = re.match(r'\s*', lines[index])[0]
        suffix = " | " + snapshot if snapshot else ""
        lines[index - int(bool(marker)):index] = [f"{indent}-- zzz-default: {original}{suffix}\n"]
    elif marker:
        del lines[index - 1]
    commit(path, source, "".join(lines))


def quote_action(name, command):
    name, command = (name or "").strip(), (command or "").strip()
    if not name or not command:
        raise ValueError("Enter a name and a command")
    if any(not c.isprintable() for c in name + command) or "[hidden]" in name + command:
        raise ValueError("Use a single line without control characters or [hidden]")
    # Printable JSON strings are valid Lua strings, including quotes and backslashes.
    return json.dumps(name, ensure_ascii=False), json.dumps(command, ensure_ascii=False)


def create(path, chord, name, command, lua=False):
    path = path.resolve()
    label, quoted = quote_action(name, command)
    action = lua_expression(command) if lua else f"hl.dsp.exec_cmd({quoted})"
    new = normalize(chord)
    check_available(path, None, new)
    path.parent.mkdir(parents=True, exist_ok=True)
    source = path.read_bytes() if path.exists() else None
    content = (source or b"").decode()
    if content and not content.endswith("\n"):
        content += "\n"
    content += f'hl.bind("{new}", {action}, {{ description = {label} }})\n'
    commit(path, source, content)


if __name__ == "__main__":
    try:
        lua = sys.argv[1] in ("--create-lua", "--edit-lua")
        if sys.argv[1] == "--restore":
            restore(Path(sys.argv[2]), int(sys.argv[3]), *sys.argv[4:])
        elif sys.argv[1] in ("--create", "--create-lua"):
            create(Path(sys.argv[2]), *sys.argv[3:], lua=lua)
        elif sys.argv[1] in ("--edit", "--edit-lua", "--delete"):
            mode, path, index, old, revision, *values = sys.argv[1:]
            if mode == "--delete":
                update(Path(path), int(index), old, old, revision=revision, delete=True)
            else:
                chord, name, command = values
                update(Path(path), int(index), old, chord, revision=revision, name=name, command=command, lua=lua)
        else:
            update(Path(sys.argv[1]), int(sys.argv[2]), *sys.argv[3:])
    except (ValueError, IndexError, OSError, subprocess.SubprocessError) as error:
        print(str(error))
        sys.exit(1)
    if subprocess.run(["hyprctl", "reload"], stdout=subprocess.DEVNULL).returncode:
        print("Saved. Reload Hyprland manually.")
