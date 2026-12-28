#!/usr/bin/env python3
"""Deploy the tracked desktop profile without copying personal state."""
import argparse
import filecmp
import json
import os
import re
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


def migrate_hyprland(plan):
    hypr = HOME / ".config/hypr"
    general = hypr / "custom/general.lua"
    entry = hypr / "hyprland.lua"
    legacy = hypr / "hyprland/shellOverrides"
    obsolete = set()

    for path in (general, entry, legacy / "main.lua", legacy / "animations.lua"):
        if any(part.is_symlink() for part in (path, *path.parents) if part != HOME):
            raise SystemExit(f"Refusing to migrate through a symlink: {path}")

    if general.is_file():
        del plan[general]
    custom = general.read_text() if general.is_file() else ""
    existing_entry = entry.read_text() if entry.is_file() else ""
    legacy_require = r"""(?m)^[ \t]*(?:-- Shell overrides --[ \t]*\n)?[ \t]*require\(['"]hyprland[./]shellOverrides[./](main|animations)['"]\)[ \t]*\n?"""
    updated_entry = re.sub(legacy_require, "", existing_entry)
    if 'require("custom.general")' in updated_entry:
        plan[entry] = updated_entry.encode()

    old_options = legacy / "main.lua"
    if old_options.is_file():
        lines = []
        for line in old_options.read_text().splitlines():
            # Recognize the one-line assignments written by the old UI so
            # Options can still update or reset them after migration.
            if re.fullmatch(r"hl\.config\(\{ (?:\w+ = \{ )*\w+ = .+ \}+(?: \})*\)", line):
                keys = re.findall(r"(\w+) = ", line.split('"', 1)[0])
                line += " -- zzz-end4 option: " + ":".join(keys)
            if line not in custom.splitlines():
                lines.append(line)
        if any(line.strip() for line in lines):
            custom = custom.rstrip() + "\n\n" + "\n".join(lines) + "\n"
            plan[general] = custom.encode()
        obsolete.add(old_options)

    old_animations = legacy / "animations.lua"
    if old_animations.is_file():
        if "animations" in re.findall(legacy_require, existing_entry):
            custom = (custom.rstrip() + "\n\n-- zzz-end4 animation preset begin\n"
                      + old_animations.read_text().rstrip() + "\n-- zzz-end4 animation preset end\n")
            plan[general] = custom.encode()
        obsolete.add(old_animations)
    return obsolete


def install(apply, hyprland_only=False):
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
    walls = pictures() / "Wallpapers"
    if hyprland_only:
        hypr = HOME / ".config/hypr"
        targets = {hypr / name for name in ("hyprland.lua", "hyprland/general.lua", "custom/general.lua")}
        plan = {dest: src for dest, src in plan.items() if dest in targets}
    else:
        matugen = HOME / ".config/matugen/config.toml"
        if matugen.with_suffix(".toml.orig").exists():
            plan[matugen.with_suffix(".toml.orig")] = plan[matugen]
        for src in (ROOT / "Wallpapers").iterdir():
            if src.is_file() and not (walls / src.name).exists():
                plan[walls / src.name] = src
        settings = HOME / ".config/illogical-impulse/config.json"
        if not settings.exists():
            plan[settings] = None
    obsolete = migrate_hyprland(plan)
    changed = {}
    for dest, src in plan.items():
        if dest.is_symlink() or any(p.is_symlink() for p in dest.parents if p != HOME):
            raise SystemExit(f"Refusing to overwrite through a symlink: {dest}")
        if dest.exists():
            if not dest.is_file():
                raise SystemExit(f"Expected a file: {dest}")
            if isinstance(src, bytes) and dest.read_bytes() == src:
                continue
            if isinstance(src, Path) and filecmp.cmp(src, dest, shallow=False) and (src.stat().st_mode & 0o111) == (dest.stat().st_mode & 0o111):
                continue
        print("replace" if dest.exists() else "create", dest)
        changed[dest] = src
    for dest in sorted(obsolete):
        print("remove", dest)
    if not apply or not (changed or obsolete):
        print("Nothing to update." if not (changed or obsolete) else "Preview only. Use --apply to install.")
        return
    backups = HOME / ".local/state/zzz-end4/backups"
    backups.mkdir(parents=True, exist_ok=True)
    backup = Path(tempfile.mkdtemp(prefix="desktop-", dir=backups))
    print("Backup:", backup)
    for dest in sorted(changed.keys() | obsolete):
        if dest.exists():
            saved = backup / dest.relative_to(HOME)
            saved.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(dest, saved)
    # Switch the entry point after its includes are ready.
    for dest in sorted(changed, key=lambda path: path.name == "hyprland.lua"):
        src = changed[dest]
        dest.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
            candidate = Path(tmp) / dest.name
            if isinstance(src, bytes):
                candidate.write_bytes(src)
                if dest.exists():
                    shutil.copymode(dest, candidate)
            elif src:
                shutil.copy(src, candidate)
            else:
                candidate.write_text(json.dumps({"background": {"wallpaperPath": str(walls / "laying.png")}}, indent=2) + "\n")
            candidate.replace(dest)
    for dest in sorted(obsolete):
        dest.unlink()
    if obsolete:
        legacy = next(iter(obsolete)).parent
        if not any(legacy.iterdir()):
            legacy.rmdir()
    print("Desktop profile installed. Log out and back in to start it.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="back up existing files and install")
    parser.add_argument("--hyprland-only", action="store_true", help="deploy only the Hyprland files involved in migrating shellOverrides")
    if os.getuid() == 0:
        parser.error("Run as the desktop user without sudo.")
    args = parser.parse_args()
    install(args.apply, args.hyprland_only)
