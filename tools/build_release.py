"""Build the end-user zip: work/release/Z4DD-<version>.zip

Layout (z4dd.lua next to overlay/, so the script's default STREAM_FILE works):
    Z4DD-<version>/
        z4dd.lua        for the emulators
        Z4DD_Steam.CT   the same script as a Cheat Engine table (tools/build_ct.py)
        README.md, LICENSE
        docs/           traits.md and the pictures and clips that it and the README show
        overlay/  overlay.html, cards.html, deck.html, z4_common.js, weapons.js, CREDITS.md, img/

The version is read from the script header ("Z4DD 1.0", "Z4DD 2.0-beta.5 test 1": a test build). Run the offline tests first:
    lua tests/test_z4dd.lua && python tools/build_release.py
"""
import os
import re
import shutil
import zipfile

import build_ct

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OVERLAY_FILES = ["overlay.html", "cards.html", "deck.html", "z4_common.js", "weapons.js", "CREDITS.md"]


def version():
    head = open(os.path.join(ROOT, "lua", "z4dd.lua"), encoding="utf-8").read(2000)
    return re.search(r"Z4DD (\d+\.\d+(?:\.\d+)?(?:-\w+\.\d+)?(?: test \d+)?)\)", head).group(1).replace(" test ", "-test")


def main():
    name = "Z4DD-" + version()
    out = os.path.join(ROOT, "work", "release")
    top = os.path.join(out, name)
    shutil.rmtree(top, ignore_errors=True)
    os.makedirs(os.path.join(top, "overlay"))
    shutil.copy(os.path.join(ROOT, "lua", "z4dd.lua"), top)
    build_ct.write(os.path.join(top, "Z4DD_Steam.CT"))
    for f in ("README.md", "LICENSE"):
        shutil.copy(os.path.join(ROOT, f), top)
    pages = [os.path.join("docs", "traits.md"), "README.md"]
    text = "".join(open(os.path.join(ROOT, p), encoding="utf-8").read() for p in pages)
    os.makedirs(os.path.join(top, "docs", "media"))
    shutil.copy(os.path.join(ROOT, pages[0]), os.path.join(top, "docs"))
    for f in sorted(set(re.findall(r"[(\"]\.?(?:docs/)?media/([\w.]+)[)\"]", text))):
        shutil.copy(os.path.join(ROOT, "docs", "media", f), os.path.join(top, "docs", "media"))
    for f in OVERLAY_FILES:
        shutil.copy(os.path.join(ROOT, "overlay", f), os.path.join(top, "overlay"))
    shutil.copytree(os.path.join(ROOT, "overlay", "img"), os.path.join(top, "overlay", "img"))
    zpath = os.path.join(out, name + ".zip")
    with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED) as z:
        for d, _, files in os.walk(top):
            for f in sorted(files):
                p = os.path.join(d, f)
                z.write(p, os.path.relpath(p, out))
    n = sum(len(f) for _, _, f in os.walk(top))
    print("%s: %d files, %d KiB" % (zpath, n, os.path.getsize(zpath) // 1024))


if __name__ == "__main__":
    main()
