#!/usr/bin/env python3
"""Build a deterministic, unsigned ZIP containing runtime files only."""
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
import json
root = Path(__file__).resolve().parent
src = root / "extension"
version = json.loads((src / "manifest.json").read_bytes())["version"]
out = root / f"tab-sleep-{version}-unsigned.zip"
allowed = {"manifest.json", "icon.svg", "core.js", "background.js", "options.html",
           "options.css", "options.js", "_locales/en/messages.json", "_locales/ru/messages.json"}
files = {
    x.relative_to(src).as_posix(): x for x in src.rglob("*")
    if x.is_file()
}
assert set(files) == allowed, f"Unexpected source files: {set(files) ^ allowed}"
with ZipFile(out, "w", compression=ZIP_DEFLATED, compresslevel=9) as archive:
    for name in sorted(files):
        entry = ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
        entry.compress_type = ZIP_DEFLATED
        entry.external_attr = 0o644 << 16
        archive.writestr(entry, files[name].read_bytes())
print(out)
