"""Client for the emulator bridge (tools/bridge/mgba_bridge.lua).

As a library:
    from emu import Bridge
    b = Bridge()                 # port from tools/bridge/mgba_bridge.port
    b.r8(0x020366C0); b.press("A"); b.shot("work/shots/x.png")

From the command line (one bridge command per argument, run in order):
    python tools/emu.py "r8 0x020366C0" "press START" "shot work/shots/t.png"
    python tools/emu.py --emu bizhawk "reg pc"
    python tools/emu.py launch [mgba|bizhawk]   # start the emulator on the test ROM with the bridge

Two bridges speak the same line protocol:
- mGBA (tools/bridge/mgba_bridge.lua): memory, screenshots, savestates, watchpoints without PC.
  Key input and registers fail in the mGBA dev build 0.11-9227 (docs/emu_api.md).
- BizHawk (tools/bridge/bizhawk_bridge.lua): everything, including keys and the PC of a write.
  Runs with a private config (work/bizhawk/config.ini) so SaveRAM/states/screenshots stay in
  work/bizhawk/; the SaveRAM is built from the test copy's .sav on first launch.
"""
import json
import os
import socket
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BRIDGE_DIR = os.path.join(ROOT, "tools", "bridge")
PORT_FILES = {"mgba": os.path.join(BRIDGE_DIR, "mgba_bridge.port"),
              "bizhawk": os.path.join(BRIDGE_DIR, "bizhawk_bridge.port")}
BRIDGE_LUA = {"mgba": os.path.join(BRIDGE_DIR, "mgba_bridge.lua"),
              "bizhawk": os.path.join(BRIDGE_DIR, "bizhawk_bridge.lua")}
TEST_ROM = os.path.join(ROOT, "emu", "test", "Rockman Zero 4(J).zip")
TEST_SAV = os.path.join(ROOT, "emu", "test", "Rockman Zero 4(J).sav")
WORK = os.path.join(ROOT, "work")
BIZHAWK_DIR = os.path.join(ROOT, "emu", "BizHawk-2.11.1-win-x64")
BIZHAWK_WORK = os.path.join(WORK, "bizhawk")
BIZHAWK_SAVERAM = os.path.join(BIZHAWK_WORK, "SaveRAM", "Rockman Zero 4 (Japan).SaveRAM")


def mgba_exe():
    base = os.path.join(ROOT, "emu", "mgba-dev")
    for d in sorted(os.listdir(base)):
        exe = os.path.join(base, d, "mGBA.exe")
        if d.startswith("mGBA-build-") and os.path.isfile(exe):
            return exe
    raise FileNotFoundError("mGBA.exe not found under emu/mgba-dev")


def bizhawk_config(hide_bg=False):
    """Private EmuHawk config: a copy of emu/'s config with the GBA paths moved to work/bizhawk/.
    hide_bg: a second config (config_nobg.ini) with the GBA background layers BG0-3 hidden,
    for sprite captures (the mGBA core's DisplayBG0-3 settings)."""
    dst = os.path.join(BIZHAWK_WORK, "config_nobg.ini" if hide_bg else "config.ini")
    if os.path.exists(dst):
        return dst
    os.makedirs(BIZHAWK_WORK, exist_ok=True)
    with open(os.path.join(BIZHAWK_DIR, "config.ini"), encoding="utf-8-sig") as f:
        cfg = json.load(f)
    paths = {"Base": BIZHAWK_WORK, "Savestates": os.path.join(BIZHAWK_WORK, "State"),
             "Save RAM": os.path.join(BIZHAWK_WORK, "SaveRAM"),
             "Screenshots": os.path.join(BIZHAWK_WORK, "Screenshots"),
             "Cheats": os.path.join(BIZHAWK_WORK, "Cheats")}
    for p in cfg["PathEntries"]["Paths"]:
        if p.get("System") == "GBA" and p["Type"] in paths:
            p["Path"] = paths[p["Type"]]
    if hide_bg:
        core = cfg.setdefault("CoreSettings", {}).setdefault("BizHawk.Emulation.Cores.Nintendo.GBA.MGBAHawk", {
            "$type": "BizHawk.Emulation.Cores.Nintendo.GBA.MGBAHawk+Settings, BizHawk.Emulation.Cores"})
        for i in range(4):
            core["DisplayBG%d" % i] = False
    with open(dst, "w", encoding="utf-8") as f:
        json.dump(cfg, f, indent=2, ensure_ascii=False)
    return dst


def bizhawk_saveram(force=False, sav=TEST_SAV):
    """BizHawk's GBA SaveRAM = the raw save (8 KiB EEPROM here) padded with 0xFF to 128 KiB + 16."""
    if os.path.exists(BIZHAWK_SAVERAM) and not force:
        return BIZHAWK_SAVERAM
    with open(sav, "rb") as f:
        sav = f.read()
    data = sav + b"\xff" * (131072 - len(sav)) + b"\xff" * 16
    os.makedirs(os.path.dirname(BIZHAWK_SAVERAM), exist_ok=True)
    with open(BIZHAWK_SAVERAM, "wb") as f:
        f.write(data)
    return BIZHAWK_SAVERAM


