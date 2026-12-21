"""Find, for every weapon, the capture frame that looks most like the wiki's picture.

MMKB (Zero Knuckle page) and Ainamk Wiki (シージングウエポン page) each show one game frame
per weapon. Their images are only used here to choose frames; they are not shipped
(they live in work/wiki/, outside git). The result, data/picture_frames_wiki.tsv, holds
only frame numbers and scores; tools/make_pictures.py uses it as the default still when
data/picture_frames.tsv does not name a frame.

Method, per weapon and per wiki image:
- wiki image: white background -> transparent; capture frame: black -> transparent;
- for each capture frame, find the offset where the two silhouettes overlap most
  (FFT cross-correlation), then score the colours around that offset:
  score = pixels with matching colour / pixels opaque in either (inside the wiki box);
  each picture is tried as is and mirrored (MMKB shows Zero facing left);
- the best frame per source; the default is the frame with the best combined score.

    python tools/match_wiki_frames.py            # match, then the comparison sheets
    python tools/match_wiki_frames.py --sheets   # only the sheets (work/wiki/frames_N.png)
"""
import glob
import os
import re

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CAP = os.path.join(ROOT, "work", "capture")
WIKI = os.path.join(ROOT, "work", "wiki")
OUT = os.path.join(ROOT, "data", "picture_frames_wiki.tsv")
TOL = 60          # colour difference (sum over R, G, B) still counted as the same colour

# Ainamk file names that do not follow the English name
AINAMK = {"0306": "aimshot", "030A": "blazebuster", "030F": "reflaser", "0312": "lightbulb",
          "050C": "minicrabaanr", "050D": "minicrabaanb", "0601": "elecrod", "0602": "tonguerod",
          "0604": "elecnail", "0605": "magnepunchn", "0606": "magnepunchs", "0609": "elecarm"}


def names():
    out = {}
    for line in open(os.path.join(ROOT, "data", "weapons.tsv"), encoding="utf-8"):
        f = line.rstrip("\n").split("\t")
        if line.startswith("#") or f[0] == "id":
            continue
        out[f[0]] = f[1]
    return out


def wiki_files(wid, en):
    key = re.sub(r"[^A-Za-z0-9]", "", en)
    mm = os.path.join(WIKI, "mmkb", key + ".png")
    ai = os.path.join(WIKI, "ainamk", "Seize%sgbadot.png" % AINAMK.get(wid, key.lower()))
    return {"mmkb": mm, "ainamk": ai}


def load_wiki(path):
    a = np.asarray(Image.open(path).convert("RGB"), dtype=np.int32)
    mask = (a.sum(axis=2) < 3 * 245)
    ys, xs = np.nonzero(mask)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    return a[y0:y1, x0:x1], mask[y0:y1, x0:x1]


def load_frame(path):
    a = np.asarray(Image.open(path).convert("RGB"), dtype=np.int32)
    return a, a.sum(axis=2) > 0


def best_offset(fmask, tmask):
    """Offset (y, x) of the template's top-left in the frame with the most overlap."""
    H, W = fmask.shape
    h, w = tmask.shape
    F = np.fft.rfft2(fmask.astype(np.float64), s=(H + h, W + w))
    T = np.fft.rfft2(tmask[::-1, ::-1].astype(np.float64), s=(H + h, W + w))
    c = np.fft.irfft2(F * T, s=(H + h, W + w))
    # c[y + h - 1, x + w - 1] = overlap with the template placed at (y, x)
    c = c[h - 1:H, w - 1:W]
    y, x = np.unravel_index(np.argmax(c), c.shape)
    return int(y), int(x)


def score_at(frame, fmask, tmp, tmask, y, x):
    H, W = fmask.shape
    h, w = tmask.shape
    if y < 0 or x < 0 or y + h > H or x + w > W:
        return 0.0
    fa, fm = frame[y:y + h, x:x + w], fmask[y:y + h, x:x + w]
    both = fm & tmask
    same = both & (np.abs(fa - tmp).sum(axis=2) <= TOL)
    union = (fm | tmask).sum()
    return float(same.sum()) / union if union else 0.0


