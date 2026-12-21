"""Capture raw frames of Zero using each Z-Knuckle weapon, backgrounds hidden (BizHawk).

For each weapon: load the capture savestate (plain red Zero at the start of the Cold Sleep
Facility, no enemies on screen), give Zero the weapon by memory write, press B and take a
screenshot every STEP frames. Output: work/capture/TTII/fNN.png (raw 240x160, black backdrop).
tools/make_pictures.py turns them into the overlay pictures.

    python tools/capture_weapons.py            # all weapons in lua/z4dd.lua's pool
    python tools/capture_weapons.py 0301 0500  # some
"""
import os
import re
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import emu  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STATE = os.path.join(ROOT, "work", "bizhawk", "State", "cc_red_stage08.State")
OUT = os.path.join(ROOT, "work", "capture")
FRAMES, STEP = 48, 1            # 48 frames = 0.8 s of action

W = {"WTYPE": 0x020366C0, "WSUB": 0x020366C1, "WITEM": 0x020366C3, "ATTACK": 0x020366DF,
     "AMMO": 0x020366E6, "WDISP": 0x020366FA}


def pool():
    """(id, name) for every weapon line in lua/z4dd.lua, commented or not."""
    src = open(os.path.join(ROOT, "lua", "z4dd.lua"), encoding="utf-8").read()
    return [("%02X%02X" % (int(t, 16), int(i, 16)), n.strip())
            for t, i, n in re.findall(r'\{0x(\w\w),0x(\w\w),"([^"]+)"', src)]


def capture(b, wid):
    t, i = int(wid[:2], 16), int(wid[2:], 16)
    b.load(STATE)
    b.wait(3)
    for k, v in (("WTYPE", t), ("WSUB", t), ("WITEM", i), ("ATTACK", 2), ("AMMO", 0xFF), ("WDISP", t)):
        b.w8(W[k], v)
    b.wait(4)
    d = os.path.join(OUT, wid)
    os.makedirs(d, exist_ok=True)
    b.cmd("keys B")             # held for the first 16 frames (shields show while held)
    for n in range(FRAMES):
        if n == 16:
            b.cmd("keys 0")
        b.wait(STEP)
        b.shot(os.path.join(d, "f%02d.png" % n).replace("\\", "/"))
        b.w8(W["AMMO"], 0xFF)


def main(ids):
    weapons = pool()
    if ids:
        weapons = [w for w in weapons if w[0] in ids]
    proc, b = emu.launch("bizhawk", hide_bg=True)
    print("EmuHawk pid", proc.pid)
    try:
        b.cmd("speed 400")
        for wid, name in weapons:
            t0 = time.time()
            capture(b, wid)
            print("%s %-16s %.1fs" % (wid, name, time.time() - t0), flush=True)
    finally:
        try:
            b.cmd("exit")
        except Exception:
            pass


if __name__ == "__main__":
    main(set(a.upper() for a in sys.argv[1:]))
