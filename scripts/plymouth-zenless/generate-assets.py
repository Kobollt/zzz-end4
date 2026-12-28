#!/usr/bin/env python3
"""Regenerate original graphic assets using the shell's installed fonts.

Development only; no Python, font downloads or CJK font is required at boot.
"""
from pathlib import Path
import subprocess
from PIL import Image, ImageDraw, ImageFont

DEST = Path(__file__).parent / "theme"


def font(face: str, size: int) -> ImageFont.FreeTypeFont:
    path, index = subprocess.check_output(
        ["fc-match", "-f", "%{file}\n%{index}", face], text=True
    ).splitlines()
    return ImageFont.truetype(path, size, index=int(index))


# Original geometric art, not copied from copyrighted game art or intro video.
im = Image.new("RGB", (1280, 720), (11, 18, 22))
d = ImageDraw.Draw(im)
for i in range(-720, 1280, 130):
    d.line((i, 720, i + 720, 0), fill=(14, 23, 27), width=1)
d.rectangle((0, 0, 1280, 8), fill=(130, 231, 201))
d.rectangle((0, 712, 1280, 719), fill=(12, 20, 24))
d.polygon([(0, 0), (152, 0), (120, 33), (0, 33)], fill=(130, 231, 201))
d.polygon([(1280, 660), (1280, 712), (1130, 712), (1182, 660)], fill=(246, 131, 82))
d.polygon([(1280, 626), (1280, 651), (1204, 651), (1230, 626)], fill=(70, 112, 106))
for x in (565, 612, 659):
    d.polygon([(x, 200), (x + 34, 200), (x + 10, 230), (x - 24, 230)], fill=(130, 231, 201))
im.save(DEST / "setup.png", optimize=True)

im = Image.new("RGBA", (1100, 150))
ImageDraw.Draw(im).text((550, 72), "ZENLESS ZONE ZERO", font=font("Inter Display:style=Black", 88), fill=(240, 235, 216, 255), anchor="mm")
im.save(DEST / "brand.png", optimize=True)
im = Image.new("RGBA", (420, 58))
ImageDraw.Draw(im).text((210, 28), "シェル・ゼンレス", font=font("Noto Sans CJK JP:style=Bold", 36), fill=(184, 230, 202, 255), anchor="mm")
im.save(DEST / "caption.png", optimize=True)

# 2x panel and 4x bullet assets keep outlines clean at Retina resolution.
im = Image.new("RGBA", (1200, 424))
d = ImageDraw.Draw(im)
d.rounded_rectangle((2, 2, 1197, 421), radius=36, fill=(9, 17, 19, 244), outline=(82, 139, 133, 255), width=4)
d.rounded_rectangle((60, 188, 1140, 290), radius=18, fill=(3, 8, 11, 255), outline=(105, 155, 146, 255), width=4)
d.line((64, 316, 1136, 316), fill=(43, 67, 66, 255), width=2)
im.save(DEST / "panel.png", optimize=True)
im = Image.new("RGBA", (48, 48))
ImageDraw.Draw(im).ellipse((8, 8, 39, 39), fill=(185, 247, 218, 255))
im.save(DEST / "bullet.png", optimize=True)
