# Emulator scripting API: verified facts

Only facts checked against the emulator's own files, docs or a run go here, each with its source.
Guesses stay out of this file until checked.

## BizHawk 2.11.1 (`emu/BizHawk-2.11.1-win-x64`)

| Fact | Source |
|---|---|
| Lua is **5.4**: the bundled engine is `dll/lua54.dll` (with `NLua.dll`). The native operators `&`, `\|`, `~`, `<<`, `>>` work, so the same bit code runs on mGBA and BizHawk (still to confirm by running a script in phase 1) | `dll/` listing, 2026-12-21 |
| `bit.band/bor/bxor/bnot/...` still exist but are marked `---@deprecated` | `Lua/_docs_luacats/bit.d.lua` |
| API reference stubs for every library (`comm`, `memory`, `savestate`, `joypad`, `client`, `event`, `gui`, ...) | `Lua/_docs_luacats/*.d.lua` |

### Bridge facts (tested 2026-12-21 with tools/bridge/bizhawk_bridge.lua)

| Fact | Source |
|---|---|
| Command line: `EmuHawk.exe --config=<file> --lua=<script> <rom>` (rom last); also `--load-state`, `--socket_ip/--socket_port` (BizHawk as socket *client*), `--chromeless` | `EmuHawk.exe --help` |
| **LuaSocket 3.0.0** ships in `Lua/socket/core.dll`: `require("socket.core")` works after adding the absolute `<BizHawk>/Lua/?/core.dll` to `package.cpath`. So the Lua script can run its own TCP **server** (`tcp():bind/listen/accept`, `settimeout(0)`), the same protocol as the mGBA bridge | probe run |
| Memory domains (mGBA core): `EWRAM` 256K, `BIOS`, `PALRAM`, `VRAM`, `OAM`, `ROM` 16M, `SRAM` 128K, `Combined WRAM`, `System Bus`, `CPU registers`. Use `"System Bus"` for GBA bus addresses | probe run |
| `emu.getregisters()`: `R0..R15`, `CPSR`, `SPSR` | probe run |
| `joypad.get()` keys: `A B Select Start Up Down Left Right L R` (+ `Power`, sensors). `joypad.set({Start=true})` before `emu.frameadvance()` presses for that frame. A 6-frame press was not seen at the title; 10–20 frames work | bridge test |
| **`event.on_bus_write(fn, addr, name)`**: `fn(addr, value, flags)`; inside it `emu.getregisters().R15` is the PC of the writing code. A 32-bit write fires once per watched byte, with the whole value. Example: IGT `0x02035918` written by PC `0x0811310A` (LR `0x0801DA47`) every frame | bridge test |
| `client.screenshot(path)`, `savestate.save(path, true)` / `savestate.load(path, true)`, `client.speedmode(pct)`, `client.exit()` all work from the bridge | bridge test |
| Private config: a copy of `config.ini` with the GBA paths (Base, Savestates, Save RAM, Screenshots, Cheats) pointed to `work/bizhawk/` keeps `emu/`'s own folders clean (`tools/emu.py bizhawk_config()`) | bridge test |
| GBA **SaveRAM** file (`<game>.SaveRAM`) = 131072 bytes of save data + 16-byte footer (`0xFF` here). The mGBA 8 KiB EEPROM `.sav` padded with `0xFF` loads fine: slot 1 (Level B 00:58'00) appeared and loaded | bridge test, findings.md |

## mGBA dev build 2026-12-13 (`emu/mgba-dev/mGBA-build-2026-12-13-win64-9227-...`)

| Fact | Source |
|---|---|
| Portable install (`portable.ini`), config in the same folder | folder listing |
| Default keyboard: A = X, B = Z, Start = Enter (Qt key codes in `config.ini` `[gba.input.QT_K]`) | `config.ini`, and used in the save test 2026-12-21 |
| Looks for the save next to the ROM with the same base name (`X.zip` → `X.sav`) | Save test 2026-12-21: the copied save loaded (findings.md) |
| Example scripts in `scripts/` (`input-display.lua`, `analog-interpolate.lua`, `demos/`) | folder listing |

### Scripting in this build (tested 2026-12-21 through tools/bridge/mgba_bridge.lua)

Build `0.11-9227-55a55b1ce` (`system.version`), Lua 5.4. The source of this exact commit was read in a
local checkout of the mGBA repository (commit `55a55b1ce`); the API reference is
https://mgba.io/docs/dev/scripting.html (generated from 0.11-9189).

| Works | Fails with "Error calling function (invoking failed)" |
|---|---|
| `emu:read8/16/32`, `readRange`, `write8/16/32` (bus addresses) | every **Core** method: `currentFrame`, `getGameTitle`, `getGameCode`, `platform`, `checksum`, `romSize`, `frameCycles`, `frequency`, `getKeys`, `setKeys`, `addKeys`, `readRegister`, `step`, `runFrame` |
| `emu:screenshot(path)` (PNG), `emu:saveStateFile(path, flags)` | the same methods through `emu._core:...` |
| `emu:setWatchpoint / setRangeWatchpoint / setBreakpoint / clearBreakpoint`, `currentCycle` | `emu.memory.wram:read8(0)` (MemoryDomain methods) |
| `callbacks:add("frame"/"keysRead", f)`, `callbacks:oneshot`, `socket.*`, `console:*`, `C.*` constants | |

- The failures happen everywhere: in socket callbacks, frame callbacks and keysRead callbacks.
  The source declares the CoreAdapter → Core cast normally (`src/core/scripting.c`), so this
  looks like a bug in this dev build's Lua binding. Not investigated further.
- **Consequences:**
  - No key input from a script in this build.
  - No CPU registers, so a watchpoint can't name the code that wrote.
  - No frame counter: count frames in a `frame` callback instead.
  - The game code comes from the ROM header: `emu:read32(0x080000AC)`, or
    `emu:readRange(0x080000A0, 12)` for the title.
  - The **randomizer** only needs read/write, callbacks and the console, so it is unaffected.
- **Watchpoint callback** gets one table: `{width, address, segment, oldValue, newValue,
  accessType}`. There is no PC. `accessType` 1 = write.
- `setWatchpoint(cb, addr, type)` returns an id (1, 2, ...); `clearBreakpoint(id)` → `true`.
  Types: `C.WATCHPOINT_TYPE.WRITE` = 1, `READ` = 2, `RW` = 3, `WRITE_CHANGE` = 5.
- Sockets: `socket.bind("127.0.0.1", port)`, `server:listen()`,
  `server:add("received", on_accept)`, `sock:receive(n)` returns `nil, socket.ERRORS.AGAIN`
  when empty. Events are polled once per frame.
- `script.dir` is the folder of the running script.
- Command line: `mGBA.exe --script FILE ROM` loads the script at start. Also `-t FILE` (load a
  savestate) and `-g` (GDB stub, port 2345).
- Save state load default flags = 29 (everything except `SAVEDATA`): loading a state does not
  replace the cartridge save.

## Lessons from the user's protea_renew project (Luacousma, RMZ HQ Audio v2)

Source: that project's docs and test reports (read-only, not in this repository).
Tested there in December 2026 on the same emulators.

| Lesson | Where it came from |
|---|---|
| **Ask before launching emulators or other GUI programs** (that project's rule; the user once interrupted an unrequested mGBA launch) | protea_renew memory `follow-requested-order`, `global-constraints.md` |
| Automated mGBA runs: `mGBA.exe --script <test.lua> <rom>` in the background, the script writes a result file ending in a `RESULT:` line, the runner polls for it (60 s), then kills **only that PID** | luacousma `tests/hosts/run_mgba.sh` (passed on 0.11 dev 9227) |
| Automated BizHawk runs: `EmuHawk.exe --lua=<abs path> <rom>`; the script ends with `client.exit()`; the runner also kills only its own PID after a timeout. First-run dialogs can block it: if so, stop and ask | luacousma `run_bizhawk.sh`, passed on BizHawk 2.11.1 |
| mGBA **0.10.5** (stable release) has **no `--script`** option: scripts are loaded by hand (Tools > Scripting > File > Load script). It can still be automated without mouse or focus: open that window with UI Automation (pywinauto: expand Tools, invoke Scripting), put `dofile("...")` in its input line, invoke Run (done here 2026-12-25) | luacousma task 6; own test |
| mGBA 0.10.x rejects its own API (`console:log`, memory reads, its `require`) inside a Lua **coroutine** ("Function called from invalid context"); 0.11 allows it. Call the mGBA API only at top level or in callbacks | RMZ HQ Audio global constraints |
| mGBA 0.11 dev 9227: `image.newPainter(...)` methods fail with "Invalid key" (the bundled demos fail too); `image.new/setPixel/drawImage` and canvas layers work. mGBA 0.10.5 has no canvas/image API at all. So on-screen text is unreliable on mGBA: use the console buffer / overlay | RMZ HQ Audio `host_mgba.lua`, memory `project-roadmap` |
| Both mGBA 0.10.5 and 0.11 dev embed **Lua 5.4.7**; every BizHawk 2.9–2.11.1 ships `lua54.dll` = **Lua 5.4.4** | luacousma plan, decision 6 |
| BizHawk: `debug.getinfo` gives no script folder; a native DLL needs an absolute `package.cpath` (BizHawk calls `SetDllDirectory`). Not needed here unless we load a DLL | luacousma / RMZ HQ Audio |
| BizHawk may run one shared Lua state for all console scripts (unverified); `event.onexit` runs when a script is stopped | luacousma README |
| Lua opens files with the Windows code page, but mGBA/BizHawk pass UTF-8 paths: **folders with CJK characters fail** in both. Matters for the stream file / overlay path | RMZ HQ Audio v2.0.1 (pending branch) |
| RMZ HQ Audio reads the game code from the ROM header with `read32(0x080000AC)` (`B4ZJ` = `0x4A5A3442`) and only uses read/write/frame/console in mGBA: the same safe subset as here | `rmz/games.lua`, `host_mgba.lua` |
| Z4 music RAM, the same for JP/US/EU: `music 0x0203D520` (u16 code), `mute 0x0203D542`, `stopcheck 0x0202EA78` (0xFF = no music). Another hint that Z4's RAM layout is shared across regions; the music code may help tell scenes apart | `rmz/games.lua` |

Note: the Core-method failure seen here ("invoking failed") is **not** recorded in protea_renew;
that project never called Core methods (only adapter read/write).

## mGBA 0.10.5 (release build), checked 2026-12-22

| Fact | How checked |
|---|---|
| No `--script` command-line option: scripts are loaded from Tools → Scripting (File → Load script, or `dofile(...)` typed in the input line + Run) | `mGBA.exe --help`; loaded both ways |
| No `script` global (`script.dir` missing): find the script's folder with `debug.getinfo(1, "S").source`. Loaded through File → Load script, z4dd.lua got its own folder this way | z4dd.lua `Z4DD.dir` = the release folder; overlay file written there |
| No `C.WATCHPOINT_TYPE` (no watchpoints) | bridge load error, now guarded |
| Core methods work here (`emu:currentFrame()`, `emu:getGameCode()` = `AGB-B4ZJ`), unlike the 0.11 dev build | bridge `lua` command |
| `keysRead` callbacks fire, but keys added with `emu:addKeys` from them did not open the title menu (not investigated) | title screen test |
| Savestates from the 0.11 dev build (`.ss0`) do not load | `emu:loadStateFile` returned false |
| Relative paths in `io.open` resolve against the process's working directory, not the script's folder | why z4dd.lua builds full paths |

## Working folder and DS (checked 2026-12-23)

| Fact | How checked |
|---|---|
| mGBA dev build: the working folder is where mGBA was started from. `io.open` fails on full paths with Chinese/Japanese characters, but relative paths work | probe script, code page 950 |
| BizHawk: the working folder is the script's folder, at load and in frame callbacks; relative paths work in folders with Chinese/Japanese names. `debug.getinfo` gives only `main` | same |
| BizHawk DS: `emu.getsystemid()` = `NDS`; use the `ARM9 System Bus` domain; the game code is also at `0x027FFE0C` in RAM | J and US Zero Collection |
| BizHawk DS: `joypad.setanalog` did not move the touch position in our tests; buttons work | pause menu |
| BizHawk DS: `memory.write_u8` and `write_bytes_as_array` do not reach video memory (0x06...); `write_u16_le` and `write_u32_le` do. Reading bytes works. 5504 bytes: read 0.7 ms, write as u32 1.7 ms | sprite pictures |
| mGBA dev build: `emu:read16(0x04000130)` (buttons, 0 = pressed) works in the frame callback, but every later call in that callback fails with "Function called from invalid context". Read it last. Other registers (0x04000128) do no harm. A failed Core method (`getKeys`) has the same effect. Guess: the read runs mGBA's own `keysRead` callbacks | probe script |
