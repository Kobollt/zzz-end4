"""List existing user folders and local volumes for the Storage panel."""
import json
import os
import shutil
import subprocess
from pathlib import Path

home = Path.home()
entries = []


def add(path, title, icon, volume=False):
    if not path.is_dir() or any(p["path"] == str(path) for p in entries):
        return
    entry = dict(path=str(path), title=title, icon=icon)
    if volume:
        try:
            usage = shutil.disk_usage(path)
        except OSError:
            return
        entry.update(free=usage.free, total=usage.total, used=usage.used)
    entries.append(entry)


add(home, "Home", "home")
for title, icon in [("Downloads", "download"), ("Documents", "description"),
                    ("Pictures", "image"), ("Music", "music_note"), ("Videos", "movie")]:
    path = home / title
    if shutil.which("xdg-user-dir"):
        key = "DOWNLOAD" if title == "Downloads" else title.upper()
        result = subprocess.run(["xdg-user-dir", key], capture_output=True, text=True)
        if result.returncode == 0 and result.stdout.startswith("/"):
            path = Path(result.stdout.rstrip("\n"))
    add(path, title, icon)

add(Path("/"), "System", "hard_drive", True)
with open("/proc/self/mounts") as mounts:
    for line in mounts:
        device, target, *_ = line.split()
        if device.startswith("/dev/") and (target == "/home" or
                target.startswith(("/run/media/", "/media/", "/mnt/"))):
            path = Path(target.replace(r"\040", " ").replace(r"\134", "\\"))
            add(path, path.name, "hard_drive", True)
print(json.dumps(entries))
