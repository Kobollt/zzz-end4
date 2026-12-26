"""Look up application icons missing from the active Qt theme."""
import json
import os
import sys
from pathlib import Path

roots = [Path(os.getenv("XDG_DATA_HOME", Path.home() / ".local/share"))]
roots.extend(Path(p) for p in os.getenv("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":") if p)
folders = [root / "icons" / theme / size / "apps"
           for root in roots for theme in ("Papirus", "hicolor")
           for size in ("scalable", "64x64", "128x128", "256x256", "48x48", "512x512", "32x32")]
folders.extend(root / "pixmaps" for root in roots)
folders = [folder for folder in folders if folder.is_dir()]
icons = {}
for name in set(sys.argv[1:]):
    if "/" in name or not name:
        continue
    for folder in folders:
        path = next((p for ext in (".svg", ".png", ".xpm")
                     if (p := folder / (name + ext)).is_file()), None)
        if path:
            icons[name] = path.as_uri()
            break
print(json.dumps(icons))
