"""Draw the element icons (fire, ice, thunder) as 16x16 pixel art -> overlay/img/elements/.

Drawn for this project as placeholders (Rockman Zero 4 has no element icons of its own: no
element chips). The user may capture the element icons of an earlier Zero game later: replace
overlay/img/elements/{fire,ice,thunder}.png (any size; the pages scale them pixelated).
Edit the grids below and rerun:  python tools/make_element_icons.py
"""
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "overlay", "img", "elements")

PALETTE = {
    ".": None,
    "K": (24, 16, 32),      # outline
    "R": (216, 40, 24),     # fire
    "O": (248, 128, 24),
    "Y": (248, 224, 64),
    "W": (255, 255, 240),
    "D": (40, 88, 200),     # ice
    "C": (96, 200, 248),
    "L": (200, 240, 255),
    "T": (248, 200, 0),     # thunder
    "U": (255, 248, 160),
    "N": (176, 120, 0),
}

ICONS = {
    "fire": [
        "................",
        "......K.........",
        ".....KRK........",
        ".....KRK...K....",
        "....KROK..KRK...",
        "....KROOK.KRK...",
        "...KROOOKKROK...",
        "...KROYOORROK...",
        "..KROOYYOOROK...",
        "..KROYYWYOOROK..",
        "..KROYWWWYOROK..",
        "..KROYWWWYOOK...",
        "...KROYWYOOK....",
        "....KROOOORK....",
        ".....KKKKKK.....",
        "................",
    ],
    "ice": [
        ".......KK.......",
        "......KLLK......",
        "...KK.KCCK.KK...",
        "..KLCK.KCK.KCLK.",
        "...KCCKKCKKCCK..",
        "....KDCCLCCDK...",
        ".KKKKKDCLCDKKKKK",
        "KLCCCCLLWLLCCCCL",
        ".KKKKKDCLCDKKKKK",
        "....KDCCLCCDK...",
        "...KCCKKCKKCCK..",
        "..KLCK.KCK.KCLK.",
        "...KK.KCCK.KK...",
        "......KLLK......",
        ".......KK.......",
        "................",
    ],
    "thunder": [
        ".........KKKKK..",
        "........KUTTNK..",
        ".......KUTTNK...",
        "......KUTTNK....",
        ".....KUTTNK.....",
        "....KUTTTKKKKK..",
        "...KUUUUTTTTNK..",
        "...KKKKKUTTNK...",
        ".......KUTNK....",
        "......KUTNK.....",
        ".....KUTNK......",
        "....KUTNK.......",
        "...KUTNK........",
        "...KTNK.........",
        "...KKK..........",
        "................",
    ],
}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, rows in ICONS.items():
        assert len(rows) == 16 and all(len(r) == 16 for r in rows), name
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        for y, row in enumerate(rows):
            for x, ch in enumerate(row):
                c = PALETTE[ch]
                if c:
                    im.putpixel((x, y), c + (255,))
        im.save(os.path.join(OUT, name + ".png"))
    print("icons ->", os.path.relpath(OUT, ROOT))


if __name__ == "__main__":
    main()
