#!/usr/bin/env python3
"""Deploy the tracked desktop profile without copying personal state."""
import argparse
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

    if not any(path.exists() or path.is_symlink() for path in (legacy / "main.lua", legacy / "animations.lua")):
        return obsolete

    for path in (general, entry, legacy / "main.lua", legacy / "animations.lua"):
        if any(part.is_symlink() for part in (path, *path.parents) if part != HOME):
            raise SystemExit(f"Refusing to migrate through a symlink: {path}")

    custom = general.read_bytes().decode() if general.is_file() else ""
    existing_entry = entry.read_bytes().decode() if entry.is_file() else ""
    legacy_require = re.compile(
        r"""(?m)^[ \t]*(?:-- Shell overrides --[ \t]*\r?\n)?[ \t]*require[ \t]*\([ \t]*['"]"""
        r"""hyprland[./]shellOverrides[./](main|animations)['"][ \t]*\)[ \t]*;?[ \t]*(?:--[^\r\n]*)?(?:\r?\n|$)"""
    )
    loaded_modules = legacy_require.findall(existing_entry)
    if loaded_modules:
        if re.search(r"""(?m)^[ \t]*require[ \t]*\([ \t]*['"]custom[./]general['"]""", existing_entry):
            updated_entry = legacy_require.sub("", existing_entry)
        else:
            updated_entry = legacy_require.sub('require("custom.general")\n', existing_entry, count=1)
            updated_entry = legacy_require.sub("", updated_entry)
        plan[entry] = updated_entry.encode()
    elif entry.is_file():
        # A custom entry point may load these modules indirectly. Preserve
        # files whose migration cannot be verified from the known imports.
        return obsolete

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
        if "animations" in loaded_modules:
            custom = (custom.rstrip() + "\n\n-- zzz-end4 animation preset begin\n"
                      + old_animations.read_text().rstrip() + "\n-- zzz-end4 animation preset end\n")
            plan[general] = custom.encode()
        obsolete.add(old_animations)
    return obsolete


def install(apply, hyprland_only=False, niri_only=False):
    profile = ROOT / "dotfiles"
    # Never deploy editor backups, untracked files or local shell history.
    files = subprocess.check_output(["git", "-C", str(ROOT), "ls-files", "-z", "dotfiles"]).decode().split("\0")
    plan = {}
    config_home = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
    if not config_home.is_absolute():
        config_home = HOME / ".config"
    for name in filter(None, files):
        src = ROOT / name
        if not src.is_file() or src.is_symlink():
            raise SystemExit(f"Invalid source: {src}")
        relative = src.relative_to(profile)
        is_niri = relative.parts[:2] == (".config", "niri")
        # Niri is an explicit alternative profile, never installed by the
        # standard Hyprland bootstrap (nor vice versa).
        if is_niri != niri_only:
            continue
        dest = config_home.joinpath(*relative.parts[1:]) if is_niri else HOME / relative
        # Application entry points and their includes use the native .conf names.
        if dest.suffix == ".in":
            dest = dest.with_suffix(".conf")
        plan[dest] = src
    if not plan:
        raise SystemExit("Install from a git clone of zzz-end4.")
    walls = None if niri_only else pictures() / "Wallpapers"
    if niri_only:
        # Only tracked starter files. No settings/autostart migration and no
        # touching Hyprland, the active compositor or existing Niri config.
        pass
    elif hyprland_only:
        hypr = HOME / ".config/hypr"
        targets = {hypr / name for name in ("hyprland.lua", "hyprland/general.lua", "custom/general.lua")}
        plan = {dest: src for dest, src in plan.items() if dest in targets}
    else:
        for src in (ROOT / "Wallpapers").iterdir():
            if src.is_file() and not (walls / src.name).exists():
                plan[walls / src.name] = src
        settings = HOME / ".config/illogical-impulse/config.json"
        if not settings.exists():
            plan[settings] = None
    obsolete = set() if niri_only else migrate_hyprland(plan)
    changed = {}
    for dest, src in plan.items():
        if dest.is_symlink() or any(p.is_symlink() for p in dest.parents if p != HOME):
            continue
        if dest.exists():
            if not isinstance(src, bytes):
                continue
            if dest.read_bytes() == src:
                continue
        print("replace" if dest.exists() else "create", dest)
        changed[dest] = src
    for dest in sorted(obsolete):
        print("remove", dest)
    if not apply or not (changed or obsolete):
        print("Nothing to update." if not (changed or obsolete) else "Preview only. Use --apply to install.")
        return
    replaced = {dest for dest, src in changed.items() if isinstance(src, bytes) and dest.exists()}
    if replaced or obsolete:
        backups = HOME / ".local/state/zzz-end4/backups"
        backups.mkdir(parents=True, exist_ok=True)
        backup = Path(tempfile.mkdtemp(prefix="desktop-", dir=backups))
        print("Backup:", backup)
        for dest in sorted(replaced | obsolete):
            saved = backup / dest.relative_to(HOME)
            saved.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(dest, saved)
    # Switch the entry point after its includes are ready.
    for dest in sorted(changed, key=lambda path: path.name in ("hyprland.lua", "config.kdl")):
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
            if dest in replaced:
                candidate.replace(dest)
            else:
                try:
                    os.link(candidate, dest)
                except FileExistsError:
                    if isinstance(src, bytes):
                        raise SystemExit(f"Config appeared during migration: {dest}")
    for dest in sorted(obsolete):
        dest.unlink()
    if obsolete:
        legacy = next(iter(obsolete)).parent
        if not any(legacy.iterdir()):
            legacy.rmdir()
    print("Desktop profile installed. Log out and back in to start it.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="install missing files and apply migrations with backups")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--hyprland-only", action="store_true", help="deploy only the Hyprland files involved in migrating shellOverrides")
    mode.add_argument("--niri-only", action="store_true", help="install only the clean Niri starter and local include templates; preserve all existing files")
    if os.getuid() == 0:
        parser.error("Run as the desktop user without sudo.")
    args = parser.parse_args()
    install(args.apply, args.hyprland_only, args.niri_only)
