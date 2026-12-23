"""Paints the big page characters of the menu with a dry brush.

    python tools/ui_art/kanji.py FONT.ttf OUT_DIR

The font is Yuji Boku (SIL Open Font License, github.com/google/fonts/tree/main/ofl/yujiboku).
Writes HollowUiKanji.png: four columns of 256 x 512, two characters each, white on nothing.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

WORDS = ["状態", "爪牙", "操作", "設定"]  # status, claw and fang, controls, settings
FONT, OUT = sys.argv[1], sys.argv[2]
rng = np.random.default_rng(3)


def grain(h, w, y, x):
    g = Image.fromarray(rng.random((y, x), dtype=np.float32))
    return np.asarray(g.resize((w, h), Image.BICUBIC))


sheet = Image.new("L", (2048, 1024), 0)
draw = ImageDraw.Draw(sheet)
font = ImageFont.truetype(FONT, 470)
for i, word in enumerate(WORDS):
    for j, char in enumerate(word):
        draw.text((i * 512 + 256, j * 500 + 262), char, font=font, fill=255, anchor="mm")
ink = np.asarray(sheet, np.float32) / 255
soft = np.asarray(sheet.filter(ImageFilter.GaussianBlur(9)), np.float32) / 255
h, w = ink.shape
dry = grain(h, w, 420, 40)  # bristle lines run along the stroke's main direction
patch = grain(h, w, 9, 18)
gone = np.clip((patch - 0.52) * 4, 0, 1) * np.clip((dry - 0.45) * 6, 0, 1)
alpha = ink * (1 - 0.85 * gone) * np.clip(0.55 + soft, 0, 1)
a = Image.fromarray((np.clip(alpha, 0, 1) * 255).astype(np.uint8)).resize((1024, 512), Image.LANCZOS)
Image.merge("RGBA", [Image.new("L", a.size, 255)] * 3 + [a]).save(os.path.join(OUT, "HollowUiKanji.png"))
