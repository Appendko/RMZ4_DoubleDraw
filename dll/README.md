# DLL version for Steam (in development, not released)

The randomizer in the Steam *Zero/ZX Legacy Collection* without Cheat Engine. The DLL runs `z4dd.lua`, the same file as on the
emulators, inside the game with Lua 5.3; `z4dd_dll.c` and `ce.lua` stand in for the few Cheat Engine commands it uses.

**Not in it:** the keyboard mapping. For that, use box 2 of `Z4DD_Steam.CT`; leave box 1 unticked while the DLL is there.

**Status:** passes the offline tests, also in a stand-in with the game's memory, and ran in the real game for 16 minutes on 2027-01-02:
draws, traits, damage numbers, hotkey, pause, a hit, a death, stage changes, 4 bosses, closing the game while it is on. No crash, no script
error. Not tried yet: play by a human, scenes with hold Start, the ending, long play, the `.asi` way, Steam Deck, other PCs.

## For a player
Back up your save first: as in the other versions, free parts, recipes and sub-tanks get into it when the game saves. Unpack next to `MZZXLC.exe`:
- `dinput8.dll` (or rename it to `Z4DD.asi` if you use an ASI loader)
- `Z4DD\z4dd.lua`: the randomizer, settings and weapon list at the top
- `Z4DD\Z4DD.ini`: on at the start, hotkey, sound
- `Z4DD\overlay\`: the overlay for OBS

It is on when the game starts and waits for Zero 4. `Ctrl + 0` turns it off and on: one beep = on, two low beeps = off. Delete or
rename `dinput8.dll` to play without it. For bug reports: `Z4DD\z4dd_log.txt` and `Z4DD\z4dd_dll_log.txt`.

## Build and test
Needs the 64-bit MinGW gcc and the unpacked Lua 5.3.6 source (link and checksum in `tools/build_dll.py`).

    python tools/build_dll.py LUA_FOLDER            dinput8.dll and lua53.exe (work/dll/out)
    work/dll/out/lua53.exe tests/test_dll.lua       the DLL's own parts
    work/dll/out/lua53.exe tests/test_z4dd.lua      the randomizer in the DLL's Lua version
    sh tests/run_standin.sh IMAGE SPRITES                 the real DLL file in a stand-in for the game
    python tools/build_dll.py LUA_FOLDER --zip      the package for players

Lua: Copyright (C) 1994-2020 Lua.org, PUC-Rio, MIT license (`LUA_LICENSE.txt`).
