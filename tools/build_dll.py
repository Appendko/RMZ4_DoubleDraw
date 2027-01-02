"""Build the DLL for the Steam version (no Cheat Engine needed):  python tools/build_dll.py LUA_SOURCE_FOLDER [--zip]
LUA_SOURCE_FOLDER: unpacked lua-5.3.6.tar.gz from https://www.lua.org/ftp/ (sha256 fc5fd69bb8736323f026672b1b7235da613d7177e72558893a0bdcd320466d60)
Needs the 64-bit MinGW gcc. Result: work/dll/out/dinput8.dll, and lua53.exe, the same Lua for the offline tests. --zip also packs the files for a player."""
import pathlib
import subprocess
import sys
import zipfile
from concurrent.futures import ThreadPoolExecutor

import build_release

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "work" / "dll" / "out"
FLAGS = ["-O2", "-Wall", "-Wextra", "-std=gnu99", "-fno-strict-aliasing"]


def run(*c):
    r = subprocess.run([str(x) for x in c], capture_output=True, text=True)
    if r.stderr.strip():
        print(r.stderr.strip())
    if r.returncode:
        sys.exit("failed: " + " ".join(map(str, c))[:200])


def main():
    args = [a for a in sys.argv[1:] if a != "--zip"]
    if len(args) != 1:
        sys.exit(__doc__)
    src, obj = pathlib.Path(args[0]).resolve() / "src", OUT / "obj"
    obj.mkdir(parents=True, exist_ok=True)

    def compile_one(f):
        o = obj / (f.stem + ".o")
        if not o.exists() or o.stat().st_mtime < f.stat().st_mtime:
            run("gcc", "-c", "-O2", "-std=gnu99", f, "-o", o)
        return o
    with ThreadPoolExecutor(4) as pool:
        objects = list(pool.map(compile_one, [f for f in sorted(src.glob("*.c")) if f.name != "luac.c"]))
    library = [o for o in objects if o.stem != "lua"]
    text = (ROOT / "dll" / "ce.lua").read_bytes().replace(b"\r\n", b"\n")
    (obj / "ce_lua.h").write_text("static const unsigned char ce_lua[] = {%s};\n" % ",".join(map(str, text)), "ascii")
    run("gcc", *FLAGS, "-shared", "-s", "-I", src, "-I", obj, ROOT / "dll" / "z4dd_dll.c", *library, "-static", "-lwinmm", "-o", OUT / "dinput8.dll")
    run("gcc", "-s", *objects, "-static", "-o", OUT / "lua53.exe")
    print("wrote", OUT / "dinput8.dll", (OUT / "dinput8.dll").stat().st_size, "bytes")

    if "--zip" in sys.argv:
        pack()


def pack():
    overlay = [ROOT / "overlay" / f for f in build_release.OVERLAY_FILES] + sorted(f for f in (ROOT / "overlay" / "img").rglob("*") if f.is_file())
    files = {"dinput8.dll": OUT / "dinput8.dll", "Z4DD/z4dd.lua": ROOT / "lua" / "z4dd.lua", "Z4DD/Z4DD.ini": ROOT / "dll" / "Z4DD.ini",
             "Z4DD/README.md": ROOT / "dll" / "README.md", "Z4DD/LUA_LICENSE.txt": ROOT / "dll" / "LUA_LICENSE.txt", "Z4DD/LICENSE": ROOT / "LICENSE"}
    files.update({"Z4DD/" + f.relative_to(ROOT).as_posix(): f for f in overlay})
    out = OUT.parent / ("Z4DD-%s-DLL.zip" % build_release.version())
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for name, f in files.items():
            z.write(f, name)
    print("wrote", out, len(files), "files", out.stat().st_size // 1024, "KiB")


if __name__ == "__main__":
    main()
