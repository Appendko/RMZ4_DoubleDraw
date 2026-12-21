"""Render an overlay page to transparent PNGs with headless Chrome (CDP over websockets).

    python tools/render_overlay.py cards.html?lang=ja 660x330 out.png [--at 2.5] [--every 0.1 --count 20]
    python tools/render_overlay.py cards.html 660x330 out.png --stream stream.js

--at: seconds after load for the (first) shot; --every/--count: a series out_00.png, ...
--stream: copy this file to overlay/z4_stream.js first (the page reads it every 200 ms);
--then FILE --then-at S: swap in another stream file at S seconds (to show a roll); repeat
both to swap several times (the n-th --then goes with the n-th --then-at).
A series also writes out_times.txt: the time of each shot in seconds after load.
"""
import argparse
import asyncio
import base64
import json
import os
import shutil
import subprocess
import tempfile
import time
import urllib.request

import websockets

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OVERLAY = os.path.join(ROOT, "overlay")
CHROME = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
PORT = 9333


async def run(args):
    w, h = map(int, args.size.split("x"))
    url = "file:///" + os.path.join(OVERLAY, args.page).replace("\\", "/")
    profile = tempfile.mkdtemp(prefix="z4chrome")
    proc = subprocess.Popen([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                             "--allow-file-access-from-files", "--remote-debugging-port=%d" % PORT,
                             "--user-data-dir=" + profile, "--window-size=%d,%d" % (w, h), "about:blank"],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for _ in range(50):
            try:
                tabs = json.load(urllib.request.urlopen("http://127.0.0.1:%d/json" % PORT))
                ws_url = [t for t in tabs if t["type"] == "page"][0]["webSocketDebuggerUrl"]
                break
            except Exception:
                time.sleep(0.2)
        async with websockets.connect(ws_url, max_size=2 ** 26) as ws:
            n = 0

            async def call(method, **params):
                nonlocal n
                n += 1
                my = n
                await ws.send(json.dumps({"id": my, "method": method, "params": params}))
                while True:
                    msg = json.loads(await ws.recv())
                    if msg.get("id") == my:
                        return msg.get("result", {})

            await call("Emulation.setDeviceMetricsOverride", width=w, height=h, deviceScaleFactor=1, mobile=False)
            await call("Emulation.setDefaultBackgroundColorOverride", color={"r": 0, "g": 0, "b": 0, "a": 0})
            await call("Page.navigate", url=url)
            t0 = time.time()
            shots = [args.at + k * args.every for k in range(args.count)]
            swaps = sorted(zip(args.then_at or [], args.then or []))
            taken = []
            for k, t in enumerate(shots):
                # screenshots can be slower than --every: swap by the real clock too
                while swaps and swaps[0][0] <= max(t, time.time() - t0):
                    at, path = swaps.pop(0)
                    await asyncio.sleep(max(0, t0 + at - time.time()))
                    shutil.copy(path, os.path.join(OVERLAY, "z4_stream.js"))
                await asyncio.sleep(max(0, t0 + t - time.time()))
                taken.append(time.time() - t0)
                r = await call("Page.captureScreenshot", format="png")
                out = args.out if args.count == 1 else args.out.replace(".png", "_%03d.png" % k)
                with open(out, "wb") as f:
                    f.write(base64.b64decode(r["data"]))
            if args.count > 1:
                with open(args.out.replace(".png", "_times.txt"), "w") as f:
                    f.write("\n".join("%.3f" % t for t in taken) + "\n")
    finally:
        proc.terminate()
        proc.wait(5)
        shutil.rmtree(profile, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("page")
    ap.add_argument("size")
    ap.add_argument("out")
    ap.add_argument("--at", type=float, default=2.5)
    ap.add_argument("--every", type=float, default=0.1)
    ap.add_argument("--count", type=int, default=1)
    ap.add_argument("--stream")
    ap.add_argument("--then", action="append")
    ap.add_argument("--then-at", type=float, action="append")
    args = ap.parse_args()
    if args.stream:
        shutil.copy(args.stream, os.path.join(OVERLAY, "z4_stream.js"))
    asyncio.run(run(args))


if __name__ == "__main__":
    main()
