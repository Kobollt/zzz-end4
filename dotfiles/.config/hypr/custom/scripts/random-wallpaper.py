#!/usr/bin/env python3
"""Super+W: choose an image locally and use the active Quickshell switcher."""
from __future__ import annotations

import argparse
import fcntl
import json
import os
from pathlib import Path
import random
import stat
import subprocess
import sys
from urllib.parse import unquote, urlsplit

EXTENSIONS = frozenset({".jpg", ".jpeg", ".png", ".webp", ".avif", ".bmp", ".svg", ".gif"})
MAX_ENTRIES = 20000
MAX_DEPTH = 8


def local_path(value: object, home: Path) -> Path | None:
    if not isinstance(value, str) or not value.strip() or "\0" in value:
        return None
    value = value.strip()
    if value.startswith("file:"):
        url = urlsplit(value)
        if url.scheme != "file" or url.netloc not in ("", "localhost") or url.query or url.fragment:
            return None
        value = unquote(url.path)
    if value == "~":
        return home
    if value.startswith("~/"):
        return home / value[2:]
    path = Path(value)
    return path if path.is_absolute() else None


def candidates(root: Path) -> list[Path]:
    """Bounded, local walk; never follow child symlinks or hidden folders."""
    try:
        root = root.resolve(strict=True)
        if not root.is_dir():
            return []
    except (OSError, RuntimeError, ValueError):
        return []
    result = []
    visited = 0
    pending = [(root, 0)]
    while pending and visited < MAX_ENTRIES:
        folder, depth = pending.pop()
        try:
            with os.scandir(folder) as entries:
                for entry in entries:
                    visited += 1
                    if visited > MAX_ENTRIES:
                        break
                    if entry.name.startswith(".") or entry.is_symlink():
                        continue
                    try:
                        if depth < MAX_DEPTH and entry.is_dir(follow_symlinks=False):
                            pending.append((Path(entry.path), depth + 1))
                        elif (Path(entry.name).suffix.casefold() in EXTENSIONS
                              and entry.is_file(follow_symlinks=False)
                              and entry.stat(follow_symlinks=False).st_size > 0
                              and os.access(entry.path, os.R_OK)):
                            result.append(Path(entry.path))
                    except OSError:
                        continue
        except OSError:
            continue
    return result


def choose(config: dict, home: Path, rng: random.Random | None = None) -> Path | None:
    selector = config.get("wallpaperSelector", {})
    background = config.get("background", {})
    if not isinstance(selector, dict):
        selector = {}
    if not isinstance(background, dict):
        background = {}
    custom = local_path(selector.get("userPath"), home)
    current = local_path(background.get("wallpaperPath"), home)
    if current is not None:
        try:
            current = current.resolve()
        except (OSError, RuntimeError, ValueError):
            current = None
    roots = [custom, home / "Wallpapers", home / "Pictures" / "Wallpapers"]
    seen = set()
    for idx, folder in enumerate(roots):
        if folder is None:
            continue
        try:
            folder = folder.resolve(strict=True)
        except (OSError, RuntimeError, ValueError):
            continue
        if folder in seen:
            continue
        seen.add(folder)
        files = candidates(folder)
        if files:
            pool = [p for p in files if p != current]
            if pool:
                return (rng or random.SystemRandom()).choice(pool)
            # Do not silently leave a deliberately configured custom folder.
            # For the two fallback roots, still try the other default.
            if idx == 0:
                return None
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dry-run", action="store_true", help="print selection; never apply")
    args = parser.parse_args()
    home = Path.home()
    config_dir = Path(os.environ.get("XDG_CONFIG_HOME") or home / ".config")
    config_path = config_dir / "illogical-impulse" / "config.json"
    try:
        config = json.loads(config_path.read_text(encoding="utf-8"))
        if not isinstance(config, dict):
            raise ValueError("config must be an object")
    except (OSError, ValueError):
        print("Random wallpaper: cannot read shell settings", file=sys.stderr)
        return 1
    if args.dry_run:
        image = choose(config, home)
        if image is not None:
            print(image)
        return 0
    # A previous switch can still be generating theme colours. Serialise
    # hotkey presses so separate switchers never race over config.json.
    runtime = Path(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}")
    try:
        fd = os.open(runtime / "zzz-random-wallpaper.lock",
                     os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
        with os.fdopen(fd, "w") as lock:
            metadata = os.fstat(lock.fileno())
            if not stat.S_ISREG(metadata.st_mode) or metadata.st_uid != os.getuid():
                return 1
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                return 0
            # Reread after acquiring the lock for immediate-repeat exclusion.
            config = json.loads(config_path.read_text(encoding="utf-8"))
            if not isinstance(config, dict):
                raise ValueError("config must be an object")
            image = choose(config, home)
            if image is None:
                return 0
            switcher = config_dir / "quickshell" / "zzz-end4" / "scripts" / "colors" / "switchwall.sh"
            if not switcher.is_file() or not os.access(switcher, os.X_OK):
                raise OSError("active switcher unavailable")
            return subprocess.run([str(switcher), "--image", str(image)], check=False).returncode
    except (OSError, ValueError, TypeError):
        print("Random wallpaper: switch could not be completed", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
