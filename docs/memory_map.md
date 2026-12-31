# Memory map: Rockman Zero 4 (J)

- ROM: `ROCKMANZERO4`, game code `B4ZJ`, revision 0, save type `EEPROM_V124` (8 KiB).
- The US ROM (`MEGAMANZERO4`, `B4ZE`) uses the same addresses (checked 2026-12-22, findings.md).
- Addresses are GBA bus addresses:
  - `0x02xxxxxx` = EWRAM (256 KiB, `0x02000000–0x0203FFFF`);
  - `0x03xxxxxx` = IWRAM.

**Status:**
- **Provenance:** every address, value and meaning below was found by the user through play and
  memory searching, without decompiling or reverse engineering the game. They work well enough
  for a playthrough, but any of them may be a copy, a coincidence, or only right in some
  situations. The meanings are guesses, and so are the "ready" values.
- Every address below comes from the original script (Ver. 20250607) and is **UNVERIFIED**:
  phase 2 checks each one with a savestate, a memory read and a screenshot, and finds which
  copy of a value the game actually reads.
- When an entry is confirmed, move it to "Confirmed", with how it was checked.
- Experiments go in [findings.md](findings.md).

Second opinions from outside (EU CodeBreaker codes, Zero 3 decomp): [sources.md](sources.md).
They agree with the script on the sub-tanks (`0x020366BC`) and the recipe base (`0x02035900`),
and add new candidates: HP `0x020366A4`, lives `0x02035910`, invincibility `0x02036694`.

## Confirmed

