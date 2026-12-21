"""Element icons (fire, ice, thunder) for the overlay -> overlay/img/elements/{name}.png (16x16).

Rockman Zero 4 has no element icons of its own (no element chips), so the icons are the
element body chips of Rockman Zero 3 (J), cut from its equipment menu (pause menu, chip list
of ボディ). Captured 2026-12-22 in mGBA from the user's savestates: state 1 has the menu
cursor on thunder, state 2 on ice, state 3 on fire. The cursor draws green marks on the
borders of the cells next to the selected one, so thunder and fire are cut from state 1 and
ice from state 2 (the selected cell itself is drawn clean).

Source: data/element_chips_z3.png, the three 16x16 cells side by side (thunder, ice, fire),
each with its frame and dark background as in the game.

    python tools/make_element_icons.py                     # icons from data/element_chips_z3.png
    python tools/make_element_icons.py --capture A.png B.png
        # first remake data/element_chips_z3.png from two native 240x160 menu screenshots:
        # A = cursor on thunder (thunder and fire are cut from it), B = cursor on ice (ice)
"""
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "overlay", "img", "elements")
STRIP = os.path.join(ROOT, "data", "element_chips_z3.png")

NAMES = ("thunder", "ice", "fire")
# top-left corner of each 16x16 cell (frame included) on the 240x160 menu screen, bottom row
# of the chip list, and the screenshot to take it from (0 = A, 1 = B)
CELLS = {"thunder": ((124, 96), 0), "ice": ((140, 96), 1), "fire": ((156, 96), 0)}
SIZE = 16


def capture(paths):
    shots = [Image.open(p).convert("RGB") for p in paths]
    for s in shots:
        assert s.size == (240, 160), "need native 240x160 screenshots"
    strip = Image.new("RGB", (SIZE * len(NAMES), SIZE))
    for i, name in enumerate(NAMES):
        (x, y), k = CELLS[name]
        strip.paste(shots[k].crop((x, y, x + SIZE, y + SIZE)), (i * SIZE, 0))
    strip.save(STRIP)
    print("source ->", os.path.relpath(STRIP, ROOT))


def main(argv):
    if argv and argv[0] == "--capture":
        capture(argv[1:3])
    strip = Image.open(STRIP).convert("RGBA")
    os.makedirs(OUT, exist_ok=True)
    for i, name in enumerate(NAMES):
        strip.crop((i * SIZE, 0, (i + 1) * SIZE, SIZE)).save(os.path.join(OUT, name + ".png"))
    print("icons ->", os.path.relpath(OUT, ROOT))


if __name__ == "__main__":
    main(sys.argv[1:])
