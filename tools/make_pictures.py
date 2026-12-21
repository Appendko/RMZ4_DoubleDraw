"""Make the overlay's weapon pictures from the raw captures (tools/capture_weapons.py).

For each weapon in work/capture/TTII/:
- black backdrop -> transparent (no object palette in the capture state uses pure black;
  checked 2026-12-21, docs/findings.md);
- the same window for every weapon (Zero in the same place on every card);
- a still and a looping animation of the action. The still's frame comes from
  data/picture_frames.tsv (chosen by looking at the review sheets); a weapon not listed there
  gets the frame with the most pixels (bombs: in the first 9 frames, before the explosion);
- integer nearest-neighbour scaling only, so pixels stay sharp.
Output: overlay/img/weapons/TTII.png (still) and TTII.webp (animation), plus for checking:
work/capture/stills.png (all stills) and work/capture/review_N.png (per weapon the frames
0, 2, ... 22, the chosen one framed in red).

    python tools/make_pictures.py
"""
import os
import sys

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "work", "capture")
DST = os.path.join(ROOT, "overlay", "img", "weapons")
WINDOW = (100, 84, 204, 150)    # 104 x 66 (chosen 2026-12-21 with overlay/deck.html): all of Zero and
                                # what he holds in front; clipped: the far end of long shots and the
                                # Tang Rod tongue, the back of the Flame Sword arc, saber backswings,
                                # bombs high in their flight (nothing above the saber arcs is used)
SCALE = 3
FRAME_MS = 1000 // 60 * 2       # animation at 30 fps (every second captured frame)
TAIL = 8                        # idle frames kept after the action, before the loop restarts
MIN_FRAMES = 16
HOLD_MS = 700                   # pause on the last frame before the loop starts again
ZERO_BOX = (4, 22, 42, 66)      # Zero standing idle, in window coordinates (x 104-142, y 106-150)
FRAMES_TSV = os.path.join(ROOT, "data", "picture_frames.tsv")        # hand picks
WIKI_TSV = os.path.join(ROOT, "data", "picture_frames_wiki.tsv")     # tools/match_wiki_frames.py
REVIEW = range(0, 24, 2)        # frames shown on the review sheets


def chosen_frames(path=FRAMES_TSV):
    out = {}
    if os.path.exists(path):
        for line in open(path, encoding="utf-8"):
            f = line.rstrip("\n").split("\t")
            if line.startswith("#") or len(f) < 2 or f[0] == "id":
                continue
            out[f[0]] = int(f[1])
    return out


def keyed(path):
    im = Image.open(path).convert("RGB").crop(WINDOW)
    mask = im.convert("L").point(lambda v: 255 if v else 0)
    # convert("L") can map a very dark non-black colour to 0: use the RGB test instead
    px, mp = im.load(), mask.load()
    for y in range(im.height):
        for x in range(im.width):
            mp[x, y] = 0 if px[x, y] == (0, 0, 0) else 255
    out = im.convert("RGBA")
    out.putalpha(mask)
    return out


def opaque(im):
    return im.getchannel("A").histogram()[255]


def make(wid, pick=None):
    d = os.path.join(SRC, wid)
    frames = [keyed(os.path.join(d, f)) for f in sorted(os.listdir(d)) if f.endswith(".png")]
    # the action lasts while something is drawn outside Zero's idle pose (window coordinates);
    # Zero's idle breathing changes his own pixels, so a "frame equals the last one" test fails
    def busy(f):
        a = f.getchannel("A")
        outside = a.copy()
        outside.paste(0, ZERO_BOX)
        return outside.getbbox() is not None
    active = [i for i, f in enumerate(frames) if busy(f)]
    last = max(MIN_FRAMES, (active[-1] if active else 0) + TAIL)
    clip = frames[: min(len(frames), last + 1)]
    # throw weapons (type 5): the bomb in flight, not the later explosion
    search = range(min(len(clip), 9)) if wid.startswith("05") else range(len(clip))
    hero = max(search, key=lambda i: opaque(clip[i]))
    if pick is not None:
        hero = pick
        if hero >= len(clip):
            clip = frames[: hero + 1]
    big = lambda im: im.resize((im.width * SCALE, im.height * SCALE), Image.NEAREST)
    os.makedirs(DST, exist_ok=True)
    big(clip[hero]).save(os.path.join(DST, wid + ".png"), optimize=True)
    anim = [big(f) for f in clip[::2]]
    anim[0].save(os.path.join(DST, wid + ".webp"), save_all=True, append_images=anim[1:],
                 duration=[FRAME_MS] * (len(anim) - 1) + [HOLD_MS], loop=0, lossless=True, disposal=2)
    return clip[hero], len(clip), frames, hero


def main():
    ids = sorted(n for n in os.listdir(SRC) if os.path.isdir(os.path.join(SRC, n)))
    if len(sys.argv) > 1:
        ids = [i for i in ids if i in {a.upper() for a in sys.argv[1:]}]
    # hand picks win; otherwise the frame most like the wiki pictures; otherwise the pixel rule
    picks, origin = {}, {}
    for name, path in (("wiki", WIKI_TSV), ("hand", FRAMES_TSV)):
        for k, v in chosen_frames(path).items():
            picks[k], origin[k] = v, name
    stills, reviews = [], []
    for wid in ids:
        still, n, frames, hero = make(wid, picks.get(wid))
        stills.append((wid, still))
        reviews.append((wid, frames, hero))
        print(wid, "frames", n, "still", hero, "(%s)" % origin.get(wid, "auto"))
    review_sheets(reviews)
    # contact sheet: 9 per row, on grey so transparency shows
    w, h = WINDOW[2] - WINDOW[0], WINDOW[3] - WINDOW[1]
    cols = 9
    rows = (len(stills) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * w, rows * h), (90, 90, 110, 255))
    for k, (wid, im) in enumerate(stills):
        sheet.alpha_composite(im, ((k % cols) * w, (k // cols) * h))
    sheet.save(os.path.join(SRC, "stills.png"))


def review_sheets(reviews, per_sheet=9):
    """Per weapon one row: frames 0, 2, ... 22 at 0.75x, the still framed in red."""
    w, h = (WINDOW[2] - WINDOW[0]) * 3 // 4, (WINDOW[3] - WINDOW[1]) * 3 // 4
    lab = 40
    for n in range(0, len(reviews), per_sheet):
        part = reviews[n:n + per_sheet]
        sheet = Image.new("RGBA", (lab + len(REVIEW) * w, len(part) * (h + 12)), (90, 90, 110, 255))
        d = ImageDraw.Draw(sheet)
        for r, (wid, frames, hero) in enumerate(part):
            y = r * (h + 12)
            d.text((3, y + h // 2), wid, fill="white")
            for c, i in enumerate(REVIEW):
                x = lab + c * w
                if i < len(frames):
                    sheet.alpha_composite(frames[i].resize((w, h), Image.NEAREST), (x, y))
                d.text((x + 2, y + h), str(i), fill="white")
                if i == hero:
                    d.rectangle((x, y, x + w - 1, y + h - 1), outline="red", width=2)
        sheet.save(os.path.join(SRC, "review_%d.png" % (n // per_sheet)))


if __name__ == "__main__":
    main()