| Address | Size | Meaning | How verified |
|---|---|---|---|
| `0x02035918` | u32 | **In-game time (IGT)**, frames (60 per second) | 2026-12-21: value 208919 = 58:01.98 matches the save slot's 00:58'00; bus-write watch: one writer (PC `0x0811310A`), +1 per frame (findings.md) |
| `0x02035918` (cont.) | | IGT **stops** in the pause menu, during death/respawn, the teleport/stage load and at the title (soft reset); **keeps counting** in dialogue and on the area map | Timelines, findings.md entries 3–6 |
| `0x02035910` | u8 | **Lives** | 2 → 1 after a death (HP written to 0), findings.md entry 4 |
| `0x02036600` | entity | **Zero's entity** (Zero 3 decomp layout: +0x0C mode[4], +0x54 pos x/y Q8, +0x5C velocity) | pos x grew while walking right; header links/onUpdate match the Z3 layout (findings.md entry 3) |
| `0x0203660C` | u8 ×4 | **Zero's mode** (entity +0x0C): `01 00 00 01` free; `01 09 01 00` dialogue; `01 0A 02/03/04 xx` teleport in/out; `01 04 02 03` dying | Timelines |
| `0x020366A4` | u8 | **HP** (entity +0xA4); 0x10 = full in this save | Writing 0 kills Zero; respawn sets it back to 0x10 |
| `0x0202F610` | u8 ×4 | **GameState mode** (Z3 layout). `00 04 00 00` = free play (stage or base); `01 01 01 00`/`01 02 01 00` pause menu; `00 06 00 01` unpausing; `00 04 02 01` dialogue; `00 04 02 04` operator; `00 04 02 05` area map; `03 02 01 00`/`03 02 03 00` map menus; `03 03 00 00` transfer; `00 04 02 07/08` teleport; `00 03 00 00` respawn reload | Timelines. **Stale** at the title: not reset by a soft reset, so it must be combined with the IGT rule |
| `0x0202E914` | u8 | `0x08` while paused, `0x20` briefly during the teleport | Timelines |
| `0x0202E910` | u8 | **Stage ID**: 0x11 = base, 0x08 = Cold Sleep Facility (凍眠設施) | Changed 0x11 → 0x08 on entering that stage |
| `0x020366C0` | u8 | **Weapon type** (entity +0xC0): 1 = Z-Saber, 2 = bare Z-Knuckle, 3–7 = stolen weapon types | Writing 3/3/item 1 (+E6 FF, FA 3, DF 2) gave a working shot weapon; SELECT discarded it and the game wrote 2 back (findings.md entry 5) |
| `0x020366C3` | u8 | **Weapon item**; the game writes 0 when the weapon is discarded | Same |
| `0x020366DF` | u8 | **Attack type** (was 1 in this save; 2 = type C) | With 2, R toggles `0x020366E0` |
| `0x020366E0` | u8 | **Type C switch**, toggled by R | 0 → 1 on R |
| `0x020366FA` | u8 | **Weapon display**: 2 after a discard, = type while a weapon is held | Same |
| `0x02036700` | u8 | Was "weapon ready 0": it is part of Zero's mode mirror (`0x020366FC–0x02036700` follow the mode bytes); 01 free, 00 in dialogue, 03 while firing | Timelines + shot test |
| `0x0203A4D4` | u8 | **Boss invincibility timer** (boss entity, 0x10 before its HP): the game sets 90 on each hit and counts it down (it pauses during some boss moves); the boss can't be hit while it is not 0 | 2026-12-21, user's `boss_low` state, the first stage's boss (HP written back to 64), B pressed every 10 frames for 6 s: limit off → 4 hits, 60 → 6, 30 → 8 (findings.md) |
| `0x0203A4E4` | u8 | **Boss HP**: 64 = full (first stage's boss), 1 in `boss_low`; 0 starts the defeat | Same; 1 → 0 on the killing hit |

### Object lists and stage start (2.0, details in findings.md)

| Address | Meaning |
|---|---|
| `0x0202FE48` | List of weapon objects (+0A free slots, +10 first free, +14 first, +18 last); pool `0x020379B0`, 24 slots of 0xEC |
| `0x0202FE98` | List of enemies; pool `0x03004B80`, 18 slots of 0xC4 |
| `0x0202FEC0` | List of the enemies' shots; pool `0x03003920`, 24 slots of 0xC4 (+0x54/+0x58 position, +0x5C/+0x60 speed, +0x74 hit data) |
| `0x0202E912` | Checkpoint. Any stage in a test: stage to `0x0202E910`, checkpoint here (0 always exists), then 0x300 to `0x0202F610` |
| `0x0203660D` | Zero's mode, second byte: 04 = being hit (17 frames), or dying when `0x0203660E` is 02 |
| `0x06010000` + tiles 0x30-0x4F, 0x90-0xB7 | Sprite memory the game left alone in all 50 places checked |

## DS: Zero 4 in Rockman Zero Collection / Mega Man Zero Collection

Found and checked 2026-12-23 in BizHawk 2.11.1 (findings.md). Addresses are on the `ARM9 System Bus`.
US address = J address - `0x1D00`, except the weapon colors and the game code (same in both).
Zero 1-4 share one game code, so the script also checks three objects that only Zero 4 has at these places.

| What | GBA | DS J |
|---|---|---|
| Game code (RAM header copy) | 080000AC | 027FFE0C: B6ZJ / B6ZE |
| In-game time (u32) | 02035918 | 02149F44 (lives at -8, recipes at -0x18, as GBA) |
| Game mode, 00 04 00 00 = play | 0202F610 | 02147094 |
| Stage, 0x11 = base | 0202E910 | 021452E8 (seen: 0x11 base, 0x01 first stage, 0x0D final area) |
| Zero's object | 02036600 | 0214E7C4 |
| Weapon objects | 020379B0, 24 x 0xEC | 0215211C, 24 x 0xFC |
| Enemy objects | 03004B80, 18 x 0xC4 | 02149FF8, 18 x 0xD4 |
| Boss objects | 0203A440 | 0214EAA8, 5 x 0xF4; first boss uses the last one, 0214EE78 |
| Weapon colors (sprite palette 2) | 03002D00 | 020349F4 (whole sprite palette buffer 020349B4) |

### Object layout: same fields, same order; extra bytes push later fields
| Field | GBA | DS |
|---|---|---|
| kind, id, flags | 08 09 0A | same |
| mode | 0C | 10 |
| slot ID | 1C | 20 |
| position x/y, speed x/y | 54 58 5C 60 | 60 64 68 6C |
| hit body, opponent | 74, 80 | 84, 90 |
| invincibility, HP | 94, A4 | A4, B4 |
| override flags, damage, element | AA AB AC | BA BB BC |
| Zero: tanks, weapon type/sub/item | BC, C0 C1 C3 | CC, D0 D1 D3 |
| Zero: attack, switch, ammo, display, ready | DF E0 E6 FA 100 | EF F0 F6 10A 110 |
From +0x74 on, everything is +0x10. Hit data pointers are 0x02xxxxxx (RAM), not ROM.

### DS: for the visible traits (2.0)
Checked 2026-12-24 in the running game, J and US (findings.md). J addresses; US = J - 0x1D00 for the data of the running game. The program code,
tables and hit data listed here are at the same address, except the dust's function (check others before using them).

| What | GBA | DS J |
|---|---|---|
| Object lists (same header as GBA) | 0202FE48 | weapons 021480D0, bosses 021480FC, enemies 02148128, enemies' shots 02148154, effects 02148180, solid 021481AC |
| Pools of the last kinds | | enemies' shots 0214AEE0, 24 x 0xD4; solid objects 0214FCAC, 22 x 0xD4 |
| Object fields 0x10-0x25 | 0C 14 20 22 24 25 | 10 18 28 2A 2C 2D (mode, update, tile offset, palette, angle, layer) |
| Object fields 0x28-0x73 | | +0xC (owner of the draw data 28 -> 34, draw 38 -> 44, sprites 3C -> 48, tile 48 -> 54, size 50 -> 5C) |
| Solid object: flag in +0x0B, shape, box | 8, 26, 30 | 0x10, 30, 3C |
| Free an object; a function that only returns | 080055A5; 080055C1 | 0200E8B9; 0200E8DB |
| Draw: normal, turned, scaled | 0800033D, 08000409, 08002E69 | 0200AD9D, 0200AF75, 0200B375 |
| Effects: pool; the dash dust (ID 5), its update function | 03005950, 64 x 0x84; 080D1DD1 | 0214C2C0, 64 x 0x94; 020A9C95 (**US 020A98CD**) |
| Weapon functions: table[id] -> start, main, end | | 020FBE4C; shield 02186801, thrown weapon's end 02189FB9 |
| Shield start: "owner" with this shield, items 0-4 | in ROM | 021901AC 021905E8 021901C4 02191850 02190DA8 |
| Shield colors, items 0-4 | in ROM | 0224489C 0223FCDC 0224CA68 0226162C 02244F1C |
| Sprite pictures | 06010000, 32 bytes per tile | 06400000, 128 bytes per tile number; **single-byte writes are ignored** |
| Zero's picture, the blade's | tiles 00, 60 | 00, 2B (0x2B tile numbers each) |
| Tiles nothing uses | 30-4F, 90-B7 | 3A0-3FF (stages 1-15, five bosses) |
| Sprite color rows (loaded once per part of a stage: give back what you take) | dash shadow 12; never on the screen: 3, 1 (1: shots of five guns); 4, 6, 7 used in most stages | dash shadow 6, effects 3 (always on), HUD 8; free: 9 (never seen), 1, 4, 11, 14 (rarely used) |
| Picture slot of an animated object | | +0x0B bit 4, and u16 +0x26; blades use slot 0x182 = tile 2B, a floating shield 0x181 = tile 13 (0x18 tile numbers each) |
| Stage blocks (kind 15 = a bar to hang from). In stage 4 every x is 0x3C0000 px too large; the game uses only the low 16 bits | 02000C68 | 02117E14 (pointer), camera y 02117E28, blocks 02118444 |
| Zero: weapon types whose pictures are loaded, for the main and the sub weapon (u8 each) | 020366F8 | 0214E8CC (Zero +0x108) |
| Enemy: status, bits 4-5 (1 shocked, 2 burning, 3 frozen) | +0x97 | +0xA7 |
| Weapon colors on the screen | 05000240 | 05000240: the buffer is copied to it before the script runs, so the script changes both |
| Held buttons (u16) | 0202E914 | 021452EC |

## Card Key thrust and the held weapons' pictures

Found 2026-12-25 for the shuffle (findings.md), checked in the game on all three. Offsets are in the object.

| What | GBA (J and US) | DS (J and US) | Steam |
|---|---|---|---|
| Thrust object: ID 0x30, mode 01, step (0 = 4 frames out, 1 = 5 frames) | +0C, +0D | +10, +11 | +18, +19 |
| Its own timer; the thrust ends when it is 5 | +12 | +16 | +1E |
| Frames left of Zero's animation picture (u16) | Zero +72 | Zero +7E | Zero +C2 |
| Picture sheets of the held weapons (offset table and parts) | `0x088AD420`, `0x088AD964`, `0x088AED78`, `0x088AEF88`, `0x088ADEE4` | `0x02243FE8`, `0x02247268`, `0x0225FC8C`, `0x02262218`, `0x0225D2D4` | same as DS, all moved by one constant; the Card Key's thrust points to the third one |
| Explosion: the game's common effect sheet, pictures 5, 6, 7, 10, 11, always loaded | `0x08C1C3E0`, tile word `E8C6` | `0x02270620`, tile word `889F` | tile word `889F` |
| Z-Saber's crescent for Wave: picture sheet, its picture 9; pixels, 832 bytes, always there | `0x088ACB0C`; `0x08933E80` | `0x02233624`; `0x022329F8` | the same numbers as on DS, moved by a constant that is found from the swing's own sheet; drawn by `0x140505AB0` |

Tiles and colors of each weapon: table `PICTURES` in lua/z4dd.lua. In the last sheet the DS and Steam picture numbers are one higher.

## Scenes (GBA; DS: runner `0x021452F8`, message box `0x0214649C`, buttons `0x020335B4`; Steam: `0x1423FE6D0`, `0x1426377F0`, `0x14256DDC0`; details in findings.md)

| Address | Meaning |
|---|---|
| `0x02000760` | Held buttons as read (+4 newly pressed); works in scenes too |
| `0x0202E920` | Plays a scene: +02 bit 0 on, +0C current command (8 bytes each, in ROM), +D4 frames to wait, +148 buttons pressed for Zero (0x8000 = none) |
| `0x0202E918` | Bit 0x80: the game's own skip with Start is allowed |
| `0x0202F388` | Message box: +02 state shown to the scene, +0C kind (1, 2; 0 = none), +0D step, +10 opening/closing, +1C this page, +20 next page |

## The Card Key's door (`OPEN_CARD_DOOR`, GBA J and US)
| What | Where |
|---|---|
| 1 = unlocked, only in stage 8 (other code uses the byte for other things) | `0x0202DADB` |
| The door: solid ID 0x04, +10 = 7, at (3848, 936). +0D: 0 ready, 3 locked; +0E, +0F its steps | object list |
| The room behind it: door +10 = 0 at (4808, 776), sub-tank (solid ID 0x3B) at (5000, 776) | |
| A stage's objects: lists of x, y, type (u32) and types of 8 bytes (kind, ID, parameter), by stage | `0x0883C9F0`, `0x0883C9A8` (J) |

## Switches and vines (`ANY_ATTACK`)
Solid objects (list and slots: "Object lists" above). J addresses; GBA US is the same, DS US is 0x1D00 lower.

| What | GBA | DS | Steam |
|---|---|---|---|
| Hit result word of an object: 0x01 hit, 0x08 touched by an attack without effect, 0x20000 grabbed by the empty Z-Knuckle. 0x04 (touched by Zero) stays set after he left | +88 | +98 | +F0 |
| Switch: solid ID 0x45, stage 14; its number (0 up, 1 down, 2 left, 3 right) | +11 | +15 | +1D |
| Switch: 1 = pulled now; it moves 12 pixels and stays | +B4 | +C4 | +128 |
| Things done, one bit each, for this stage / for the save. Switch: bit 0x4A + number | `0x0202E8B4`, `0x02035880` | `0x02145260`, `0x02149EAC` | `0x1423FEDDC`, `0x1425215D4` |
| Vine stalk: solid ID 0x2E, stage 6; its HP (255; cut at 249 or less) | +A4 | +B4 | +118 |
| Vine: 0 whole, 1 in the hand, 2 burning, 3 cut (grows back), 4 gone | +10 | +14 | +1C |

Places of the switches: up 3424,120; down 3535,3000; left 304,1560; right 6655,1560; the room in the middle: 3480,1583.

## TODO: from the original script, unverified

"Use in script" says how the old script uses the address.
Size: `u8` unless noted (the script reads and writes bytes, except the timer).

### Zero's weapon (runtime, around `0x020366C0`)

| Address | Size | Meaning (script comment / inferred) | Use in script |
|---|---|---|---|
| `0x020366C0` | u8 | **Main weapon type**: 3–7 = Z-Knuckle weapon types ([weapons.md](weapons.md)); 2 = bare Z-Knuckle? 1 = Z-Saber? | Written with the rolled type on each roll / switch / when the game changes it |
| `0x020366C1` | u8 | **Sub weapon** ("always zero knuckles") | Written = current main type every frame ("sync main/sub") |
| `0x020366C3` | u8 | **Weapon item** within the type | Written with the rolled item |
| `0x020366DF` | u8 | **Attack type**: 0 = A, 1 = B, 2 = C | Forced to 2 (type C) every frame |
| `0x020366E0` | u8 | **Type C switch**: 0 / 1, chooses which of the two rolled weapons is active | Read; a change that lasts > 0.1 s re-applies the weapon |
| `0x020366E6` | u8 | **Ammo / uses left** of the stolen weapon | Forced to `0xFF` every frame |
| `0x020366FA` | u8 | **Weapon display** (HUD icon type?) | If it shows 2 (bare hand) while a weapon is set, written with the weapon type |
| `0x02036700` | u8 | **Weapon ready 0**: part of the weapon's action state | Reset per type after a throw / for cooldown (table below) |
| `0x02036701` | u8 | **Weapon ready 1** | Same |
| `0x02036702` | u8 | **Weapon ready 2** | Same |

`reset_weapon(type)` writes these values to ready0/1/2. `--` = not written.

| Type | ready0 | ready1 | ready2 | Cooldown trigger (when `Cooldown_Boost`) |
|---|---|---|---|---|
| 0x03 shot | -- | 03 | -- | ready1 == 02 |
| 0x04 shield | 01 | 02 | 01 | (none) |
| 0x05 throw | 01 | -- | -- | ready0 == 03 |
| 0x06 thrust | 01 | 04 | 00 | ready1 == 02, then reset after 10 frames |
| 0x07 slash | -- | 03 | -- | ready1 == 02 |

The script keeps commented-out older variants, for example shot `01 03 00` and thrust `01 04 01`.
So these values were found by trial; their meaning is unknown.

### Save / progress data (around `0x020358xx` and `0x020366BC`)

| Address | Size | Meaning (script comment / inferred) | Use in script |
|---|---|---|---|
| `0x02035900` | u8 ×7 | **Recipes / parts**: low nibble = recipes (`0x0F` = all), high nibble = parts (`0xF0` = all) | `Free_Recipe` ORs `0x0F` and `Free_Part` ORs `0xF0` into all 7, every frame |
| `0x020358CA` | u8 | **S-Crystals** in the low 4 bits (J); US: `0x020358DC` | Trade code + parts list |
| `0x020366BA` | u16 | E-crystals | Pause menu (542, 9999) |
| `0x020366C7` | u8 | Difficulty: 0 normal, 1 hard, 2 ultimate, 3 easy | Game code (0803A6DC, 0811F3AC) |
| `0x020366F0` | u8 | **Cyber-elf level** 0-7 (highest level reached) | Pause menu + game code |
| `0x020366F1`-`F3` | u8 x3 | Level set for nurse / animal / hacker | Pause menu |
| `0x020366F4` | u8 | Capacity, +1 per mission up to 8. Not a limit: more in total only costs points on the result page (user) | Pause menu + game code (0802A63E) |
| `0x020366F5` | u8 | Which name the elf got, 0-5; `0xFF` = no elf yet | New game + handover |
| `0x020366BC` | u8 | **Sub-tank 1** ("兩個S水晶E罐": one of the two bought with S-crystals?) `0xFF` = not owned, `0x20` = full | Refilled to 0x20 in the base |
| `0x020366BD` | u8 | **Sub-tank 2** (the other S-crystal tank?) | Same |
| `0x020366BE` | u8 | **Sub-tank 3** ("地下樹海E": the sub-tank from the 地下樹海 (underground forest) stage?) | Same |
| `0x020366BF` | u8 | **Sub-tank 4** ("凍眠設施E": Hibernation Chamber, normally from a card / Ice Wolf) | `Free_IceWolf_Subtank`: `0xFF` → `0x00` (owned, empty); refilled in the base |

Questions:
- Which of these are save copies and which are runtime copies? Does the game read them live?
- `0x02035900`/`0x02035918` look like part of one save struct. Find its start and size.

### Stage / scene

| Address | Size | Meaning (script comment / inferred) | Use in script |
|---|---|---|---|
| `0x0202E910` | u8 | **Stage ID** ("Stage_modifier"); `0x11` = base (Resistance base / trailer) | Sub-tank refill when == 0x11 |
| `0x0202E8E8` | u32? | **Stage timer** (alternative to IGT, from a comment) | Not used |

### Boss

| Address | Size | Meaning (script comment / inferred) | Use in script |
|---|---|---|---|
| `0x0203A4D4` | u8 | **Boss invincibility timer** after a hit, frames, normally 90 | Clamped to `invinci_limit` (60) every 5 frames |

Confirmed for the first stage's boss (moved to "Confirmed"). Still open: whether every boss uses
this slot. In that stage, before the boss door, the byte stayed 0.

## Suspend rule (draft from phase 2)

Write (weapon, ammo, mode bytes) only on a frame where:
1. IGT `0x02035918` advanced by exactly 1 since the last frame (rules out title, pause, death,
   teleport/load, and a savestate/save load, which jumps it), **and**
2. GameState mode `0x0202F610` = `00 04 00 00` (rules out dialogue, operator, area map, menus;
   IGT runs during those), **and**
3. Zero's mode `0x0203660C` byte 1 is not `0x04` (dying), `0x09` (dialogue) or `0x0A` (teleport).

The countdown can count frames where IGT advanced (decide in phase 3 whether dialogue counts).
Checked 2026-12-21 (first stage's boss, findings.md): IGT stops through the boss door, the WARNING
intro, the killing hit, the explosion, the results screen and the cutscene after it, so rule 1
already suspends all writes there. Still unchecked: cutscenes inside other stages.

## Roll timer rules (one rule for RM11, Z4DD and IHX, decided 2027-01-01)

The countdown counts only while the player can really play: the in-game time runs, the game mode is free play and Zero can be controlled.

- **Counts:** free play in a stage, walking around in the base, and while Zero is hit (17 frames; mode byte 04 with 00 or 01 after it and HP left).
  Nothing is written during a hit: a draw that falls into it waits until he can move, and the next one still comes on time.
- **Waits:** title, loading and teleport, pause menu, boss doors, WARNING, the scene after a boss, the result page.
- **Waits, too (`PAUSE_IN_TALK`, on by default):** dialogue, operator, area map.
- **Waits while Zero is dead,** until he can be controlled again (about 6 s). A killing hit (HP 0) waits from its first frame.
- After a wait it goes on with the seconds that were left: no restart, no extra draw.
- After a death or in a new stage Zero gets the drawn weapon back.
- While it waits, the overlay's bar is grey and says 暫停 / paused above the seconds.

## Needed, not found yet (phase 2: when every-frame writes must stop)

| What | Why |
|---|---|
| Game mode / scene: title, menus, in stage, base | Gate all writes; the old script only checks `IGT ~= 0` |
| Pause menu open | Stop the countdown, don't fight menu code |
| Cutscene / dialogue active | Suspend writes |
| Stage transition / loading | Suspend writes |
| Player HP / death / respawn | Suspend during death; decide what a respawn does to the weapon |
| Boss intro / defeat | Suspend (MM11 lesson: writes during the boss-defeat scene broke it). **Done:** IGT stops there (findings.md) |
| Results screen | Suspend |
| Mission select / base vs. stage | Out-of-stage housekeeping (sub-tank refill) |
| Weapon pickup in progress | The old script waits `buffer` s after the weapon changes |
| Enemy weapon table in ROM (names, item counts) | Check that the weapon list is complete |

## Steam: Zero 4 in Mega Man Zero/ZX Legacy Collection

Found and checked 2026-12-24 (findings.md). Fixed addresses in MZZXLC.exe, the same in the Japanese and English editions.

| What | Address |
|---|---|
| In-game time (u32) | 14252166C (lives at -8, recipes at -0x18, as GBA and DS) |
| Game mode, 0x400 = play | 14251DEF0 |
| Stage / checkpoint | 1423FE6C0 / +2 |
| Zero's object | 142541100 |
| Weapon objects | 142541460, 24 x 0x198 |
| Boss objects | 142543AA0, 5 x 0x188; bosses use the last one, 1425440C0 |
| Enemy objects | 142564A50, 18 x 0x158 |
| Sprite colors | 1426342F0 + 0x20 x slot; the weapon object has its slot (1 or 2) at 3B |

| Field | Offset |
|---|---|
| kind, id, flags, mode, slot ID, color slot | 10 11 12 18 30 3B |
| picture data pointer | 70 (color copies up to 0x18000 before it) |
| position x/y, speed x/y | A0 A4 A8 AC |
| hit body, opponent | C8, E0 (8-byte pointers) |
| invincibility, HP | FC, 118 |
| override flags, damage, element | 11E 11F 120 |
| start height of Lamp Burner, Bend Laser | 130, 140 |
| Zero: tanks, weapon type/sub/item | 130, 134 135 137 |
| Zero: attack, switch, ammo, display, ready | 153 154 15A 16E 174 |

### Steam: for the visible traits (2.0, read offline; lists, floors, block kinds, camera and buttons checked in the game)

| What | Address |
|---|---|
| List headers, 0x40 bytes each: Zero, weapons, bosses, enemies, enemies' shots, effects, solid objects | 14251EF00 EF40 EF80 EFC0 F000 F040 F080 |
| In a header: pool, kind, slot size, slots, free slots, first free, first object, last object | +00 u64, +08 0A 0C 0E u16, +18 20 28 u64 |
| Free this object (update function) | 140507A10 |
| Do nothing (only a return) | 140507A3B |
| Normal draw function | 140505AB0 |
| Stage width, then the block numbers from +4 (u16) | 1425E8E20 |
| Pointer to the kinds of the blocks | 1425E87E0 |
| Camera x, y | 1425E8800, 1425E8804 |
| Sprite pictures: *(*(142A00A40) + 50) + 400000, 128 bytes per tile, places as on DS (weapon 13 or 2B, free 3A0-3FF) | 142A00A40 |
| Damage: power x table[armor kind][element] / 4 (u32 each); its routine | 141C9BCA0; 140375320 |
| Effects: pool; dash dust (ID 5), its update function | 142568140, 64 x E8; 1401287D0 |
| Held buttons, newest of a list with one u16 per frame (Zero +250), bits as on GBA: right 10, left 20, up 40, down 80 | 142541350 |

| Object field | Offset |
|---|---|
| next, previous object | 00, 08 |
| flags (GBA 0B), mode | 13, 18 |
| update function | 20 |
| tile add, color add, angle, layer | 38 3A 3C 3D |
| solid flags, parent, solid box (from the update loop / a platform; flags are a guess) | 40, 48, 58 |
| draw function, sprites, position pointer | 68, 70, 78 |
| shape, tile, mirror x/y, frame | 80, 84, 88 89, 8A |
| hit data, second hit data, position pointer | C8, D0, D8 |
- `0x020303DC` u8 step of the result page (0 not counted yet, 1 loading, 2-5 on screen, 6-7 closing, 8 over), +1 its line. Verified J + US, 2026-12-28; the rest of the page: docs/findings.md.
