# Outside sources: what exists for Rockman Zero 4

Searched 2026-12-21. Everything from outside is still **unverified** for our ROM until checked
in the emulator. It is a second opinion, not a fact.

## Our ROM

`Rockman Zero 4 (J).gba`:
- SHA-1 `dc554adcd18eb78132b4fb724a1c69779f75d114`
- MD5 `d4e3855b1e6630921de0e188ac974ebf`

This is the **Good** Japanese dump listed by [TASVideos](https://tasvideos.org/234G). TASVideos
also lists:

| Version | SHA-1 | MD5 |
|---|---|---|
| USA | `596993205a1895a6f51e80749407fb069b907628` | `0d1e88bdb09ff68adf9877a121325f9c` |
| Europe | `8e13b9ee89a2ed665212daa401ba9331ad11bda9` | `d3a76f1c92e3044b1a21f1aae84d21ab` |

## Found

| Source | What it has | Use for us |
|---|---|---|
| CodeBreaker codes, Europe ([almarsguides](https://www.almarsguides.com/retro/walkthroughs/GBA/games/MegaManZero4/CodeBreaker/Europe)) | Raw (unencrypted) codes = EU RAM addresses | Second opinion on addresses; table below |
| CodeBreaker codes, USA ([almarsguides](https://almarsguides.com/Retro/Walkthroughs/GBA/Games/MegaManZero4/CodeBreaker/)) | 2 raw codes: `320366A4 0020` (energy), `32035910 0009` (lives) | Same addresses as the EU codes: US and EU share this RAM layout |
| [mmzret/rmz3](https://github.com/mmzret/rmz3) | Decompilation of **Rockman Zero 3** (JP), C, matching-decomp tooling | Same developer and engine. Its structs show how the engine organizes data: `GameState` with `mode[4]`, a `SaveSlot` struct (stageID, gamemode, elves, `ZeroStatus`), `entityHeaders[10]` (object tables), weapon routine tables. Zero 3 addresses do **not** carry over |
| [mmzret/rmz4](https://github.com/mmzret/rmz4) | **Empty** repo (created about 2026-12-18) by the same team | A Zero 4 decomp may be starting. Check again later |
| [MODEL-O/rmz4](https://github.com/MODEL-O/rmz4) | Assets of the **Chinese** fan translation of Rockman Zero 4 (B4ZJ base), plus ROM animation/text table addresses. "Code not yet extracted" | Maybe for pictures/text later. No RAM info |
| [TASVideos game page](https://tasvideos.org/234G), [MMZ resources](https://tasvideos.org/GameResources/GBA/MegaManZero) | ROM hashes, tricks, one VBA movie | No RAM map |

Not found: no Data Crystal RAM map, no LiveSplit autosplitter, no Japanese cheat code list, no
other Zero 4 randomizer.

The TCRF page (`tcrf.net/Mega_Man_Zero_4`) returned unrelated text to our fetch tool, not the
wiki article. That text was ignored. Open it in a normal browser if needed.

## EU CodeBreaker codes as RAM hints

The CodeBreaker code types:
- `3aaaaaaa 00vv`: write byte `vv`.
- `8aaaaaaa vvvv`: write halfword `vvvv`.
- `4aaaaaaa vvvv` + `0000nnnn 0002`: write `vvvv` to `nnnn` halfwords, 2 bytes apart.
- `7aaaaaaa vvvv`: if the halfword equals `vvvv`, do the next line.
- `D0000020 vvvv`: if the keypad equals `vvvv`.

These are EU addresses. Our script's JP addresses match them where both exist (sub-tanks,
chips/recipes), so the JP and EU RAM layouts look the same at least there. VERIFY each.

| EU code | Address | Write | Code name | Meaning (inferred) | Matches our script? |
|---|---|---|---|---|---|
| `32036694 0002` | `0x02036694` | u8 = 2 | Invulnerability | Player invincibility state/timer | – |
| `320366A4 0020` | `0x020366A4` | u8 = 0x20 | Unlimited Health / Energy (US) | **Zero's HP** (32 = full) | – (new: needed for death detection) |
| `820366BA 270F` | `0x020366BA` | u16 = 9999 | Unlimited Crystals | E-crystals | – |
| `420366BC 2020` ×2 | `0x020366BC–BF` | 4 bytes = 0x20 | Have All Subtanks | Sub-tanks 1–4, 0x20 = full | **Yes**, same address and value |
| `320366CA 00FF` | `0x020366CA` | u8 = 0xFF | Have All EX Skills | EX skill bits | – |
| `720366E4 0606` / `820366E4 C8C8` | `0x020366E4` | u16: if 0x0606 then 0xC8C8 | Quick Charge | Two charge counters (main/sub weapon?) | – (next to our ammo at `0x020366E6`) |
| `320366F0 0007` / `320366F5 0000` | `0x020366F0`, `0x020366F5` | u8 | Have All Elves | Cyber-elf data | – |
| `7203673A 0001` / `3203673A 00FE` | `0x0203673A` | u8 | Unlimited Dash | Dash/air-dash state | – |
| `82036660 FB40` / `82036662 FFFF` (if A pressed) | `0x02036660` | s32 = −0x4C0 | Multi Jump | **Zero's Y speed**: the player object lives around `0x020365xx–0x020367xx` | Our weapon bytes (`0x020366C0..`) would be in the same object |
| `32035910 0009` | `0x02035910` | u8 = 9 | Unlimited Lives | Lives | Next to our IGT `0x02035918` (same save/progress struct) |
| `42035900 FFFF` ×4 | `0x02035900–07` | 8 bytes = 0xFF | Have All Chips | Recipe/part flags | **Yes**: our recipe base `0x02035900` (we OR 7 bytes) |
| `420358C8 9999` ×13 | `0x020358C8` | 13 × u16 = 0x9999 | Have All Parts | Material counts | – |
| `8202E8B6 FFFF` | `0x0202E8B6` | u16 | Access All Areas | Stage unlock bits | Near our stage ID `0x0202E910` / stage timer `0x0202E8E8` |
| `82000A80 3831` | `0x02000A80` | u16 | Access All Modes | Mode unlocks (global save data?) | – |
| `42000A70 FFFF` ×7 | `0x02000A70` | 7 × u16 | Database Complete | Database flags | – |
| Master code | `46047724 C359`, `000029B5 000A`, `10026998 0007` | | | CodeBreaker hook into the EU ROM code | Not RAM; ignore |

The GameShark (USA) codes on the same site are encrypted. They were not decoded.

## What this means for phase 2

- Two of our addresses (sub-tanks, recipe base) now have a second, independent source.
- New candidates worth checking early:
  - HP `0x020366A4`: death detection for the suspend list.
  - Invincibility `0x02036694`.
  - Lives `0x02035910`.
- The player object seems to sit around `0x02036600–0x020367xx`. Finding its start and the
  pointer to it (like `pZero` in the Zero 3 decomp) would show which bytes are the player's
  and which are something else.
- The Zero 3 decomp's `GameState.mode[4]` is the kind of variable we need for "in stage /
  menu / cutscene". Look for the Zero 4 equivalent.
- If the user provides the US ROM later: the shared layout means one address set may serve all
  three versions. Check per version.
