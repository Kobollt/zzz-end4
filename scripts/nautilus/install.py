#!/usr/bin/env python3
"""Install only the ZZZ Nautilus CSS block in the native GTK user stylesheet."""
import argparse
import datetime
import os
from pathlib import Path
import tempfile
import shutil
import stat

SOURCE = Path(__file__).with_name("nautilus.css")
START = b"/* ZZZ \xe2\x80\x94 Nautilus only."
END = b"/* End ZZZ \xe2\x80\x94 Nautilus only */"


def managed_css(original, style):
    if not style.startswith(START) or style.count(START) != 1 or style.count(END) != 1 or not style.rstrip().endswith(END):
        raise ValueError("Invalid source CSS markers")
    style = style.rstrip(b"\n")
    starts, ends = original.count(START), original.count(END)
    if starts != ends or starts > 1:
        raise ValueError("Ambiguous existing Nautilus markers; kept untouched")
    if starts:
        start = original.index(START)
        end = original.index(END)
        if end < start:
            raise ValueError("Reversed Nautilus markers; kept untouched")
        return original[:start] + style + original[end + len(END):]
    return original + (b"\n" if original and not original.endswith(b"\n") else b"") + style + b"\n"


def install(config, state, *, apply=False):
    target = config / "gtk-4.0/gtk.css"
    if target.is_symlink() or any(parent.is_symlink() for parent in target.parents):
        raise ValueError("GTK stylesheet path is a symlink; kept untouched")
    if target.exists() and not target.is_file():
        raise ValueError("GTK stylesheet is not a regular file; kept untouched")
    previous = target.read_bytes() if target.exists() else b""
    new = managed_css(previous, SOURCE.read_bytes())
    if previous == new:
        print("Nautilus style already installed.")
        return
    print(("update " if target.exists() else "create ") + str(target))
    if not apply:
        return
    mode = stat.S_IMODE(target.stat().st_mode) if target.exists() else 0o644
    if target.exists():
        stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S-%f")
        backup = state / "zzz-end4/backups" / ("nautilus-" + stamp)
        backup.mkdir(parents=True, mode=0o700)
        shutil.copy2(target, backup / "gtk.css")
        print("Backed up existing GTK stylesheet:", backup)
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, pending = tempfile.mkstemp(prefix=".zzz-nautilus-", dir=target.parent)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(new)
        os.chmod(pending, mode)
        os.replace(pending, target)
    finally:
        if os.path.exists(pending):
            os.unlink(pending)
    print("Nautilus style installed; existing Nautilus windows are unchanged until next launch.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    if not shutil.which("nautilus"):
        print("Nautilus is not installed; skipping optional style.")
        return
    home = Path.home()
    config = Path(os.environ.get("XDG_CONFIG_HOME") or home / ".config")
    state = Path(os.environ.get("XDG_STATE_HOME") or home / ".local/state")
    try:
        install(config, state, apply=args.apply)
    except ValueError as error:
        parser.exit(1, str(error) + "\n")


if __name__ == "__main__":
    main()
