#!/usr/bin/env python3
"""Deploy the tracked desktop profile without copying personal state."""
import argparse
import filecmp
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
HOME = Path.home()


def pictures():
    if shutil.which("xdg-user-dir"):
        path = subprocess.run(["xdg-user-dir", "PICTURES"], capture_output=True, text=True).stdout.strip()
        if path and Path(path).is_absolute() and Path(path) != HOME:
            return Path(path)
    return HOME / "Pictures"


def install(apply):
    profile = ROOT / "dotfiles"
    # Never deploy editor backups, untracked files or local shell history.
    files = subprocess.check_output(["git", "-C", str(ROOT), "ls-files", "-z", "dotfiles"]).decode().split("\0")
    plan = {}
    for name in filter(None, files):
        src = ROOT / name
        if not src.is_file() or src.is_symlink():
            raise SystemExit(f"Invalid source: {src}")
        dest = HOME / src.relative_to(profile)
        # Application entry points and their includes use the native .conf names.
        if dest.suffix == ".in":
            dest = dest.with_suffix(".conf")
        if dest.name == "__restore_video_wallpaper.sh" and dest.exists():
            continue
        plan[dest] = src
    if not plan:
        raise SystemExit("Install from a git clone of zzz-end4.")
    matugen = HOME / ".config/matugen/config.toml"
    if matugen.with_suffix(".toml.orig").exists():
        plan[matugen.with_suffix(".toml.orig")] = plan[matugen]
    walls = pictures() / "Wallpapers"
    for src in (ROOT / "Wallpapers").iterdir():
        if src.is_file() and not (walls / src.name).exists():
            plan[walls / src.name] = src
    settings = HOME / ".config/illogical-impulse/config.json"
    if not settings.exists():
        plan[settings] = None
    changed = {}
    for dest, src in plan.items():
        if dest.is_symlink() or any(p.is_symlink() for p in dest.parents if p != HOME):
            raise SystemExit(f"Refusing to overwrite through a symlink: {dest}")
        if dest.exists():
            if not dest.is_file():
                raise SystemExit(f"Expected a file: {dest}")
            if src and filecmp.cmp(src, dest, shallow=False) and (src.stat().st_mode & 0o111) == (dest.stat().st_mode & 0o111):
                continue
        print("replace" if dest.exists() else "create", dest)
        changed[dest] = src
    if not apply or not changed:
        print("Nothing to update." if not changed else "Preview only. Use --apply to install.")
        return
    backups = HOME / ".local/state/zzz-end4/backups"
    backups.mkdir(parents=True, exist_ok=True)
    backup = Path(tempfile.mkdtemp(prefix="desktop-", dir=backups))
    print("Backup:", backup)
    for dest in changed:
        if dest.exists():
            saved = backup / dest.relative_to(HOME)
            saved.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(dest, saved)
    for dest, src in changed.items():
        dest.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
            candidate = Path(tmp) / dest.name
            if src:
                shutil.copy(src, candidate)
            else:
                candidate.write_text(json.dumps({"background": {"wallpaperPath": str(walls / "laying.png")}}, indent=2) + "\n")
            candidate.replace(dest)
    print("Desktop profile installed. Log out and back in to start it.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="back up existing files and install")
    if os.getuid() == 0:
        parser.error("Run as the desktop user without sudo.")
    install(parser.parse_args().apply)
