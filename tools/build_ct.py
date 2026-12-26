"""Build the Cheat Engine table for the Steam version from lua/z4dd.lua:  python tools/build_ct.py [out.CT]
Box 1 (ID 1) is the randomizer: the same file the emulators run. Box 2 (ID 2) is the keyboard mapping, lua/steam_keys.lua."""
import os
import sys
from xml.dom import minidom
from xml.sax.saxutils import escape

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def build():
    with open(os.path.join(ROOT, "lua", "z4dd.lua"), encoding="utf-8") as f:
        lua = f.read()
    with open(os.path.join(ROOT, "lua", "steam_keys.lua"), encoding="utf-8") as f:
        lua += "\n;" + f.read()
    return f"""<?xml version="1.0" encoding="utf-8"?>
<CheatTable CheatEngineTableVersion="45">
  <CheatEntries>
    <CheatEntry>
      <ID>1</ID>
      <Description>"Rockman Zero 4 Double Draw: tick the box to start"</Description>
      <VariableType>Auto Assembler Script</VariableType>
      <AssemblerScript>[ENABLE]
// on/off only; the table's Lua script does the work
[DISABLE]
</AssemblerScript>
    </CheatEntry>
    <CheatEntry>
      <ID>2</ID>
      <Description>"Keyboard mapping (Zero 1-4, ZX, ZX Advent and menus)"</Description>
      <VariableType>Auto Assembler Script</VariableType>
      <AssemblerScript>[ENABLE]
// on/off only; the table's Lua script does the work
[DISABLE]
</AssemblerScript>
    </CheatEntry>
  </CheatEntries>
  <LuaScript>{escape(lua)}</LuaScript>
</CheatTable>
"""


def write(out):
    table = build()
    minidom.parseString(table.encode("utf-8"))    # well-formed?
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    with open(out, "w", encoding="utf-8", newline="\r\n") as f:
        f.write(table)
    print("wrote", out, len(table), "characters")


def main():
    write(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "work", "steam", "ct", "Z4DD_Steam.CT"))


if __name__ == "__main__":
    main()
