"""docs/media/traits_<lang>.webp: the same weapon with each trait, side by side.

    python tools/make_trait_clip.py <folder with normal_00.png, heavy_00.png ...>

The frames are BizHawk screenshots (240x160), one every 3 game frames: Beam Shot at the same
enemy, started from the same savestate.
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CROP, FIRST, LAST = (60, 60, 240, 150), 13, 59
# order, badge colors and names as in overlay/z4_common.js
CELLS = [("normal", "#aab4c8", "No trait", "特性なし", "無特性"),
         ("heavy", "#c48bff", "Heavy", "ヘビー", "重型"),
         ("swift", "#5cf07f", "Swift", "高速", "高速"),
         ("rapid", "#ffffff", "Rapid", "連射", "連射"),
         ("wild", "#ff86cf", "Wild", "乱射", "亂射"),
         ("fire", "#ff7a4d", "Fire", "炎属性", "火屬性"),
         ("ice", "#7fd4ff", "Ice", "氷属性", "冰屬性"),
         ("thunder", "#ffe23d", "Thunder", "雷属性", "雷屬性")]
FONTS = {"en": "segoeuib.ttf", "ja": "YuGothB.ttc", "zh": "msjhbd.ttc"}


def main(src):
    w, h = (CROP[2] - CROP[0]) * 2, (CROP[3] - CROP[1]) * 2
    for col, lang in enumerate(("en", "ja", "zh"), 2):
        font = ImageFont.truetype(os.path.join(r"C:\Windows\Fonts", FONTS[lang]), 18)
        frames = []
        for f in range(FIRST, LAST + 1):
            im = Image.new("RGB", (w * 2 + 6, h * 4 + 18), "#1a2136")
            d = ImageDraw.Draw(im)
            for k, cell in enumerate(CELLS):
                x, y = k % 2 * (w + 6), k // 2 * (h + 6)
                shot = Image.open(os.path.join(src, "%s_%02d.png" % (cell[0], f))).convert("RGB")
                im.paste(shot.crop(CROP).resize((w, h), Image.NEAREST), (x, y))
                tw = d.textlength(cell[col], font=font)
                d.rounded_rectangle((x + 8, y + 8, x + 28 + tw, y + 36), 14, fill=cell[1])
                d.text((x + 18, y + 22), cell[col], font=font, fill="#1a2136", anchor="lm")
            frames.append(im)
        out = os.path.join(ROOT, "docs", "media", "traits_%s.webp" % lang)
        frames[0].save(out, save_all=True, append_images=frames[1:], duration=[50] * (len(frames) - 1) + [500],
                       loop=0, lossless=True, quality=80, method=4)
        print(out, frames[0].size, len(frames), "frames", os.path.getsize(out) // 1024, "KiB")
        frames[14].save(os.path.join(ROOT, "work", "attr", "clip", "check_%s.png" % lang))


if __name__ == "__main__":
    main(sys.argv[1])
