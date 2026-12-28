#!/usr/bin/env python3
"""Install the optional, application-specific ZZZ Dolphin style (no sudo)."""

import argparse
import os
from pathlib import Path
import re
import shutil
import tempfile

ROOT = Path(__file__).resolve().parent
SCHEME = "ZZZDolphin"
MARKER = "X-ZZZ-End4-Dolphin=true"
LAUNCHER = "# Managed by zzz-end4:"


def xdg(var, fallback):
    value = Path(os.environ.get(var, ""))
    return value if value.is_absolute() else fallback


def scoped_scheme(original):
    """Change exactly Dolphin's UiSettings ColorScheme, preserving other keys."""
    lines = original.splitlines(keepends=True)
    sections = [i for i, line in enumerate(lines) if line.strip() == "[UiSettings]"]
    if len(sections) > 1:
        raise ValueError("Duplicate [UiSettings] sections in dolphinrc")
    if not sections:
        prefix = original
        if prefix and not prefix.endswith("\n"):
            prefix += "\n"
        return prefix + ("\n" if prefix else "") + "[UiSettings]\nColorScheme=" + SCHEME + "\n"
    start = sections[0]
    end = next((i for i in range(start + 1, len(lines)) if lines[i].lstrip().startswith("[")), len(lines))
    keys = [i for i in range(start + 1, end) if re.match(r"^\s*ColorScheme(?:\[.*\])?\s*=", lines[i])]
    if len(keys) > 1 or any("[" in lines[i].split("=", 1)[0] for i in keys):
        raise ValueError("Ambiguous or immutable ColorScheme in dolphinrc")
    value = "ColorScheme=" + SCHEME + "\n"
    if keys:
        if lines[keys[0]].strip() == value.strip():
            return original
        lines[keys[0]] = value
    else:
        if end == len(lines) and lines and not lines[-1].endswith("\n"):
            lines[-1] += "\n"
        lines.insert(end, value)
    return "".join(lines)


def desktop_override(original, wrapper):
    """Preserve translations/actions; only redirect native Dolphin launches."""
    command = str(wrapper)
    if any(c in command for c in '\n\r%"\\$`'):
        raise ValueError("Unsupported special character in launcher path")
    rendered = '"' + command + '"' if any(c.isspace() for c in command) else command
    main, changed_main, main_found = False, False, False
    lines = []
    marker_present = False
    for line in original.splitlines():
        if line.startswith("["):
            if main and not marker_present:
                lines.append(MARKER)
                marker_present = True
            main = line == "[Desktop Entry]"
            main_found |= main
        if main and line == MARKER:
            marker_present = True
        if line.startswith("Exec="):
            body = line[5:]
            match = re.match(r'^(?:dolphin|/usr/bin/dolphin)(?=\s|$)', body)
            if match:
                line = "Exec=" + rendered + body[match.end():]
                changed_main |= main
            elif body == rendered or body.startswith(rendered + " "):
                changed_main |= main
            elif main:
                raise ValueError("Existing Dolphin desktop entry uses a different executable; preserved")
        if main and line == "DBusActivatable=true":
            line = "DBusActivatable=false"
        lines.append(line)
    if main and not marker_present:
        lines.append(MARKER)
    if not main_found or not changed_main:
        raise ValueError("Dolphin desktop entry has no native Dolphin Exec")
    return "\n".join(lines) + "\n"


def require_regular(path):
    if path.is_symlink() or any(parent.is_symlink() for parent in path.parents):
        raise ValueError(f"Refusing to edit a symlink: {path}")
    if path.exists() and not path.is_file():
        raise ValueError(f"Not a regular file: {path}")


def create_plan(home, config, data, system_desktop):
    wrapper = home / ".local/bin/zzz-dolphin"
    desktop = data / "applications/org.kde.dolphin.desktop"
    rc = config / "dolphinrc"
    qss = config / "zzz-end4/dolphin/dolphin.qss"
    scheme = data / "color-schemes/ZZZDolphin.colors"
    for path in (wrapper, desktop, rc, qss, scheme):
        require_regular(path)
    if wrapper.exists() and LAUNCHER not in wrapper.read_text():
        raise ValueError(f"Existing custom launcher preserved: {wrapper}")
    source_desktop = desktop if desktop.exists() else system_desktop
    old_rc = rc.read_text() if rc.exists() else ""
    return {
        qss: (ROOT.joinpath("dolphin.qss").read_bytes(), 0o644),
        scheme: (ROOT.joinpath("ZZZDolphin.colors").read_bytes(), 0o644),
        wrapper: (ROOT.joinpath("launcher.sh").read_bytes(), 0o755),
        desktop: (desktop_override(source_desktop.read_text(), wrapper).encode(), 0o644),
        rc: (scoped_scheme(old_rc).encode(), 0o644 if not rc.exists() else rc.stat().st_mode & 0o777),
    }


def apply_plan(plan, state, home, apply):
    changed = {
        path: (content, mode) for path, (content, mode) in plan.items()
        if not path.exists() or path.read_bytes() != content or path.stat().st_mode & 0o777 != mode
    }
    for path in changed:
        print("update" if path.exists() else "create", path)
    if not changed:
        print("ZZZ Dolphin style already installed.")
        return None
    if not apply:
        print("Preview only. Use --apply to install.")
        return None
    existing = [path for path in changed if path.exists()]
    backup = None
    if existing:
        directory = state / "zzz-end4/backups"
        directory.mkdir(parents=True, exist_ok=True)
        backup = Path(tempfile.mkdtemp(prefix="dolphin-", dir=directory))
        for path in existing:
            try:
                relative = path.relative_to(home)
            except ValueError:
                # Custom XDG roots outside HOME still get distinct backup paths.
                relative = Path("xdg") / path.relative_to(path.anchor)
            saved = backup / relative
            saved.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, saved)
        print("Backup:", backup)
    # All checks and backups precede changes. Each individual replacement is atomic.
    for path, (content, mode) in changed.items():
        path.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
            candidate = Path(tmp) / path.name
            candidate.write_bytes(content)
            candidate.chmod(mode)
            candidate.replace(path)
    print("ZZZ Dolphin style installed; existing Dolphin windows are unchanged until next launch.")
    return backup


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="install/update style with backups")
    args = parser.parse_args()
    if os.getuid() == 0:
        parser.error("Run as the desktop user without sudo.")
    binary = Path("/usr/bin/dolphin")
    system_desktop = Path("/usr/share/applications/org.kde.dolphin.desktop")
    if not binary.is_file() or not system_desktop.is_file():
        print("Dolphin not installed; optional ZZZ style skipped.")
        return
    home = Path.home()
    config = xdg("XDG_CONFIG_HOME", home / ".config")
    data = xdg("XDG_DATA_HOME", home / ".local/share")
    state = xdg("XDG_STATE_HOME", home / ".local/state")
    try:
        plan = create_plan(home, config, data, system_desktop)
        apply_plan(plan, state, home, args.apply)
    except (OSError, ValueError) as exc:
        parser.exit(1, f"ZZZ Dolphin: {exc}\n")


if __name__ == "__main__":
    main()
