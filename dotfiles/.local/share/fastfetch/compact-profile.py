#!/usr/bin/env python3
"""Build a narrow Fastfetch profile with the original 3D wordmark as a Kitty image.

The photo and normal Fastfetch text remain native. Only the six-row ASCII art is
rendered at a smaller geometric scale, so its double-line depth is never lost.
Requires no image library or external process.
"""
import argparse
import base64
import json
import math
import os
from pathlib import Path
import re
import struct
import zlib

CELL_W, CELL_H = 24, 48
STROKE = 3


def load_jsonc(path):
    return json.loads("\n".join(line for line in path.read_text().splitlines()
                                if not line.lstrip().startswith("//")))


def accent():
    state = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state"))
    config = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    for path in (state / "quickshell/user/generated/terminal/kitty-theme.conf",
                 config / "kitty/current-theme.conf",
                 state / "quickshell/user/generated/terminal/kitty_colors.conf"):
        try:
            match = re.search(r"^\s*color4\s+#([0-9a-fA-F]{6})\b", path.read_text(), re.M)
            if match:
                return bytes.fromhex(match.group(1))
        except OSError:
            pass
    return bytes.fromhex("7db69d")


def geometry(rows, columns, banner_rows, color):
    src_w, src_h = max(map(len, rows)) * CELL_W, len(rows) * CELL_H
    mask = bytearray(src_w * src_h)

    def rect(x0, y0, x1, y1):
        for y in range(max(y0, 0), min(y1, src_h)):
            a, b = y * src_w + max(x0, 0), y * src_w + min(x1, src_w)
            mask[a:b] = b"\xff" * (b - a)

    def h(x0, x1, y):
        rect(x0, y, x1, y + STROKE)

    def v(x, y0, y1):
        rect(x, y0, x + STROKE, y1)

    for i, row in enumerate(rows):
        for j, char in enumerate(row):
            x, y = j * CELL_W, i * CELL_H
            right, bottom = x + CELL_W, y + CELL_H
            xl, xr = x + CELL_W // 2 - 4, x + CELL_W // 2 + 2
            yt, yb = y + CELL_H // 2 - 4, y + CELL_H // 2 + 2
            if char == "█":
                rect(x, y, right, bottom)
            elif char == "═":
                h(x, right, yt); h(x, right, yb)
            elif char == "║":
                v(xl, y, bottom); v(xr, y, bottom)
            elif char == "╗":
                h(x, xr + STROKE, yt); v(xr, yt, bottom)
                h(x, xl + STROKE, yb); v(xl, yb, bottom)
            elif char == "╔":
                h(xl, right, yt); v(xl, yt, bottom)
                h(xr, right, yb); v(xr, yb, bottom)
            elif char == "╝":
                h(x, xr + STROKE, yb); v(xr, y, yb + STROKE)
                h(x, xl + STROKE, yt); v(xl, y, yt + STROKE)
            elif char == "╚":
                h(xl, right, yb); v(xl, y, yb + STROKE)
                h(xr, right, yt); v(xr, y, yt + STROKE)

    # Keep aspect ratio inside the integral raster-cell rectangle: transparent
    # bottom space prevents the terminal from stretching the six-row artwork.
    out_w, out_h = columns * CELL_W, banner_rows * CELL_H
    scaled_h = round(src_h * out_w / src_w)
    data = bytearray()
    for y in range(out_h):
        data.append(0)
        if y >= scaled_h:
            data.extend(b"\0" * (out_w * 4))
            continue
        sy = min(src_h - 1, y * src_h // max(1, scaled_h))
        for x in range(out_w):
            sx = x * src_w // out_w
            data.extend(color + bytes((mask[sy * src_w + sx],)))

    def chunk(tag, payload):
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", zlib.crc32(tag + payload))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", out_w, out_h, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(data, 9)) + chunk(b"IEND", b""))


def graphics(data, columns, rows):
    encoded = base64.b64encode(data).decode("ascii")
    parts = [encoded[i:i+4096] for i in range(0, len(encoded), 4096)]
    result = []
    for i, part in enumerate(parts):
        params = f"a=T,f=100,c={columns},r={rows},C=1,q=2," if i == 0 else ""
        result.append(f"\x1b_G{params}m={int(i < len(parts)-1)};{part}\x1b\\")
    return "".join(result)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--base", type=Path, required=True)
    parser.add_argument("--wordmark", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--columns", type=int, required=True)
    parser.add_argument("--photo-width", type=int, required=True)
    parser.add_argument("--rows", type=int, required=True)
    parser.add_argument("--niri", default=None)
    args = parser.parse_args()
    base = load_jsonc(args.base)
    art = [m["key"] for m in load_jsonc(args.wordmark)["modules"]
           if isinstance(m, dict) and m["type"] == "custom"][:6]
    cols = min(56, args.columns - args.photo_width - 2)
    cols = min(cols, max(1, (args.rows - 13) * 56 // 6))
    if cols < 8:
        raise SystemExit(2)
    banner_rows = max(1, math.ceil(cols * 6 / 56))
    image = graphics(geometry(art, cols, banner_rows, accent()), cols, banner_rows)
    # A custom-format row is emitted at Fastfetch's normal right-of-photo
    # cursor, and the next rows are reserved for the graphic.
    base["modules"] = [{"type": "custom", "format": image}] + ["break"] * (banner_rows - 1) + (["break"] if args.rows >= 20 else []) + base["modules"][2:]
    # Match the wordmark width with a connected, full-height block strip.
    # This retains the existing PC wall motif without changing row count.
    base["modules"][-1]["key"] = "█" * cols
    right_width = args.columns - args.photo_width - 2
    for module in base["modules"]:
        if not isinstance(module, dict):
            continue
        if module["type"] == "packages" and right_width >= 20:
            module["format"] = "{pacman} (pacman)"
        elif module["type"] == "datetime" and right_width >= 24:
            module["format"] = "{year}-{month-pretty}-{day-pretty} ⦿ {hour-pretty}:{minute-pretty}"
            if right_width >= 30:
                module["format"] += " {timezone-name}"
        elif module["type"] == "wm" and args.niri is not None:
            module["format"] = "niri" + (" " + args.niri if args.niri else "")
            if right_width >= 26:
                module["format"] += " ({protocol-name})"
    args.output.write_text(json.dumps(base, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