def match(frame, fmask, tmp, tmask):
    best = 0.0
    # MMKB's pictures show Zero facing left: try the picture both ways
    for t, m in ((tmp, tmask), (tmp[:, ::-1], tmask[:, ::-1])):
        y, x = best_offset(fmask, m)
        best = max(best, max(score_at(frame, fmask, t, m, y + dy, x + dx)
                             for dy in range(-2, 3) for dx in range(-2, 3)))
    return best


def main():
    rows = []
    for wid, en in names().items():
        frames = sorted(glob.glob(os.path.join(CAP, wid, "f*.png")))
        if not frames:
            print(wid, "no capture")
            continue
        caps = [load_frame(p) for p in frames]
        scores = {}
        for src, path in wiki_files(wid, en).items():
            if not os.path.exists(path):
                print(wid, "missing", path)
                continue
            tmp, tmask = load_wiki(path)
            scores[src] = [match(a, m, tmp, tmask) for a, m in caps]
        if not scores:
            continue
        total = np.sum([scores[s] for s in scores], axis=0)
        best = {s: int(np.argmax(v)) for s, v in scores.items()}
        pick = int(np.argmax(total))
        row = [wid, str(pick)]
        for s in ("mmkb", "ainamk"):
            row += [str(best.get(s, "")), "%.2f" % scores[s][best[s]] if s in best else ""]
        rows.append(row)
        print("\t".join(row))
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("# Default still frame per weapon: the capture frame most like the wiki pictures\n"
                "# (made by tools/match_wiki_frames.py; data/picture_frames.tsv overrides it).\n"
                "# frame = best combined; mmkb/ainamk = best frame and score for each source.\n")
        f.write("id\tframe\tmmkb\tmmkb_score\tainamk\tainamk_score\n")
        for r in rows:
            f.write("\t".join(r) + "\n")
    print("wrote", OUT)




def sheets(per=14):
    """work/wiki/frames_N.png: per weapon MMKB | Ainamk | hand pick | wiki pick, 2x, on grey."""
    from PIL import ImageDraw
    import make_pictures as P
    hand = P.chosen_frames(P.FRAMES_TSV)
    wiki = P.chosen_frames(P.WIKI_TSV)
    S, W, H = 2, P.WINDOW[2] - P.WINDOW[0], P.WINDOW[3] - P.WINDOW[1]
    cw, rh, lx = W * S + 10, H * S + 8, 60
    ids = [w for w in names() if w in wiki]
    for n in range(0, len(ids), per):
        part = ids[n:n + per]
        sheet = Image.new("RGB", (lx + 4 * cw, 24 + rh * len(part)), (88, 90, 110))
        d = ImageDraw.Draw(sheet)
        for c, t in enumerate(("MMKB", "Ainamk", "hand pick", "wiki pick (default)")):
            d.text((lx + c * cw, 6), t, fill="white")
        for r, wid in enumerate(part):
            y = 24 + r * rh
            same = hand.get(wid) == wiki[wid]
            d.text((4, y + 4), wid, fill="white")
            d.text((4, y + 18), "same" if same else "DIFF", fill=(160, 255, 160) if same else (255, 200, 80))
            for c, path in enumerate(wiki_files(wid, names()[wid]).values()):
                if os.path.exists(path):
                    im = Image.open(path).convert("RGB")
                    im = im.resize((im.width * S, im.height * S), Image.NEAREST)
                    sheet.paste(im, (lx + c * cw, y))
            for c, fr in ((2, hand.get(wid)), (3, wiki[wid])):
                if fr is None:
                    continue
                im = P.keyed(os.path.join(CAP, wid, "f%02d.png" % fr))
                im = im.resize((W * S, H * S), Image.NEAREST)
                sheet.paste(im, (lx + c * cw, y), im)
                d.text((lx + c * cw + 2, y + 2), "f%d" % fr, fill="white")
        out = os.path.join(WIKI, "frames_%d.png" % (n // per))
        sheet.save(out)
        print("wrote", out)


if __name__ == "__main__":
    import sys
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    if "--sheets" not in sys.argv:
        main()
    sheets()