def launch(emulator="mgba", rom=TEST_ROM, wait=30.0, sav=None, hide_bg=False):
    """Start the emulator with its bridge; return (process, Bridge) once the bridge answers."""
    port_file = PORT_FILES[emulator]
    if os.path.exists(port_file):
        os.remove(port_file)
    env = dict(os.environ)
    if emulator == "mgba":
        args = [mgba_exe(), "--script", BRIDGE_LUA["mgba"], rom]
    else:
        cfg = bizhawk_config(hide_bg)
        if sav:
            bizhawk_saveram(force=True, sav=sav)   # e.g. a TAS movie's start save
        else:
            bizhawk_saveram()
        env["Z4DD_BIZHAWK_DIR"] = BIZHAWK_DIR.replace("\\", "/")
        args = [os.path.join(BIZHAWK_DIR, "EmuHawk.exe"), "--config=" + cfg,
                "--lua=" + BRIDGE_LUA["bizhawk"], rom]
    flags = getattr(subprocess, "DETACHED_PROCESS", 0) | getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0)
    proc = subprocess.Popen(args, env=env, creationflags=flags, close_fds=True)
    deadline = time.time() + wait
    while time.time() < deadline:
        if os.path.exists(port_file):
            try:
                b = Bridge(emulator=emulator)
                b.cmd("ping")
                return proc, b
            except OSError:
                pass
        time.sleep(0.3)
    raise TimeoutError("bridge did not answer; %s pid %d" % (emulator, proc.pid))


class BridgeError(RuntimeError):
    pass


class Bridge:
    def __init__(self, port=None, host="127.0.0.1", timeout=60.0, emulator="mgba"):
        self.emulator = emulator
        if port is None:
            with open(PORT_FILES[emulator]) as f:
                port = int(f.read().strip())
        self.sock = socket.create_connection((host, port), timeout=timeout)
        self.buf = b""

    def cmd(self, line):
        """Send one command line, return the payload after 'ok' (raise on 'err')."""
        self.sock.sendall(line.encode("utf-8") + b"\n")
        while b"\n" not in self.buf:
            data = self.sock.recv(65536)
            if not data:
                raise ConnectionError("bridge closed the connection")
            self.buf += data
        reply, self.buf = self.buf.split(b"\n", 1)
        reply = reply.decode("utf-8")
        status, _, payload = reply.partition(" ")
        if status != "ok":
            raise BridgeError("%s -> %s" % (line, reply))
        return payload

    # convenience wrappers
    def r8(self, a): return int(self.cmd("r8 0x%X" % a), 16)
    def r16(self, a): return int(self.cmd("r16 0x%X" % a), 16)
    def r32(self, a): return int(self.cmd("r32 0x%X" % a), 16)
    def rr(self, a, n): return bytes.fromhex(self.cmd("rr 0x%X %d" % (a, n)))
    def w8(self, a, v): self.cmd("w8 0x%X 0x%X" % (a, v))
    def w16(self, a, v): self.cmd("w16 0x%X 0x%X" % (a, v))
    def w32(self, a, v): self.cmd("w32 0x%X 0x%X" % (a, v))
    def frame(self): return int(self.cmd("frame"))
    def wait(self, n): return int(self.cmd("wait %d" % n))
    def press(self, keys): return int(self.cmd("press %s" % keys))
    def hold(self, keys, n): return int(self.cmd("hold %s %d" % (keys, n)))
    def keys(self, keys): self.cmd("keys %s" % keys)

    def shot(self, path):
        path = os.path.abspath(path)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        self.cmd("shot " + path.replace("\\", "/"))
        return path

    def save(self, path):
        path = os.path.abspath(path)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        self.cmd("save " + path.replace("\\", "/"))
        return path

    def load(self, path):
        self.cmd("load " + os.path.abspath(path).replace("\\", "/"))

    def watch(self, kind, addr, length=1):
        return int(self.cmd("watch %s 0x%X %d" % (kind, addr, length)))

    def hits(self, clear=False):
        return json.loads(self.cmd("hits clear" if clear else "hits"))


def main(argv):
    emulator = "mgba"
    if len(argv) >= 2 and argv[0] == "--emu":
        emulator, argv = argv[1], argv[2:]
    if argv and argv[0] == "launch":
        if len(argv) > 1:
            emulator = argv[1]
        proc, b = launch(emulator)
        print("%s pid %d, bridge: %s" % (emulator, proc.pid, b.cmd("info")))
        return 0
    b = Bridge(emulator=emulator)
    for line in argv:
        print("%s -> %s" % (line, b.cmd(line)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
