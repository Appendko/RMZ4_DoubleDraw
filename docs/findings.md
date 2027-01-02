# Findings log

Experiments in date order: action, expectation, result, conclusion. Addresses confirmed here
move to [memory_map.md](memory_map.md) "Confirmed".

## 2026-12-21: the user's save loads in mGBA

- **Action:**
  - Copied `emu/rom/Rockman Zero 4(J).zip` and `.sav` to `emu/test/` (MD5 of the save copy =
    original, `b3e3434e...`).
  - Opened the copy in the mGBA dev build, pressed Start, then A on "つづきから".
- **Expectation:** the save is a valid 8 KiB EEPROM image in mGBA's format.
- **Result:**
  - The title menu showed "つづきから" (Continue) preselected, and "ミニゲーム" unlocked.
  - The load screen: slot 1 Level B 00:58'00, slot 2 Level S 00:01'41, slot 3 Level A
    00:01'25, slots 4–5 empty.
  - No slot was loaded. The original save is unchanged (same MD5, date 2026-08-23).
- **Conclusion:**
  - The save works in mGBA.
  - The raw file stores the text "INTI" byte-reversed ("ITNI", 8 copies). mGBA reads this byte
    order correctly; how other emulators store it was not checked.
  - For BizHawk, a `.SaveRAM` would have to be made (not done).

## 2026-12-21: BizHawk bridge, save slot 1 in the base, first address checks

- **Action:**
  - Built the BizHawk SaveRAM from the test `.sav` (padded to 128 KiB + footer).
  - Launched EmuHawk with the bridge, then pressed Start, A (Continue), A (slot 1), A (はい).
  - Saved `work/bizhawk/State/cc_base_slot1.State`: Zero in the base next to Ciel.
- **Expectation:** the save loads; the script's base/IGT addresses show matching values.
- **Result:**
  - The save loads in BizHawk.
  - In the base:
    - `0x0202E910` = `0x11`;
    - IGT `0x02035918` = `0x33017` = 208919 frames = 58:01.98 (the slot shows 00:58'00);
    - HP `0x020366A4` = 16;
    - lives `0x02035910` = 2;
    - sub-tanks `0x020366BC..BF` = `ff ff 20 20`;
    - recipes `0x02035900..07` = `44 44 00 88 00 22 00 00`;
    - main weapon `0x020366C0` = 1, item `0x020366C3` = 0.
  - A bus-write watch on the IGT:
    - exactly one writer, PC `0x0811310A` (called from `0x0801DA47`);
    - the value goes +1 every frame.
- **Conclusion:**
  - **IGT `0x02035918` confirmed**: the value matches the save screen, there is one writer, and
    it counts frames.
  - Stage `0x11` in the base matches the script, but it is only one sample: the other stages
    are still to check.
  - The other values are plausible, not yet confirmed.

## 2026-12-21: entering a stage from the base (timeline)

- **Action:** `tools/timeline.py` prints every change of a set of state bytes. From
  `cc_base_slot1`: walk to the transfer pad, UP (talk), A (operator), A (area map), LEFT, A, A.
  Saved `cc_stage08_start2.State` at the start of the Cold Sleep Facility.
- **Expectation:** a game-mode byte that separates free play, dialogue, menus and the teleport.
- **Result:**
  - GameState mode `0x0202F610` (Zero 3 decomp layout) went `00 04 00 00` (free) → `00 04 02 01`
    (dialogue) → `00 04 02 04` (operator) → `00 04 02 05` (area map) → `03 02 01 00` /
    `03 02 03 00` (map menus) → `03 03 00 00` (transfer) → `00 04 02 07` / `00 04 02 08`
    (teleport) → `00 04 00 00` in the stage.
  - Stage `0x0202E910`: 0x11 → 0x08. Music `0x0203D520`: b0fb → b442 → 5080.
  - IGT counted during dialogue and the area map, and stopped during the teleport and load.
  - Zero's entity is at `0x02036600` (mode `0x0203660C`: `01 00 00 01` free, `01 09 01 00`
    dialogue, `01 0A xx xx` teleport). `0x020366FC–0x02036700` mirror the mode bytes.
  - `0x0202ED98` and `0x0202DBF8` are 1 in dialogue; ED98 also stays 1 for ~180 frames after
    entering the stage.
- **Conclusion:** `0x0202F610` = `00 04 00 00` marks free play. The old "ready0" byte
  `0x02036700` belongs to Zero's mode mirror, not to the weapon.

## 2026-12-21: death and respawn, pause

- **Action:** from `cc_stage08_start2`, wrote HP `0x020366A4` = 0 and recorded. Then pressed
  START twice (pause, unpause).
- **Expectation:** Zero dies, a life is used, IGT stops.
- **Result:**
  - Zero mode → `01 04 02 03` (dying); GameState → `00 03 00 00` for ~20 frames (reload), then
    `00 04 00 00`; HP back to 0x10; respawn at the stage start (screenshot); lives
    `0x02035910` 2 → 1; IGT stopped ~380 frames, from the death until the respawn.
  - Pause: GameState `01 01 01 00` → `01 02 01 00`, `0x0202E914` = 0x08 and `0x0202F614` =
    0x08/0x10, IGT stopped. Unpause: `00 06 00 01` for ~17 frames, then `00 04 00 00`.
- **Conclusion:** lives confirmed. Death and pause both stop IGT and leave free play.

## 2026-12-21: weapon bytes by memory write, Type C, discard

- **Action:** from `cc_stage08_start2` (Z-Saber equipped: `0x020366C0` = 1), wrote type
  `0x020366C0` = 3, sub `C1` = 3, item `C3` = 1, ammo `E6` = 0xFF, display `FA` = 3, attack type
  `DF` = 2. Pressed B, then (from a fresh load) L, R, SELECT.
- **Expectation:** Zero holds the shot weapon 0x0301 and fires it.
- **Result:**
  - B fired a shot (screenshots `work/shots/wep_fire1/2.png`). During the shot `0x02036700` =
    3 and `0x02036701` = 3; `0x02036700` went back to 1, `0x02036701` stayed 3.
  - L: no change. R: `0x020366E0` 0 → 1 (Type C switch).
  - SELECT: the weapon was discarded (falls and explodes); the game wrote type 2, item 0,
    display 2.
- **Conclusion:** type/item/display/attack type/Type C switch behave as the script assumes.
  SELECT-discard is one of the "game drops the weapon" cases the randomizer must undo.

## 2026-12-21: soft reset to the title

- **Action:** from `cc_stage08_start2`, held A+B+START+SELECT.
- **Result:** the game reset to the intro (screenshot `work/shots/title.png`). IGT stopped.
  GameState `0x0202F610`, Zero's mode, HP and weapon bytes all kept their old values (stale).
  An IWRAM diff (title vs stage vs base) found no clean scene byte, only sprite/OAM tables.
- **Conclusion:** at the title, the stale GameState still says free play, so the IGT rule is
  needed (memory_map.md "Suspend rule").

## 2026-12-21: TASVideos JP movie played back in BizHawk (desync)

- **Action:** downloaded Iriasu's JP Hard Mode TAS (tasvideos.org/652S, `rmz4_hardmode.vbm`,
  VBA-rr, 233751 frames) into `work/tas/` (not in git). The movie starts from SRAM: a gzip block
  at 0x100; the 8 KiB EEPROM sits at offset 8761 in it (same layout as the user's `.sav`).
  Input data at 0x3AA, u16 per frame (bit 0 A … bit 9 L). Built the BizHawk SaveRAM from that
  EEPROM (`emu.launch(..., sav=...)`) and fed the inputs with the new bridge command
  `play <file> reboot [offset]`.
- **Expectation:** the run stays in sync at least to the first boss.
- **Result:** offset 0 loads the wrong slot (BizHawk shows the load screen later than VBA).
  Offsets 4–60 all start the Hard Mode new game correctly, and all give identical states,
  because the whole tape shifts together. In the intro stage it falls out of sync within
  ~1000 frames: Zero dies repeatedly ("MISSION FAILED").
- **Conclusion:** VBA-rr and BizHawk's GBA core differ in lag frames/timing, so the movie
  can't reach a boss without per-section resync work. Not worth it; boss savestates need to
  come from play. The `play` command stays (useful for replaying our own recorded inputs).

## 2026-12-21: phase 3 rewrite (lua/z4dd.lua) live in BizHawk and mGBA

- **Action:** offline tests `lua tests/test_z4dd.lua` (50 checks, fake mGBA + BizHawk, fake
  memory; a deliberately broken copy fails 21). BizHawk: from `cc_stage08_start2`, `dofile`
  of the script inside the bridge, PERIOD = 5; pressed B, waited 5 s, R, SELECT. mGBA: loaded
  at the title, then faked free play (game mode `00 04 00 00`, IGT +1 per frame by a callback).
- **Expectation:** weapons written only in free play; roll every PERIOD; R and SELECT handled.
- **Result:**
  - BizHawk: first pair 0306/060A, weapon 1 written on the first play frame (type/sub 03, item 06), then rolled
    to 0303/0507 after 5 s); the shot fired; R → slot 2 after 0.1 s (type 05 item 07); SELECT →
    the game wrote 02/00, the script put the weapon back ~0.5 s later. Stream and text files
    correct.
  - mGBA: at the title (IGT stopped) nothing written, scene "stopped"; in faked play the
    weapon was written, attack type 2, roll after 3 s. `script.dir`, `console:log` and the
    "shutdown" callback name were accepted.
  - BizHawk on-screen text (`gui.text` from `event.onframeend`): not visible in
    `client.screenshot` output. Unverified whether it shows in the window.
- **Conclusion:** the rewrite works in both emulators. Still unverified: boss invincibility
  (needs the user's boss savestates), on-screen text in BizHawk.

## 2026-12-21: weapon pictures captured; IDs and names checked against two wikis

- **Action:**
  - Made `cc_red_stage08.State` (plain red Zero, no chip effects, Cold Sleep Facility start)
    from the cleared slot 1 of the TAS movie's save.
  - `tools/capture_weapons.py`: BizHawk with a config that hides BG0-3 (mGBA core settings
    DisplayBG0-3; writing DISPCNT or palette RAM from Lua had no effect, the game rewrites
    them), weapon written by memory, B held 16 frames, 48 screenshots per weapon.
  - Pause menu with each weapon equipped: read the game's Japanese name of all 54.
  - Downloaded the weapon pictures of MMKB and Ainamk Wiki (work/wiki/, not in git) and
    compared them with our captures, by ID.
- **Expectation:** each ID shows the weapon of its name.
- **Result:**
  - All 54 IDs match both wikis' pictures (work/wiki/compare0-2.png).
  - Item 0x0C of type 5 is ミニクラバーンR (red), 0x0D is ミニクラバーンB (blue). The old
    script had the English names of these two swapped (its GIFs for both were the same
    picture).
  - The black backdrop is safe to key out: no object palette in the capture state contains
    pure black (index 1-15).
  - The user's own save has Zero in gold with a ring. The user explained (2026-12-21): the
    gold colour is the chip "strongest" (最強); the ring is the cyber-elf, which goes away
    when all 3 cyber-elf levels are set to zero. Writing 0 to `0x020366F0` or `0x020366F5`
    (EU CodeBreaker "elves") and respawning did not remove it, so the elf levels are
    elsewhere (not searched).
- **Conclusion:** weapon IDs, Japanese names and pictures are verified; names fixed in
  lua/z4dd.lua and data/weapons.tsv.

## 2026-12-21: still frame per weapon picture (phase 4)
- **Action:** chose by eye the still frame for all 54 weapons (review sheets, even frames),
  then matched every capture frame against the MMKB and Ainamk pictures
  (tools/match_wiki_frames.py: silhouette offset by FFT, then colour score).
- **Result:**
  - MMKB pictures show Zero facing left: they only match when mirrored.
  - Both wikis' pictures match a game frame closely (scores mostly 0.8-1.0), but they are
    edited: the shot or bomb is moved out to the edge of the crop, so the closest frame often
    has the shot far away. The hand picks keep it near the muzzle/hand, better on a card.
  - Ainamk's Iron Pipe shows a full swing arc that our capture never draws (only a small slash).
- **Conclusion:** data/picture_frames.tsv (hand picks; 0600, 0605, 0606, 0607, 0609 taken
  from the wiki match) overrides data/picture_frames_wiki.tsv, which is the default for
  weapons without a hand pick. Comparison sheets: work/wiki/frames_0-3.png.

## 2026-12-21: game code check (phase 5)
- **Action:** read the ROM header game code at `0x080000AC` (4 bytes) in mGBA (`emu:read8`) and
  BizHawk (`memory.read_u8`, "System Bus"), test ROM loaded.
- **Expectation:** `B4ZJ`.
- **Result:** both read `42 34 5A 4A` = `B4ZJ`.
- **Conclusion:** lua/z4dd.lua now checks the code every frame and writes nothing with any
  other game (logs once); offline test added.

## 2026-12-21: boss intro, defeat, results screen and boss invincibility
- **Action:** mGBA with the user's savestates `boss_door` (before the boss door of the first
  stage, stage byte 0x01) and `boss_low` (same boss, boss HP 1). The randomizer ran inside the
  bridge (PERIOD 30). Keys were sent to the mGBA window by `PostMessage` (scripts can't press
  keys in this mGBA build; work/boss/winkeys.py). A frame callback logged IGT, game mode, Zero's
  mode, stage, weapon and the script's scene every frame, and copied `0x02030000-0x0203FFFF`
  every frame for the searches.
- **Expectation:** IGT stops during the boss intro and defeat; `0x0203A4D4` is the boss's
  invincibility timer.
- **Result:**
  - Boss door + WARNING intro: IGT stopped for 323 frames, game mode stayed `00 04 00 00`;
    scene "stopped", nothing written, countdown paused. Play resumed after the intro.
  - Killing hit (`boss_low`): IGT stopped on that frame and stayed stopped through the explosion,
    the white screen, the results screen (リザルト) and the cutscene after it (Zero's mode 09).
    The defeat and results ran normally with the script on.
  - Boss HP is `0x0203A4E4` (64 full, 1 in `boss_low`, 0 on the kill), 0x10 after `0x0203A4D4`.
  - `0x0203A4D4` = 90 on each hit, counting down to 0; no hit lands while it is not 0. With the
    boss HP written back to 64, B every 10 frames for 6 s: limit off → 4 hits (timer runs 94-137
    frames, it pauses in some boss moves), 60 → 6 hits, 30 → 8 hits (the boss died).
  - After walking in from `boss_door`, Zero's shots did not damage the boss (HP stayed 64), so
    the invincibility test used `boss_low` instead.
- **Conclusion:** the suspend rule needs nothing more for bosses; BOSS_INVINCIBILITY works.
  Only the first stage's boss was tested: other bosses may sit in another entity slot.

## 2026-12-22: z4dd.lua in mGBA 0.10.5
- **Action:** mGBA 0.10.5 (release build), test copy of the Japanese ROM and save. The user loaded
  slot 1 (base), then loaded the unpacked release copy `work/release/Z4DD-1.0/z4dd.lua` with
  Tools → Scripting → File → Load script. The user pressed R, fired both weapons and waited
  several 30 s periods. State read through the bridge (started by `dofile` in the same window).
- **Expectation:** same behaviour as in the 0.11 dev build.
- **Result:** the script found its folder without `script.dir`; the overlay file was written
  next to it and updated; weapons written (attack type C, ammo FF); 4 rolls; R switched to
  slot 2 and the game held slot 2's weapon; both weapons fired normally (user).
- **Conclusion:** mGBA 0.10.5 is supported; added to the tested versions.

## 2026-12-22: the title-screen demo counts as play (kept as a feature)
- **Action:** left mGBA 0.10.5 at the title; a frame callback tallied IGT, game mode, stage and
  `0x0202E914` for 7 minutes of intro → title → demo loops; RAM of one demo frame compared with
  15 real-play frames (BizHawk states).
- **Result:** in the attract demo IGT counts and the game mode is `00 04 00 00`, so the script
  sees "play": it writes the weapons into the demo and the countdown runs. `0x0202E914` takes
  many values in the demo (00, 01, 02, 10, 20, ...): it looks like the held keys
  (0x08 = START, as in the pause menu), not a demo flag.
- **Conclusion:** no demo flag found yet. Harmless (nothing reaches the save). The user decided
  (2026-12-22) to keep it as a feature: the demo plays with random weapons, which viewers notice.
  Not listed in the README.

## 2026-12-22: US Mega Man Zero 4 (B4ZE)
- **Action:** mGBA 0.10.5, US ROM (`MEGAMANZERO4`, `B4ZE`, from the user's ROM folder) with the
  user's US save (2021). The user loaded a slot (base). Read the Japanese addresses through the
  bridge. Then z4dd.lua accepted `B4ZE` too; the user loaded the release copy, fired both
  weapons, pressed R, waited for rolls and went into a stage.
- **Expectation:** the user said the original script already worked on the US ROM.
- **Result:**
  - Same values at the same addresses: IGT `0x02035918` +1 per frame, game mode `00 04 00 00`,
    stage `0x11` in the base, HP `0x020366A4` = 0x10, weapon type `0x020366C0` = 1 (saber),
    attack type 1, sub-tanks and recipe bytes plausible.
  - Before the change the script logged "game code B4ZE ...: doing nothing" and wrote nothing.
  - After it: "Mega Man Zero 4 (US) found: running"; 5 rolls, R switched to slot 2 and the game
    held slot 2's weapon (0603), in the base and in stage 02; both weapons fired normally (user);
    overlay file correct.
- **Conclusion:** US supported with the same address table. Not checked on US: boss
  invincibility, death/teleport/dialogue timelines (assumed the same, as all other addresses are).

## 2026-12-22: element icons from Rockman Zero 3
- **Action:** the user's Rockman Zero 3 (J) savestates 1-3 (equipment menu, cursor on the
  thunder, ice and fire body chips) loaded in mGBA from copies (`emu/test/z3/`); native
  240x160 screenshots; the three 16x16 chip cells cut at x 124/140/156, y 96
  (tools/make_element_icons.py --capture).
- **Result:** the cursor draws green marks on the borders of the cells next to the selected
  one; the selected cell itself is clean. Thunder and fire taken from state 1, ice from state 2:
  no green pixels left. The chip interiors are the same in all states.
- **Conclusion:** data/element_chips_z3.png is the source; overlay/img/elements/ replaced (were
  drawn placeholders). Checked on cards.html, overlay.html and deck.html.

## 2026-12-22: Boss timer on other stages; J vs US memory map (static check)

- **Boss invincibility timer (0x0203A4D4), other stages:** not tested by Claude. The user played the old script
  (same address) through the whole game many times without problems: taken as confirmed.
- **J vs US RAM map, checked without the emulator** (`tools/compare_rom_ram.py`): the game's code reaches RAM through
  32-bit constants stored in the ROM, so the same constants in both ROMs mean the same memory map.
  - 3954 distinct RAM-range constants; 3207 appear exactly as often in both ROMs. The differences are values like
    0x0200FFFF / 0x0200F7FF (bit masks and data that happen to fall in the RAM range), not addresses.
  - The script's directly used addresses: 0x0202F610 (gmode) 96/97 uses, 0x0202E910 (stage) 476/477.
    The rest are reached as base + offset, with the same base in both: 0x02036600 (Zero), 0x02035910 (IGT),
    0x0203A0B0 (boss area).
  - Conclusion: J and US share the memory map, which agrees with the in-game US tests.
- **EU (B4ZP):** not checked; needs the ROM. Run the same tool on it; if it matches, enable it in `GAMES` and test in game.

## 2026-12-22: weapon attributes in RAM (damage, element, speed, uses)

- **Action:** with the Zero 3 decomp's `HitboxBody` layout as a guide, fired all 54 weapons in BizHawk and read
  the attack objects (scripts in `work/attr/`); then changed them on the first boss (`boss_low`, HP set to 64, mGBA dev build).
- **Layout (matches Zero 3):** weapon objects sit in a pool, stride 0xEC, seen from `0x02038698` to `0x02038EE4`
  (10 slots seen; the real ends are not known). Dead objects leave old data behind. Offsets in an object:
  - +0x54 position x/y, +0x5C speed x/y (s32, 256 = 1 pixel per frame);
  - +0x74 pointer to the hit data in ROM (damage at +3, element at +5);
  - +0xAA override flags (1 damage, 2 element, 4 attack flags, 8 combo level), +0xAB damage, +0xAC element
    (0 none, 1 thunder, 2 fire, 3 ice), +0xAD attack flags, +0xAE combo level. Flags 4 and 8 are not tested.
- **Wiki check:** power and element agree with the game for 49 of 54. Not fully seen: Met/Lamp/Ice Shield, Electric Rod's
  second hit (4). Different: Lamp has damage 255 in its data (wiki 0); its real effect on enemies is not checked.
- **Damage/element override:** Cannon Buster (8) normally took 4 HP from the boss; set to 1 it took 1, set to 20 it took 10;
  set to fire, the boss recorded a fire hit. A hit on the first frame of a shot still used the ROM values.
- **Slashes:** Iron Pipe always did its normal damage. The game sets the hit data again at each stage of the
  swing, which clears the flags before the hit is checked. Rods: no hit landed in the test, so unknown.
- **Speed:** doubling +0x5C once doubled the speed of 0302, 0305, 0308, 0311, 0505.
- **Uses `0x020366E6`:** shots and throws take 1 per use; 255 never goes down. At 0 a shot weapon stays in hand and a throw
  weapon is replaced by the bare hand. Rods, slashes and Met Shield did not use any when swung at nothing.
- **ROM writes from Lua:** work in BizHawk 2.11.1, ignored by the mGBA dev build. Not usable for a script that runs on both.

## 2026-12-22: weapon traits, and Zero stuck after a switch in the middle of an attack

- **Objects:** weapon objects 0x02038110, 16 slots of 0xEC (first slot worked out from the end of the pool, slots seen from
  0x020381FC); enemies 0x03004B80, 18 slots of 0xC4 (same address in the US ROM's code); boss 0x0203A440. +0x80 in an
  object points to the body it last touched, +0x1C is an ID of the slot (not of the object: see 2026-12-22, "only the first shot").
- **Which hits use the override (all 54 weapons on a normal enemy, BizHawk):** shots and most throws yes. Rods, sabers,
  shields and any hit on an object's first frame use the ROM damage; some explosions too. For those, z4dd.lua scales the
  HP the enemy just lost (never to 0). Their element can't be changed.
- **Traits in the game:** damage right on every weapon that hit. Mashing B for 4 s: rapid gave Cannon Buster 28 hits instead
  of 8, Mega Axe 10 instead of 6, Steel Claw 9 instead of 8 (so rods don't get it). Heavy's slower shot kept Ice Buster and
  Water Gun from reaching the enemy, so they are not slowed.
- **mGBA dev build, first boss** (Zero kept at full HP and invincible, the user's idea: gives regular results): Iron Pipe 6,
  heavy 9; Cannon Buster 4, heavy 8; the script runs at full speed. Reading 0x04000130 through the bridge crashed this build.
- **Stuck attack (bug, also in 1.0 and 1.0.1):** switching in the first 1-5 frames of a rod attack (frame 10 of a saber
  attack) to a shot or saber left `0x02036700` at 3 and Zero could not attack. Fix: a switch during an attack writes 1 there.
  Retest: 30 pairs of weapons x 4 moments, Zero attacks again in all.
- **Safety net (the user's idea):** if the three "ready" bytes stay the same with the first at 3 for 120 frames, write 1.
  Longest real attack: 82 frames, 69 unchanged (all 54 weapons, tap and hold); a held shield is longer, so shields are
  skipped. Forced stuck state: released at frame 121, attacks work again.

## 2026-12-22: trait table revised after the user's play test

- **Why:** normal enemies die in one or two hits, so a damage change alone can't be noticed (user). Light and Piercing are
  dropped; Swift (2x speed) and Wild (random angle, up to 45 degrees) are new; Heavy is 2x damage at half speed; Rapid also
  shortens the boss's invincibility to 30 frames, or its extra shots would be wasted on bosses.
- **Speed and angle, all shots and throws (BizHawk, first 10 frames of flight):** speed changes work on all that were
  measured (Vertical Shot flies straight up/down and was not measured). A changed vertical speed is ignored by 0302 0303 0304
  0308 030A 030D 030E 0505 0507 0508, and 030F's result was unclear: these get no Wild. 0307, 0310, 0311 fly in an arc: only
  their forward speed is scaled (scaled both ways, 0311 flew over the enemy).
- **Damage on a normal enemy:** Heavy did exactly twice the normal damage for every hit. Half-speed Gear Bomb and Gyro
  Boomerang missed in this test only because they hit the enemy's own bullet first (seen through the shot's +0x80 pointer).
- `tools/hit_log.lua` lists every hit with the HP lost (mGBA, reads only).

## 2026-12-22: coloring Zero's weapon by trait; Wild on every shot

- **Palette:** Zero's stolen weapon and its shots use sprite palette 2 (`0x05000240`). The game copies it from
  a buffer at `0x03002D00` every frame, so only a write to the buffer stays. The game loads the weapon's own
  colors there again when an attack starts (0-2 times per attack); `tint_step` colors those too.
- **Result:** all 54 weapons take the color (BizHawk screenshots); Zero, the enemy and the ice/fire effects on
  it keep theirs. The bullets of Spread Shot, 2-Way Shot and IM Shot use another palette: only the gun changes.
  No other sprite used palette 2 while idle/walking in 6 states (base, stage 08). Also seen working in the mGBA dev build.
- **Wild (user: "does not work in many cases"):** measured the paths of all 31 shots and throws with the widest
  turn up and down. Vertical Shot lost its sideways part (only slower), 11 weapons were left out because the
  game ignores their vertical speed, and a third of the random angles were under 15 degrees.
- **Fix:** the ignored half of the speed is added to the position each frame; Lamp Burner and Bend Laser take
  their height from a start height in the object (`+0xB8`, `+0xC0`), which is moved instead. Angles are now
  15-45 degrees. All 31 turn. Tri Shot waits 13 frames before it flies: the turn is visible from then on.

## 2026-12-22: only the first shot got its trait (found by the user in real play)

- **Report:** in mGBA, Wild, Swift, Heavy and the elements showed no effect; Rapid and the colors worked.
- **Cause:** the byte at object `+0x1C` is **not** a new ID for every shot. It belongs to the slot (weapon slot
  n always holds n + 9). The script took it for "same shot, already done", so a slot got its trait once and kept
  it. The tests missed it because each one loaded a savestate before a single shot.
- **Fix:** a slot whose live flag (`+0x0A` bit 0) comes back is a new shot. A finished shot's changed speed is
  cleared, because the game sets only the half it uses and the next shot inherited the rest.
- **Checked:** Beam Shot, 3 shots in a row, Swift: before 120/60/60, now 120/120/120 (60 = normal speed). mGBA dev build: 6 traits one after the other without a reload, every shot right. BizHawk: all 31
  shots and throws fired repeatedly. Fire/ice/thunder Beam Shot: the enemy burns, freezes, gets shocked.
- **Lesson:** test several attacks in a row, in the emulator the user plays on.

## 2026-12-22: 1.1 on the US ROM in mGBA 0.10.5

- **Action:** the user loaded the 1.1 release copy of z4dd.lua in mGBA 0.10.5 with the US ROM and played.
- **Result:** "looks perfectly fine": traits and colors work there too. The US ROM's code also holds the same
  palette buffer address (`0x03002AC0`, 109 uses in both ROMs).
- **Known limit (user):** Ice on Water Gun sometimes has no effect: hits on a shot's first frame use the ROM's element.

## 2026-12-23: Zero 4 in the DS Zero Collection (J and US)

- **Setup:** BizHawk 2.11.1 (melonDS core), copies of the ROMs; J with the user's old save (all missions done), US from a new game.
- **Result:** the port keeps the GBA version's data and its order. A few extra bytes per object push later fields back
  (+0x10 from the hit body on), and the addresses are new (memory_map.md). There are 24 weapon slots instead of 16.
- **Weapons (J):** all 54 stay equipped and fire. Every hit has the same damage as on GBA. No hit seen in that test for Vertical Shot, Lamp,
  the five shields, Bound Tire, Joint Bomb, Burst Bomb and 3-Way Bomb: they passed the enemy or do no damage at range.
- **Traits (J):** Swift 2x, Heavy 0.5x speed and 2x damage, Rapid 0.5x damage, Wild up and down; fire, ice and thunder show on the enemy.
- **Boss (US, first boss):** last of 5 boss slots, 64 HP as on GBA; invincibility 90 / 60 / Rapid 30 gave 3 / 5 / 12 hits in 360 frames.
- **Zero 1-3 and menus (J):** 0 writes, from a fresh start and right after quitting Zero 4. After Zero 4, its old data can stay in
  memory (seen with Zero 3); then the in-game time, which stands still, keeps the script quiet.
- **Death (J):** nothing written from 0 HP until control returns; the weapon is still there.
- **Random input, 5 s draws:** J 7000 frames, US 5000 + 1500 in the boss room: no error, a lost weapon back after 30 frames,
  no attack longer than 69 frames.
- **GBA after the merge:** BizHawk, 5 weapons x 5 traits: same numbers as 1.1 (random Wild angles aside). mGBA dev build: draws in play.
- **Stage number (corrected):** first taken as 0x021464A0, which is wrong (it read 3 in the base), so the sub tanks were not refilled there.
  The right address is 0x021452E8 (J) / 0x021435E8 (US), found by comparing memory between stages.
- **Base refill (US, after the fix):** tanks 07 FF 00 FF become 20 FF 20 20 in the base (the last one is the Ice Wolf gift);
  in a stage only the gift is added; with the settings off nothing changes.
- **All stages can be reached in tests:** write the stage number and the checkpoint (stage + 2), then 0x300 to the game mode (the state used after a death).
- **Bosses (US):** stages 2-16, 21 fights (16 bosses, 5 mini-bosses), plus the first boss. All use the last boss slot.
  All 16 bosses take the 90-frame timer after a hit; it is cut to 60 by the default setting and to 30 by Rapid.
  Four mini-bosses have no such timer. (The user confirms from play that most mini-bosses have none.) The fifth (stage 8, closed core, 8 HP) could not be hit in the test.
  Method: Zero is moved next to the boss each frame, so some runs ended with Zero pushed into a wall or pit; the script stopped at 0 HP each time.
- **Bosses (J):** 4 sampled (stages 4, 11, 13, 16): same slot, same timers.
- **Not checked:** Easy Mode, a normal playthrough, the European version.

## 2026-12-24: Zero 4 in Mega Man Zero/ZX Legacy Collection (Steam)

- **Setup:** MZZXLC.exe (17,883,272 bytes), Cheat Engine 7.7, new games only; the save was backed up before and restored after.
- **Result:** a native port of the DS version. The same objects in the same order at fixed addresses, also after a restart and in the
  Japanese and English editions. Pointers have 8 bytes, so the objects are bigger (memory_map.md).
- **Weapons:** 53 of 54 fire without a problem. R switches; a lost weapon comes back, also after a death.
- **Gear Bomb crashes the game (not caused by this script's timing):** one thrown bomb and no further writes are enough. When a gear's time runs
  out, the code at 140467895 uses 141D27038 as hit data, but that place holds code pointers. The game then writes outside a list and
  overwrites an index (14256DE38), and crashes. About 6,700 places in the code hand over hit data; this is the only wrong one found among
  Zero's weapons. The script leaves Gear Bomb out on Steam. Not tested: a Gear Bomb stolen from an enemy in normal play.
- **Timing:** the game does a frame's work on its objects within 0.1 ms after its clock moves, then waits. The script waits 1 ms and then works. Weapon type and
  item go in one write. Cheat Engine's sleep(1) takes 15 ms unless the 1 ms Windows timer is on; with it, about 1.5% of the frames are skipped.
- **Traits (live enemies):** Blaze Shot 4, Heavy 8, Rapid 2; Beam Shot 6; Swift 2x speed; Wild turns shots, also Lamp Burner, Bend Laser and Vertical Shot.
  Blades and rods are corrected in the same frame (sword 10: Heavy 20, Rapid 8; Mega Axe 32; Card Key 8). Ice and thunder show on the enemy; fire was not seen
  (Zero was hit first).
- **Colors:** the game copies a weapon's colors from the picture data nearly every frame of a swing and draws at once, so changing the buffer comes too late.
  The script changes the copies in the picture data and puts them back later. A weapon can show its own colors the first time it is used.
- **Boss (stage 4):** last boss slot, 64 HP. Invincibility 90 -> 60, Rapid 30. Blaze Shot 5, Rapid 3, Heavy 10.
- **Extras:** free sub-tank, base refill, recipes and parts checked in the game's menus.
- **Death with Save-Assist on:** the in-game time goes back to the checkpoint; the countdown goes on from where it was.
- **Focus:** the collection opens its menu when its window loses focus; the countdown waits.
- **Random input:** 3 x 50 s (stages 1, 9, 6), 33 draws: no crash, no error.
- **Not checked:** a normal playthrough, controller, other PCs.
- **Elements:** fire, ice and thunder are written to the shots; a shot without a trait afterwards has none. Fire was not seen on an enemy.
- **English edition:** draws, switch, ammo, free sub-tank, random input 45 s + 40 s (17 draws): no crash.
- **Bosses (each loaded by writing stage + checkpoint):** 13 measured, in stages 2 to 13. Ten have the 90-frame timer, cut to 60; Rapid's 30
  was measured on seven of them. Three mini-bosses have no timer (as on DS). The others tried (5:4, 5:7, 7:7, 8:4, 14:3, 15:5, 16:7, 16:8) load, use
  the same slot and do not crash, but the test could not hit them reliably, so their timers are not measured.
- **Test artifact:** jumping from stage 4's boss room to stage 5 crashes the game (1411CC7A0, loading graphics). It does the same with
  the script switched off, so it comes from the jump.
- **Build check:** the script now compares the program's build time and size (650A33FF, 3DFF000) and writes nothing to another build.
- **Cheat Engine's window hung** once after the game was restarted with the box ticked, and once in 4 stress runs with a dummy program (old script). The game is
  now opened from the window's thread only: 0 hangs in 2 full stress runs and 17 real restarts. The cause is not proven (calling openProcess from a worker
  thread alone did not hang it).

## 2026-12-24: Trait damage piled up from shot to shot (all versions with traits, also the released 1.1)

- **Seen:** on Steam, a shot's damage went 7, 14, 28, 56 with Heavy.
- **Cause:** the game does not always clear a slot's damage and element when a new shot takes it. The script took its own old value for
  the game's and scaled it again. A shot without a trait could also keep the last trait's damage or element.
- **GBA check (BizHawk, 1.1's code against the fix, all shots and bombs):** Heavy Ice Buster 12, 24 ... 254; Search Shot and 2-Way Shot up to 128; Reflect Laser 32;
  Bend Laser 48. Bombs were not affected. With the fix nothing goes above 2x.
- **DS check (J, BizHawk, 7 shots):** the same bug (Heavy Ice Buster up to 254) and the same result with the fix: never above 2x.
- **Fix:** the script remembers per slot what it wrote, and starts from the game's value or puts it back.

## 2026-12-24: How the game's own aiming shots find a target (J ROM, code + BizHawk)

- **Which:** of the 15 weapons traced, only Search Shot (0309), IM Shot (0306) and Tri Shot (030B) look for an enemy. They look once, when the shot
  is fired, and then fly straight; Search Shot does not curve. Hive Bomb's small shots spread in fixed directions.
- **Rule (0803AD84, called when a shot is made):** start from a point 48 pixels in front of the shot, take the nearest object of the enemy list
  that has flags 1 and 4 (alive, can be hit) and is on screen (0801CB30). A table at 088537A8 (148 enemy kinds) has a small
  function per kind that gives the point to aim at, or says "not now". The angle (0-255, 0810D338) from the shot to that point becomes the speed.
  No target: straight ahead. The list is the enemies' only, so by this code bosses are not aimed at (not tested on a boss).
- **For Z4DD:** Lua can't safely call these functions in the middle of a frame, but the rule is short enough to copy: enemy positions and flags are
  already read, and Wild already turns shots.

## 2026-12-24: Homing, Triple and Boomerang tried (GBA J, throwaway script)
All 19 shots and 14 bombs, two presses each, enemy at Zero's height and 45 px higher.
- The weapon list header is at 0x0202FE48: 24 slots of 0xEC bytes (our script scans only the first 16).
- **Triple works.** At the end of a frame the script takes a free slot the way the game does (0x080054CC),
  copies the new shot (pointers into itself moved along, the slot's own ID kept) and turns the copy's
  path by 18 degrees. The list's links and free count were right in every frame, for every weapon.
  Not useful on Lamp Burner (copies stay in one line and the enemy takes fewer hits: 16 -> 4).
  Bombs that burst into many parts can fill all 24 slots (Burst Bomb, Balloon Bomb, Egg Bomb).
- **Homing works.** The game's own step is kept in length and turned toward the nearest enemy, at most
  8 degrees per frame. No speed is written, so it also works on shots that ignore half of their speed.
  Raised enemy: of the 19 weapons that missed it, 16 hit it with Homing. Not Lamp Burner, 0300 and 0312.
- **Boomerang** (turn back after 22 frames): almost no weapon gained hits; most shots end at the first hit.
- Not tested yet: bosses, walls, mGBA, longer play.

## 2026-12-24: flying slash for blades and rods tried (GBA J, throwaway script)
- A blade or rod is its own weapon object: +0x14 is its update function, +0x48 (low 10 bits) its first picture tile,
  +0x4C (high half) its animation frame.
- Copy it in mid-swing, give the copy a function that only returns (0x080055C1), move it by script (5 px per frame,
  36 frames), then set the game's own free function (0x080055A5). Lists right in every frame.
- Enemy 90 px away, two presses 60 frames apart: all 5 blades and 12 rods hit it; without the trait only Tang Rod reaches it.
  Damage is the weapon's own. The slash passes through; blades copied at the first full picture hit twice
  (13 frames apart), copied one picture later once.
- Blades: the game loads each swing picture into tiles 0x60-0x8F, so the copy broke up. Fix: copy those 48 tiles to
  0x30-0x5F and point the copy there, one frame after the animation frame changes (then the picture is loaded).
  0x2A-0x5F stayed unused with every blade in 5 savestates; shots do use it.
- Rods need no picture copy. Shields: no copy was made (no attack object), so not for them.
- Not tested yet: swapping weapons while a slash flies, jumping/dashing/wall swings, facing left, bosses, other stages, mGBA.

## 2026-12-24: flying slash at half damage, and more melee ideas (GBA J, throwaway scripts)
- Half damage on the copy (+0xAB, with bit 0 of +0xAA): every hit of the flying part does half, 5 blades and 6 rods.
- Enemy 34 px away: the flying part adds no hit (the enemy is still invincible from the swing). It adds reach only.
- Jumping swings and facing left: the slash flies the right way (jumping rods pass over a standing enemy).
- **Orbit** (copy circles Zero, 100 frames, half damage): works on 5 blades and 4 rods; 2-3 extra hits on an enemy beside Zero.
- **Echo** (the swing's picture comes back after 26 frames where Zero is then, half damage): one extra hit, all but
  Mega Hammer (its own swing is slow, no extra hit seen).
- **Hang** (copy stays): never hit the same enemy again, also with the copy's hit memory (+0x80-0x9F) cleared. Dropped.
- **Back slash** (mirrored copy; flip = 0x100000 in +0x48, bit 0 of +0x4C, 0x10 in the flags): blades already hit behind
  Zero with their own swing. Dropped.
- **Flying slash that ends at its first hit** (user's idea): clear +0x80-0x9F in the copy; when the game sets +0x80 (opponent)
  or +0x8C (status), free the copy. 5 blades and 12 rods: one half-damage hit per swing, gone on the next frame
  (blades hit twice without it). Lists right. Not tested: two enemies in line, enemies that block the hit.

## 2026-12-24: Shadow (Echo with a second Zero), user's idea (GBA J, throwaway script)
- While a blade or rod object lives, the script records it and Zero's sprite each frame, and plays the record back
  24 frames later at the recorded place, through spare weapon slots: one for Zero's body (no hitbox), one per weapon object.
- Zero: sprite at +0x28-0x73 of 0x02036600, tiles 0x00-0x2F, color row 0. The shadow uses tiles 0x90-0xBF (unused with
  blades and rods in 5 savestates) and color row 1 (buffer 0x03002CE0, WPALETTE - 0x20), filled with dark blue shades of row 0.
  The blade's pictures are played back in tiles 0x30-0x5F.
- 5 blades and 3 rods: the whole swing is repeated and hits for half damage. Lists right in every frame. Long Snapper
  needs 13 of the 24 slots.
- Not tested yet: air/dash/wall swings, weapon swap during the replay, screen changes, other stages, speed in mGBA
  (about 3 KB read and written per frame during a swing).
- Which swings exist (low byte of +0x70 = animation number; ground, jump, dash, crouch):
  - blades: Zero plays 1-2-3 on the ground, dashing and crouching, 3-4-5 in the air, the same for all five. The blade's own
    animation is a base plus 0,1,2 (ground) or 3,4,5 (air): Mega Axe 03, Mega Hammer 2A, Flame Sword 34, Iron Pipe 3E,
    Death Pierce 48. The length differs. Landing in mid-swing changes to the ground swing (Mega Hammer).
  - 4 rods: Zero plays 2 standing, dashing and in the air (another picture in the air), 3 crouching. The rod's animation does not change
    (Electric Rod: 0D, crouching 0E; its crouch swing looked different: 5 objects, 3 left at frame 89, not looked into).
  - The recorded shadow repeated all of these. Not tried: walls, ladders.
- Dash shadow: the game draws Zero's own tiles again with sprite color row 12 (flat reds, always loaded; seen in one savestate).
  The Shadow works with that row (palette bits of +0x48, and +0x22/+0x23): no colors to write, row 1 not needed.
- Shadow weapon: color row 1 (buffer 0x03002CE0) filled with reds by the brightness of the weapon's own colors. The slash stays easy to
  see; with row 12 it was too dark. In a weapon object, +0x24 is the rotation and +0x25 the drawing order: 0x10 as usual,
  0x18 puts the shadow behind Zero.
- Gemini (the shadow's name now) with other weapons (one savestate): works on Lamp, Lamp Burner (10 hits of 3, then 6 more of 2; up
  to 19 of 24 slots) and Lamp Shield. Damage 0xFF in the hit data means "no damage": it must not be halved (Lamp did 128 per hit until fixed).
- Lamp's light cone is object ID 0x2F and is shown every other frame; record objects also while they are not shown.
- For shots, tiles 0xB0-0xB9 were in use in 3 of 5 savestates, so the shadow Zero needs another place there; color row 1 is unchecked.

## 2026-12-24: spin (Orbit done right) and elements on melee (GBA J, throwaway script)
- **Spin**: the copied slash turns once around Zero in 30 frames, clockwise when he faces right, half damage. +0x24 is the angle
  (0-255); it needs flag 0x40, the rotating draw function 0x08000409 in +0x38 (blades have 0x0800033D) and 0x300 in +0x44.
  The hit area turns too. 5 blades, 2 rods. Enemy 34 px in front: one more half hit, except Mega Hammer. Enemy 60 px behind:
  hit by Flame Sword, Death Pierce, Iron Pipe. Small gaps show between the parts of the big slashes while they turn.
- **Elements on blades and rods do not work**: the swing hits in its first frame, before the script can set the element.
- Not tested: facing left, jumping, other stages, bosses.

## 2026-12-24: Giant, and Orbit for a thrown-away weapon (GBA J, throwaway scripts)
- **Giant**: the game can scale a blade or rod: draw function 0x08002E69 in +0x38, 0x300 in +0x44, flag 0x40, bit 0 of +0x0B,
  size in +0x50/+0x52 (0x100 = 1x). Blades also need +0x24 = 0 (they keep another number there, it would tilt them).
- Hit area: 24 bytes per box, x/y/width/height as s16 (1/256 px) at +0x10, number of boxes that follow at +0x0B (up to 8 in all).
  Rods: a scaled copy in RAM (a spare weapon slot) can be set in +0x74. Blades: the game sets +0x74 again every frame,
  so an invisible second object carries the scaled boxes. Full damage, no double hit.
- Reach (enemy distance in steps of 15 px; 1x / 1.5x / 2x): Flame Sword, Death Pierce, Iron Pipe 50/80/110; Mega Axe, Mega
  Hammer 50/65/95; Steel Claw 65/80/95; MagPunch 50/50/65. The first frame of a swing still has the normal area.
  Uses 2-3 slots. Rods made of several parts are not tested.
- **SELECT**: the weapon becomes weapon object ID 0x0A (kind 1, function 0x08040D55), visible from frame 8, speed (704, -768);
  8 damage with every weapon tried, then it explodes.
- **Orbit** (user's idea: for the thrown-away weapon): catch that object (function = return only), circle Zero twice in 80 frames with
  +0x24 turning, then give it its function and speed back: it flies off and explodes. Shot, bomb, rod, blade, shield all work.
  Enemy 44 px away: 3 hits of 8 instead of 1 (also when Zero walks past). Lists right. Not tested: with z4dd.lua, which gives
  the weapon back after 0.5 s; facing left; walls.
- Orbit without the fly-off: state 2 (+0x0C = 2, function 0x08040D9D) after the second circle: the weapon disappears without an
  explosion, 2 hits of 8 instead of 3 (the third came from the fly-off). Lists right, 5 weapons.

## 2026-12-24: Rapid for rods (user's question)
- 1.2 left it out because its cooldown cut gave Steel Claw only 9 hits instead of 8: it waits for the end of the thrust (ready1 = 2).
- New try: write 1 to 0x02036700 13 frames after the attack starts. Mashing B for 240 frames, enemy 34 px away: every rod makes 15 thrusts
  instead of 3-10 (Steel Claw, Heat Sabre 9 -> 15; Long Snapper 3 -> 15), with 12-15 hits. Three blades: 6-9 -> 15. No stuck Zero, lists right.
- Drill Rod loses (45 small hits -> 30): it hits all through its long thrust. Long Snapper, Tang Rod and Drill Rod are cut before they are
  fully out, so they lose reach (not measured). They need a later cut or no Rapid.

## 2026-12-24: the 1.3 traits in z4dd.lua, first run in the game (GBA J, BizHawk, hidden; one savestate)
- All 18 shots, 14 bombs, 5 blades and 12 rods with each of their new traits, two presses each; list of weapon objects right in every
  frame, no copy left over. Gemini and Wave/Spin first missed weapons with short swings or changing pictures; fixed.
- The game never uses 0x080055C1 as an update function in its tables, so it marks our copies.
- US ROM: same functions at the same place below 0x08006000; thrown weapon 0x08040D91, its end 0x08040DD9, shield start 0x0803D45D,
  hit data of non-attacks 0x08850670 / 0x08850610. Read from the ROM, not run yet.

## 2026-12-24: Barrier, a shield that floats without B (user's idea; GBA J)
- A held shield is weapon object ID 2, function 0x0803D4E5 (start 0x0803D421), hit data kind 2 (guard), owner pointer at +0xB4. It ends
  itself when owner +0x14E = 0xFF (Zero not guarding); Zero sets that byte again every frame.
- Works: a free slot with the start function and an owner in ROM whose bytes +0x0C and +0x14E are 0 and +0xC3 the shield number. Two
  frames later the picture (tile 0x30) and hit area are there; then the script moves it (17 px in front, 21 px up).
- Zero standing still for 420 frames: hit 3 times without, 0 with it; at another place, with an enemy touching him, 4 and 3.
- Final form (user): the shield is the second weapon and floats while Zero uses the first. Works with shots, bombs, blades and rods with
  their traits, jumping, facing left, R, throwing the other weapon away. Not tested: bosses, ladders, US.
- The shields' colors are in the ROM, same address in J and US (shield 0-4): 08940F94, 0893DD20, 08947780, 08959BFC, 08941474.
- Picture memory, all shots but the Lamp and all bombs, 4 savestates (tiles on the screen or changed in 110 frames): 0x2A-0x5F and
  0x90-0xB7 are free with every one of them.

## 2026-12-24: 1.3 random play (GBA J, BizHawk, hidden)
- 11 savestates, all in stage 0x08, 1500 frames each, random buttons (also R, SELECT), a new draw every 4 s, a state saved and loaded
  twice in between. The list of weapon objects was right in every frame, no script error. Up to 24 of 24 slots in use at one place.
- Still open: other stages, bosses, ladders on purpose, US ROM, mGBA.

## 2026-12-24: rod traits on the Lamp (user's idea; GBA J)
- The Lamp is two objects: the lamp (ID 3) and the light (ID 0x2F, damage 0xFF = none, drawn every other frame, out as long as the attack).
- Wave works: the light flies off once per press and passes enemies. Spin and Giant do not: the lower half of the light is the upper half
  flipped, and turned or scaled GBA sprites cannot be flipped. Draw function 0x08002E69 instead of 0x08000409 makes no difference,
  for blades neither.
- Taken out again (user): the Lamp counts as a shot, with Gemini and Orbit only.

## 2026-12-24: elements on the Lamp's light (GBA J)
- Element in +0xAC with bit 1 of +0xAA alone does nothing: the light's damage 0xFF means no hit. With damage 1 or 2 as well, the enemy is
  hit once per press, and burns, is frozen or shocked as long as the light is on (66 frames; Zero cannot make it longer by holding B).
- After burning, freezing or a shock an enemy cannot get another effect for a while: a press 86 frames after the first did only its damage,
  one 176 frames after it worked again (Fire and Ice). An enemy that stays in the light is hit once, also when the element changes.

## 2026-12-24: Giant for the Lamp's light after all (GBA J)
- Corrects the note above: mirrored parts can be scaled when the picture itself is mirrored. A frame is u16 offset, u8 number of parts in the
  table at +0x3C (frame number +0x4E); a part is u16 (tile, bits 10-11 mirrored, 12-13 size, 14-15 shape), s8 x, s8 y. The scaling
  draw function puts the mirror bits into the number of the scaling matrix.
- The game writes +0x3C again every frame: the light itself is hidden (+0x44 bits 8-9 = 2), a copy shows the large one with our own
  part list and an upside-down copy of the picture in tiles 0x90-0x9F.
- The Lamp's own picture is in tiles 0x60-0x8F: Gemini's Zero had been put at 0x7E there; now 0x90.
- Size: 2x is the most (a scaled sprite may cover twice its own size); at 3x every part is cut off. The Lamp uses 2x, blades and rods 1.5x.

## 2026-12-24: 1.3 in all 16 stages and boss rooms (GBA J, BizHawk, hidden)
- **Any stage in a test:** stage to 0x0202E910, checkpoint to 0x0202E912, then 0x300 to 0x0202F610. The checkpoint must exist, or the screen
  stays black with Zero missing. Checkpoint 0 always works; most stages also have 2-5 (4 = mini boss room). The DS boss
  checkpoints are other numbers. Stage 0x10: 0-3 and 5-8 (7, 8 = last bosses). Own states: `work/v13/st/sSS_CC.State`.
- **Random play:** 51 places in all 16 stages, 900 or 1200 frames each (8 boss rooms twice), random buttons, a new draw every 4 s, a state saved
  and loaded in between: the list of weapon objects was right in every frame. Script errors: none in the 16 places where they
  were logged (the first run, 43 places, ended before it wrote them down). Up to 24 of 24 slots in use.
- **Picture memory:** in 50 places, 420 frames each, tiles 0x30-0x4F and 0x90-0xB7 were never shown or written by the game.
- **Color rows for the Barrier shield:** 3 and 1 free everywhere; 4, 6 and 7 are used by many stages.
- Lamp: Giant 2x and Thunder green (0.25, 1.00, 0.25), because yellow looked like the light without a trait.
- Still open: ladders on purpose, US ROM, mGBA.
- **US ROM** (BizHawk): every visible trait looks right; random play in 15 places, 1000 frames each: list right, no script errors.
- **mGBA 0.11 dev** (J, first mini boss, keys posted to its hidden window): 14 weapon/trait pairs, 60 fps, the script takes under 1 ms a
  frame, rarely up to 11. Found there and fixed: all copies ended and the colors went back while Zero was being hit (17 frames);
  a new object in the slot of a giant weapon became giant; the lamp itself became giant (first frame: the last weapon's hit data).
- Still open: ladders on purpose.

## 2026-12-24: shields, measured, and three ideas for them (GBA J, BizHawk, throwaway prototype)
- Held against an enemy for 150 frames: Met, Lamp, Ice Shield 0 damage, Blade and Sharp Shield 1, once; with Heavy 2. Thrown away: 8 each,
  16 with Heavy; with Orbit 3 x 8. A floating Barrier shield does no damage.
- **Enemies' shots** are the object list 0x0202FEC0 (24 slots of 0xC4, kind 4), laid out like the weapons: position +0x54/+0x58, speed
  +0x5C/+0x60, hit data +0x74 (byte 3 = damage). Update function 0x080055A5 frees them too. An object's +0x80 is the body it hit:
  the enemy's address + 0x74.
- **Hits by touch:** an unseen copy with a blade's hit data in a spare slot, at the floating shield; its hit memory (+0x80-0x90) cleared
  every 30 frames: 8 damage each time.
- **Push:** move the enemy it hit, 5 px a frame, slowing down: 30 px. Bosses left out. Not checked: walls, edges, enemies fixed in place.
- **Turning shots around** (Shield Boomerang of Zero 1-2): before a shot touches the shield, turn its speed around, clear flag 4 (it no longer
  hurts Zero) and let an unseen hitter fly with it. Beams of the first mini boss flew back and hit it. Standing still there for 500 frames:
  Zero hit 0 times, 3 with the plain Barrier. Lists right. Not turned in a short look: the shots in stages 5 and 6.

## 2026-12-24: Reflect and Recoil in z4dd.lua (GBA J, BizHawk, hidden)
- Shields now: Reflect 30, Recoil 30, Barrier 20, Orbit 10, none 10; no Heavy. Both float like Barrier, tinted (silver, orange).
- A shot is turned when its real way (position now - before) goes towards the shield, so falling shots count too (stage 6).
- 10 rooms, 600 frames, the same buttons with Barrier / Reflect / Recoil: all object lists right. Reflect: bosses in 01, 04, 06 and 10 (last
  boss 96 -> 84) hit by their own shots; Zero hit 0 instead of 3 times in 04, otherwise as often or once less. Big beams are not turned.
- Recoil, 28 places in normal stages: pushed enemies stayed on slopes, steps and in the air. Pushed into a wall (3 tries): the soldier
  explodes, nothing stays stuck.
- **2x shield** (throwaway): all five scale cleanly (draw function 0x08002E69, +0x50/+0x52 = 0x200, hit boxes copied to a spare slot at
  twice the size, 10 px further out). In the one room tried Zero was hit as often as with the normal size (2 and 2).
- **Idea for later (user):** a thrown-away weapon hangs in the air for a moment as something to jump on (Mario's cap).

## 2026-12-24: Giant shield, DS with 1.3, ladders
- **Giant shield** in z4dd.lua (2x, 5 percent), 4 boss rooms: lists right, protects no better than Barrier (stage 6: hit 3 times, 2 with Barrier).
- **DS, 1.2 against 1.3** (J): all 54 weapons with every DS trait give the same values. Random play in one J and three US
  states: no script errors.
- **Ladders:** not tested; no savestate or checkpoint found next to one.
- Not tested in the game: 1.3 in mGBA 0.10.5; Reflect, Recoil and Giant shield on the US ROM; Rapid with the three long rods.

The version called 1.3 in the entries above is released as **2.0** (user, 2026-12-24).

## 2026-12-24: something to stand on (GBA J, BizHawk, throwaway prototype)
- **Solid objects** are the list 0x0202FF10 (pool 0x02038FD0, 22 slots of 0xC4, kind 6). As in Zero 3 (public decompilation), an object there
  with flag 8 in +0x0B is something to stand on: +0x26 = shape (1 block; 0x8001 = can be jumped through from below), +0x30 = pointer
  to x, y, width, height (s16, 256 = 1 pixel). It can be unseen (+0x0A = 0) and needs no code (update function 0x080055C1).
- Zero lands on it, is carried along when it moves sideways, jumps off it, and shoots on it. Tried in one place, stage 1.
- **Ride:** a floating shield is put in front of Zero, waits, and flies up to 2.5 px a frame once he stands on it, also over a gap. All five
  shields. Lists right. Not tried: walls, ceilings, slopes, enemies in the way, a new draw or R while riding, US ROM, mGBA.

## 2026-12-24: Carpet in z4dd.lua (GBA J, BizHawk, hidden)
- R (the game's own switch byte) puts the floating shield down; waits 90 frames, flies 120 frames at up to 2.5 px. Shields: Reflect 25, Recoil 25,
  Barrier 15, Carpet 15, Orbit 10, Giant 5, none 5.
- With the real R button: on the ground, facing left, in the air, over a gap, off it and hit by an enemy on it: right. At a wall it stops.
- Random play in 16 stages, 720 frames each, 75 carpets, new draws in between: both object lists right in every frame, no script errors.
- Not tried: US ROM, mGBA, ladders, boss rooms.

## 2026-12-24: Recoil is a parry (GBA J, BizHawk, hidden)
- User: Recoil is too strong to float. Zero holds it now, and only the first 10 frames after the shield is raised hit (8) and push; then
  30 frames without. All five shields with one enemy: pressing hits each time, holding once, an enemy that comes later is only blocked.
- Blade and Sharp Shield hit for 1 by themselves in the first frame. The enemy's hit body then has +0x22 (level it is protected from) = 1;
  set to 0, our hit goes through in the next frame and the enemy still flinches (clearing its status too stops that).

## 2026-12-24: tests of Recoil and Carpet (hidden)
- **Carpet ride with buttons only, right and left:** J 134 rides in 67 places (all 16 stages), US 30 in 15: lists right, no script errors, Zero never
  stuck. What looked stuck were boss doors and a boss intro (the same without a carpet). It passes slopes and carries him over cliffs.
- **During a ride:** re-draw at 6 moments (he drops), re-draw to another Carpet (R makes a new one), death, stage change, savestate, R again and
  again, SELECT, dash jump, ten traits of the other weapon: right.
- **Found and fixed:** a pause removed the carpet (the first pause frame has game mode 00 05); a boss hit by Blade or Sharp Shield's own 1 damage
  took no parry (its invincible timer is cleared in that frame); the parry was 2 px too short for the last boss's weak spot (now 32 px wide).
- **Changed (user):** 3.5 px a frame; at a wall it blinks and is gone after 1 second; a re-draw takes it away at once, also over a pit.
- Parry on 9 bosses and mini bosses (J) and 3 (US): 4 of 8 damage, as bosses halve it; none pushed.
- **mGBA 0.11 dev:** all five shields with both traits: 60 fps, 0.2 ms a frame. Not tested: mGBA 0.10.5, ladders.

## 2026-12-24: Carpet flies up to 10 seconds (hidden)
- User: 2 seconds is too short, 10 or more. FLY = 600 frames. New: without Zero on it, it is gone after 90 frames (before, an empty one flew on).
- One full ride with buttons (J, stage 1): 637 frames from R to the end, 2052 px. Most rides end earlier at a wall or on higher ground.
- Long rides: J 55 in 28 places, US 15 in 8 (part of the planned list, the runs hit their time limit): lists right, no script errors.
- At a boss door the script is stopped while the game moves Zero, so the empty carpet stays that much longer. Harmless.
- **Jumping on a flying carpet** without momentum: it is faster than Zero's walking jump, only a dash jump forward lands on it again.

## 2026-12-24: Carpet: up, down and momentum (hidden)
- User: up/down as Rush Jet in MM9/MM10 (much slower than forward), and Zero keeps the carpet's speed in a jump. 1 px against 3.5 px a frame.
- **The stage's blocks** (J and US the same, layout as in Zero 3): 0x02000C68 pointer to the kinds (u16), camera x, y at +0x10, stage ID at +0x18,
  0x02001290 = +0x628: u16 width in blocks, u16, then block numbers. Kind: bits 0-3 shape (0 empty, 1 full, 15 bar to hang from), bit 4 spikes, bit 15 open
  from below. Checked in 10 places: solid under Zero's feet, empty at his body.
- **Held buttons:** 0x0202E914 (u16, as KEYINPUT but 1 = pressed), J and US.
- **A floor that lifts Zero into a ceiling kills him** (Zero 3 source; seen in stage 0A with our check switched off). So: no climbing within
  4 px of a block, and not above the screen.
- Flying up, buttons only: J 82 places, US 16: nobody crushed, lists right, no script errors. Down stops above floors; over water Down can drown him.
- Jumps straight up in stage 1: 4 of 4 landed on the carpet; holding forward too long walks off its front, holding back leaves it.

## 2026-12-24: 2.0 script on Steam (new games, save restored)
- The 2.0 script behaves as 1.2 there: draws, switch, traits; 50 s random play, 8 draws, 13 weapons, no error, no skipped frame.
- **Elements:** Beam Shot with Fire burns and with Ice freezes an enemy from 80 px. From 45 px neither does: the shot hits before the script can
  write to it. Damage was right in all. Blaze Shot burns enemies without a trait. Not checked: whether GBA and DS have the same limit.
- **The game's object lists exist on Steam too** (weapons, enemies, bosses, solid objects), linked as on GBA. Not tried: adding an object.

## 2026-12-24: Carpet: red shadows and dust (hidden)
- User chose red shadows + dust from four versions. Shadows: three copies of the shield where it was 4, 8 and 12 frames ago, in sprite color row 12
  (the dash shadow's); the older ones are shown less often. Only faster than 2 px a frame, not while it blinks.
- **Dust:** the game's own dash dust, effect 0x05 in the effect list 0x0202FEE8 (pool 0x03005950, 64 slots of 0x84). Update function 0x080D1DD1 (J),
  0x080D19DD (US). Filled with the values of a real one, the game plays it and frees the slot itself. None with fewer than 24 slots free.
- Tested with buttons, J 23 and US 7 rides: all five shields, shooting, bombs, blades, Triple, Gemini, Wave, a pause, a re-draw, death, savestate, stage change:
  weapon, solid and effect lists right in every frame, no script errors; at least 11 weapon slots and 43 effect slots stayed free.
- Zero cannot jump while a blade swings or a bomb is thrown, so R during an attack can waste a carpet. The game's rule.

## 2026-12-24: the visible traits on the DS (Zero Collection J and US, BizHawk, hidden)
- **Method:** the DS game has the same objects as GBA with other offsets (memory_map.md). The offsets come from comparing the same weapon in
  both games' memory, the functions from the DS code. The script has one table per platform; the logic is shared.
- **Four things were different:** the DS ignores single bytes written to video memory (pictures are now written as 32-bit values); the dash
  shadow is color row 6; a solid object has its flag and shape elsewhere; the shield's start function crashed the game without a
  picture slot. That slot is the blade's, so the script moves the shield's picture away and puts the blade's back.
- **Pictures:** every visible trait with one or two weapons, all five floating shields, Lamp with all six traits, six mixed pairs: right.
- **Damage** (an enemy held in place, 1000 HP, J; US the same with traits): Homing hits an enemy that the plain shot misses; Triple 6 a shot;
  Wave 8 at 100 px and rod 1 at 120 px; Spin 8 and 1 behind Zero; Gemini a second hit with half damage; Giant hits at 70 px and 35 px
  higher; Orbit 8 a round, 2 rounds; Lamp with fire, ice, thunder, RGB 1.
- **Shields** (a real enemy shot aimed at Zero): without a shield 4 damage; Barrier, Giant and a held shield 0; Reflect sends it back, 8 to the enemy.
- **Recoil:** all five shields 8 and a push of 30 px, nothing when only held; 4 on J bosses in three of four fights and US bosses in four of six
  (in the others no weapon of the test reached the boss).
- **Found: a parry can hit twice** (8 in two frames in a row) on some enemies, also on GBA J (IDs 0B and 2B). Fixed on the DS and
  on GBA (PARRY_ONCE): the same test on GBA J in 14 places gives 8 instead of 16 on those two, nothing else changed.
- **Carpet:** J 22 and US 10 rides, up, down, jumps, dash jump, ceilings, pause, re-draw, savestate, R again, death: lists right, no script errors.
- **Carpet's red shadows and dust** (added after the merge): J and US, right and left: they look right, at least 20 weapon slots and 56 effect
  slots stayed free. Random play with Carpet only, J 5000 and US 4500 frames: lists right (the effect list too), no script errors.
- **Random play:** J 17600 and US 14400 frames in 15 stages and 16 boss places, new draw every 4 seconds: all lists right in every frame of
  play, no script errors. **Time:** 0.4-0.7 ms a frame, most 10 ms (a blade's picture is copied); a frame has 16.7 ms.
- **GBA J unchanged:** the same buttons and random numbers with the script before and after: memory the same at 80 checks in 7200 frames;
  once more after the merge, and in 8 carpet rides too.
- Not tested on the DS: real hardware or other emulators. (Bars and long boss fights: next section.)

## 2026-12-24: the DS version, second round (J and US, BizHawk, hidden)
- "The same" below: Zero's way with the same buttons, with and without the trait, compared in every frame.
- **There are no vertical ladders in Zero 4.** Block kind 15 is a horizontal bar to hang from. Hanging, attacking, dropping and jumping off with 14
  trait pairs at two bars on J and one on US: the same. A re-draw while hanging, R next to a bar, and grabbing one from the carpet work.
- **Fixed, DS and GBA (Carpet):** a bar counted as a ceiling; in stage 4 it could not climb and Zero did not keep its speed (every x there is
  0x3C0000 px too large; seen on the DS only, GBA fixed the same way); Zero on the outer 9 px of the carpet did not fly with it.
- **Fixed, DS and GBA (all traits):** after the pause menu the trait's color was gone and floating shields and copies had wrong pictures. The
  game then draws the weapon as the sub weapon's (byte at 0x020366F8 / Zero +0x108 = 2). The script sets it back to 1. 1.1 and 1.2 lose the
  color too. Steam: no address yet, not tested.
- **Fixed, DS only:** a floating shield got a wrong picture when it was drawn while Zero attacked. It now has a picture slot of its own (0x181).
- **Fixed, DS only:** a weapon flashed in its own colors for a frame whenever its picture changed, and Crossbow never kept its trait color after
  the first shot. The DS puts the color buffer on the screen before the script runs, so the script now changes the colors on the screen too.
- **Pictures:** all 445 pairs of weapon and trait, a draw before each, one look each: right on J; US the same picture in all 445. All five
  shields with the four floating traits, and the next draw without one: nothing left over. At most 112 of the 128 sprites in use, so none is missing.
- **Elements:** burn, freeze and shock work on 8 kinds of enemies on J and 10 on US, by shots and by the Lamp. Blaze Shot and Ice Buster do the
  same without a trait. IDs 0A, 3D, 1E are never affected, by those neither.
- **Known limit:** closer than about 65-70 px, Beam Shot's trait element is missing (J from 70, US from 65, GBA J from 70), as on Steam: the shot
  hits before the script can write. The damage is right. The Lamp's elements work from 20 px.
- **Boss fights to the end:** J 3.4 7.4 7.7 8.6 9.6 12.4, US 3.4 4.6 5.7 7.7 8.6 9.6 10.6 12.4 13.5, and the last boss (16.8) on both until the ending
  starts. Boss timer 60 as in the game, 30 with Rapid or BOSS_INVINCIBILITY 30, 90 with 0. A parry does 4, once.
- **Bosses without a hit last time:** it was the test. 8.4's core is behind four plates with 64 HP each (they take damage from every trait); 16.7
  floats and teleports (jumping shots, Homing, Giant and Gemini hit it).
- **Other scenes:** dash, wall slide, wall jump, crouching with 14 trait pairs: the same in 14 stages on J and 5 on US, under water too (stage 4).
  Once in the water a blade with Spin or Gemini ended 4 frames later: the game stops for 4 frames, as it does for hits.
  Lifts in stage 12, also under a flying carpet; an enemy's weapon taken with the bare hand; mission end, base, tank refill; the game's save list
  and loading (J): fine. In Zero 1-3 and the collection's menu the script writes nothing (J).
- **Carpet and ceilings:** Up held, or up and down, both ways: J 61 and US 57 rides in 14 stages: never crushed, lists right.
- **Random play:** 100800 frames each on J and US, new draw every 4 seconds, 48 start places in 16 stages: lists right, no script errors, Zero never
  stuck. **Time** (one emulator): 0.4-0.6 ms a frame, worst 6 ms; one run had a single 41 ms, the same run again 5 ms. A frame has 16.7 ms.
- **GBA J:** the same buttons and random numbers before and after these changes: 79 of 80 checks the same; the other one is the byte 0x020366F8.
- **Still open:** elements at close range; US: save list, Zero 1-3; real hardware and other emulators.

## 2026-12-24: Steam: can the visible traits work there? (offline, from a memory snapshot of stage 1; the game was not running)
- **Object lists:** same design as GBA/DS, 8-byte pointers. Read from the game's own list functions: 1405078B0 / 140507900 take a free slot,
  140507950 sets a list up, 140507A10 frees an object. The update loops (14050D2E0, 14050C0B0) call the function at object +20 for every object.
- **Object fields:** same order as GBA/DS (table in memory_map.md), from the update loop, the normal draw function 140505AB0 and live objects.
- **Stage blocks:** the 40000 values from 1425E8E24 are the same as in the GBA version in stage 1. The game's own lookup is 1403DFD40: same limits
  (0x771 wide, 0x4F6 high), and the same special case for the truck stage (4), where x repeats every 0x3C000.
- **Hit data:** 24 bytes each, same layout.
- **Timing (known from 1.2):** a frame's work is done in 0.1 ms, then the game waits, so there is time to edit objects between two frames.
- **Conclusion:** traits that move or copy objects (Homing, Triple, Orbit, Gemini, Reflect, Carpet...) look possible with the same method. Traits that
  need pictures or scaling (Giant, Wave, Spin, shield tints) need more: the picture memory, draw functions for scaling and the shields' colors were not found.
- **Not proved:** nothing was written to the game. First test: one harmless object in a new game.

## 2026-12-24: Steam: first writes to the object lists (new game, save restored)
- **Offline guesses checked:** all seven lists consistent; kinds of the blocks 2000 of 2000 as on GBA; camera right. The guess for the held buttons was
  wrong: they are at 14254138A (Zero +28A), up 10, right 20, down 40. (Wrong too, see the next Steam test.)
- **Triple:** two copies of the flying shot, moved by hand every frame: Beam Shot seen as three beams in a picture, lists right in every frame, the game frees
  the copies. The gun is an object of its own (id 03, stays at the muzzle); the flying shot is another one, born about 5 frames later.
- **Carpet:** a floor object made by hand (flag +13 = 10, u16 +40 = 8001, box pointer +58, update function = only a return): Zero jumps through it from
  below, stands on it, and the game carries him. 150 frames right, left, up and down: never more than 2 pixels off.
- **Buster:** after one copied buster shot the buster did not fire any more (8 tries). Cause not proved; the randomizer never uses the buster.
- **Functions seen:** shield raised 140450B70, shield put away 14046F360 (guess), effects of a dash 02 05 06.
- **Not tested:** hits by copies, bosses, long play, pictures and scaling. The game did not crash in about 30 minutes.

## 2026-12-24: seven visible traits in the Steam script (offline only, not yet played on Steam)
- Homing, Triple, Orbit, Recoil, Barrier, Reflect and Carpet now use one list reader/writer for 4- and 8-byte pointers. A new object is filled first and
  linked in last. If the game's clock has already moved on, the script leaves the lists alone in that frame.
- Shield start function 140450A80 (from the game's table of weapon functions at 141D28610). It reads the shield from its owner (+128): byte +137, as
  on GBA/DS, so constant data that looks like such a Zero is used for two frames.
- Not on Steam yet: Wave, Gemini, Spin, Giant, the Lamp's lights, Carpet's shadows and dust. Their share is "no trait" there for now.
- **Offline tests:** 415 passed; the Steam ones run a fake game and check the lists forwards, backwards and the free slots in every frame.
- **GBA J, US and DS J, old and new script, same seed and buttons:** hashes of the whole memory the same in 120 of 120 checks on GBA (8 places, 900 frames each).
  (Corrected 2026-12-25: the 45 DS checks named savestates that do not exist and only saw the title screen. Repeated with six real places: 90 of 90 the same.)
- **To check on Steam:** the shield's picture and colors (SHIELD_LOADS, SHIELD_ROWS and OAM are taken over from the DS or read from code), the
  parry's status bytes, Orbit's end, and how long a frame takes.

## 2026-12-24: the seven visible traits played on Steam (new game, my own table, save restored)
- **Crash:** the first Met Shield closed the game (140450D46: it calls a function from a table, by the owner's byte +1CA, which must be 0-3; the stand-in
  owner had 15). Another stand-in is used now. All five shields then worked in all three colors, with the right pictures.
- **Carpet reacted half a second late, and up did nothing:** 14254138A is an old entry of a list of the last frames' buttons. The newest one is Zero +250, with
  the GBA's bits. Now up and down work at once, 1 px per frame; Zero rode about 440 px.
- **Wrong shield colors (sometimes):** the shield's colors are loaded into color row 1, which the weapon in the hand uses too. When that weapon loaded its
  own right afterwards, the script took those. Now it checks the first two colors, remembers the right ones, and loads again if needed.
- **Worked as on GBA:** Triple (18 degrees), Homing (turns to enemies, also to a boss), Orbit (two rounds, destroyed an enemy, gone cleanly), Recoil (8 damage
  once, 30 px push, then only blocks; a boss takes 4), Reflect (enemy shots turned around in front of two shields, Zero not hurt).
- **Pause menu:** the weapon keeps its trait color. A death and a stage change: no problem.
- **Random play:** 93 s, 42 draws (19 with a random shield trait): the game's lists right at every check, no script error.
- **Carpet and slopes:** it flew into a rising slope while Zero walked up on it. Not compared with GBA yet.
- **Not tested:** long play, more bosses, other stages than 2 and 4 (one boss), a person playing.
- **Offline tests:** 418 passed.

## 2026-12-25: all traits played on Steam (new game, my own table, save restored)
- **Pictures:** sprite memory is asked from the game (pointer 142A00A40); its layout is the DS's. Wave, Spin, Gemini and Giant on blades and rods, Giant shields,
  the Lamp's lights and Carpet's shadows and dust all looked right.
- **RGB stayed red:** the game loads the Lamp's colors only with a new picture. The script now changes the color row on the screen too.
- **Broken Gemini blade (sometimes):** DS and Steam have two places for weapon pictures, tiles 13 and 2B. The script always copied 2B; when the blade was in 13, the
  red blade was made of wrong blocks. Now it copies from the place the blade's object names (also for Wave and Spin). GBA blades were always at tile 60 (8 places);
  DS blades at 2B in the three places checked.
- **DS and Steam: the script could stop silently:** the check "is Zero 4 running?" did not accept a helper object of ours in the first weapon slot.
- **Damage (normal hit 10):** Wave 5, Spin 5, Gemini 10 + 5, Giant one hit per swing, reach about 80 px instead of 50. One Giant swing of about 30 did 20: not explained.
- **Boss (stage 4):** Gemini, Spin and Giant hit for 7. Wave and a rod's Gemini did not hit in two tries each; the boss moved, so this proves nothing.
- **Random play:** 48 s with 18 mixed draws and again 75 actions with 19 draws after the fixes: lists right at every check.
- **My test crashed the game once:** it asked for stage 0 ("Failed open file"). The script never changes the stage.
- **Not tested:** long play, more bosses and stages, saving in the game, a person playing.
- **Offline tests:** 445 passed.

## 2026-12-25: Reflect and the wall turret's laser (GBA, stage 9)
- That laser is eight linked objects (enemy shot 0x22). Its parts stop and then move down when they reach Zero. With Reflect some parts went straight up and a
  glowing ball stayed for at least 160 frames; without a shield or with Barrier it ends normally.
- Fixed: Reflect only blocks this shot. From the same savestate its parts now move as with Barrier and are gone at the end. DS and Steam: checked later, see below.

## 2026-12-25: long play on Steam overnight (new game, my own table, save restored)
Random keys, random draws, forced jumps between stages; the game's object lists checked after every action.
- **First runs:** 41 min (40 places, 293 draws, 16 bosses) and 11.5 min (12 places, 82 draws): lists right at every check, no script error, longest frame of
  the script 31 ms. The game's weapon list (24 places) was full at times, without harm. All 53 weapons came up.
- **Last run:** 60 min without a break: 57 places in all 16 stages, 25 boss fights, 408 draws, 3740 actions. Every trait came up, no crash, lists right at every check,
  no script error. The slowest step of the script took 188 ms (at most 32 ms in the first eight minutes, then new longest steps of 141, 157 and 188 ms). Cause not known.
- **Both first runs ended in a crash of the game, caused by my jump to stage 16, checkpoint 8.** Not by the script: in a fresh game where the script was never
  switched on, the same jump (from stage 9) crashed in the same way. The four crash dumps agree: copy routine 14190A867, entry 4 of the picture upload queue
  (142638E70), checkpoint byte 6. The jump writes stage and checkpoint directly, which the game never does like this. From stage 14 it worked 6 of 6 times in a short
  test; why the previous stage matters is not known. The place is now left out of the test, and that part of the last stage was reached by playing the next day (below).
- **Giant blade, "20 damage":** an enemy that loses touch with a swing and touches it again is hit again; that is the game's own rule. On Steam once in about 50 swings
  (Flame Sword, enemy held in place by my test) and never in 68 watched ones; on GBA never in 264. Not changed.
- **Boss held in place (stage 4):** Wave hits from 110 px away about every second time (3 to 5 damage on a blade, 1 on a rod), a blade's Gemini 7 + 3, Spin 2. A rod's Gemini repeat falls into
  the boss's invincible time and does nothing.
- **Wall turret's laser (stage 9):** ID 0x22 on Steam too; Reflect behaves as Barrier there. DS: see below.
- **Carpet on a slope (stage 2, x 3392):** GBA and Steam give the same positions. The slope starts with a small wall: the carpet stops there and comes back.
- **Saving in the game with the script on:** works. Compared with a save without the script, only about five 8-byte blocks differ (probably time and checksum). Loading: see below.
- **Not tested:** a person playing.

## 2026-12-25: final boss, saving and loading on Steam; the wall laser on DS and GBA (new game, my own table)
- **Final boss, both forms, ending:** started at stage 16, checkpoint 7 (Dr. Weil's first form), beat him, and the game went on by itself to checkpoint 8 (second form,
  120 seconds). 13 + 4 draws in the first fight, 12 + 7 in the second: weapons hit, lists right at every check, no script error, no crash. My test lowered the boss's health to finish.
  In the talks, the ending (5 minutes) and the results screen the countdown was paused and the script wrote nothing wrong to see. Then the base, as after any stage.
- **Zero's invincible timer** (+FC) works as a test help, also against hazards. Gates do not open while it runs (told by the user).
- **Saving and loading with the script on:** saved in an empty slot, closed the game, loaded it. With the script off the save is a normal one: base, rank, time, full health, bare
  Z-Knuckle. With the script on, weapons and traits are back at once, also in the next stage.
- **The wall turret's laser goes through every shield.** DS (J, stage 9, x 8240): the same path and the same 3 damage without a shield, with Barrier (all five shields), with Reflect,
  and with the game's own five shields held up. GBA (J): the same for none, Barrier, Reflect and two held shields. So "only blocked" was wrong: it is the game's rule, and Reflect now leaves it alone.
  Control on DS, Reflect without the fix: it takes parts of the laser, Zero is not hurt, and the parts stay longer (gone at frame 517 instead of 400).
- **Slow steps:** 15 more minutes of mixed play on Steam (14 places, 8 bosses, 99 draws): 55074 steps, the longest 31 ms, Cheat Engine's memory 168 to 176 MB. The 141 to 188 ms steps of
  the night did not come back; cause still not known.

## 2026-12-25: Card Key shuffle (GBA J/US, DS J/US, mGBA, Steam)
- **How it works:** the thrust (object ID 0x30) has its own timer, apart from Zero's animation. Holding both back for 8 frames keeps the arm out: 9 frames until the card explodes (4 out, 5 held),
  5 until the new weapon is in the hand, about 5 frames with the arm out, 4 back. Only Zero's animation held: the arm stays, the thrust ends early.
- **Pictures:** the held weapon is one picture from five sheets, the explosion is the game's own. Both are shown with the shared effect object also used for the carpet's dust.
  Picture data is the same on GBA J and US, on DS J and US, and in 36 DS memory dumps from different stages. Steam has the DS data, moved by one constant; the script takes it from the thrust.
- **Checked:** all 54 weapons in the hand on GBA and DS (J and US), 53 on Steam (its pool has no Gear Bomb); Gemini, Wave, Spin, Giant, Orbit cards; both directions; mashing (9 shuffles in 300 frames),
  with Rapid, with R, with the menu opened in the middle of a thrust, leaving the stage in the middle of a thrust: the object lists stayed right. mGBA dev build: five weapons and mashing.
- **Steam:** the same timeline frame by frame as DS. 9 minutes of random play with the Card Key in every pair: 9 places, 59 draws, no error, lists right at every check.
  One slow step of 156 ms (all others up to 32 ms), as in the long night test; cause still not known.
- **Damage, Steam, enemy held in place, shuffle on and off by turns:** 4 per hit, Heavy 8, the same with and without; the hit rates were alike too (the misses come from holding the enemy).
- **Not tested:** mGBA 0.10.5; a person playing.

## 2026-12-25: switches and vines react to any weapon (GBA J/US, DS J/US, Steam)
- **Switches (Teleporter Base):** the game notes other attacks on a switch (0x08 in its hit word) but only the empty Z-Knuckle's grab (0x20000) pulls it. A pull sets +B4 and one bit in two
  lists. The script does the same after any hit. All 54 weapons pull a switch from right in front of it; most shots, bombs and rods also from further away.
- **Vines (Subterranean Forest):** a cut stalk grows back; state 4 removes it. All weapons but the Lamp's plain light clear the six stalks (GBA J: all 54 tried; GBA US and DS: seven weapons).
- **Right in front of them** many attacks start behind the target and miss. So attacking within 44 pixels, looking at it, counts as a hit. First idea, the mark "touched by Zero" (0x04), was
  wrong: it stays set after Zero has left.
- **Same as real pulls:** four switches pulled with weapons, or by the empty Z-Knuckle with the setting off: the same bits, and the same scene in the middle room (GBA J, a finished mission: back to the base).
  In a running mission (GBA US, DS J and US) the operator's message comes, then WARNING and the boss. With three switches nothing happens (GBA US).
- **DS, first list:** a guess (stage ID - 0x5C, as on GBA) was wrong, the script wrote a byte elsewhere and no boss came. Comparing the memory before and after real pulls gave the right address.
- **DS freeze, only in tests:** putting Zero from the last switch straight into the middle room freezes the game, also after four real pulls. Walking in is fine.
- **Open:** in one DS run the corridor's door to the middle room stayed shut for the 10 seconds Zero walked against it. It opened in the next 31 full runs and in 24 tries from one savestate. Cause not known.
- **Also checked:** nothing happens by itself in 2500 frames; setting off = as in the game; the empty Z-Knuckle still pulls switches; vines go at its first hit.
- **Steam:** the lists found the same way (real pulls with the script off). Four switches pulled with Card Key, Hive Bomb, Iron Pipe and Beam Shot: the message, then the boss, as after four
  real pulls. Lamp and Electric Rod (Spin) pull too. Vines: Beam Shot, Spread Shot (Homing), Ice Shield, Iron Pipe, Hive Bomb and Card Key clear all six stalks, the plain Lamp none.
  Setting off: nothing happens. Object lists right at every check, no script error, the longest step 16 ms.
- **Small:** a hit made while the setting is off counts when it is turned on later (the mark 0x08 stays set too).
- **mGBA (dev build, GBA J):** all four switches pulled with weapons; with the setting off nothing (tried on two). Vines: Beam Shot, Iron Pipe and Hive Bomb clear all six stalks, the plain Lamp
  none, setting off none.
- **Not tested:** mGBA 0.10.5; a person playing.

## 2026-12-25: bugs from the first play test of 2.0 (mGBA; GBA J)
- **Traits stopped until the next scene change (GBA only):** the pool of weapon objects starts at 020379B0, not 02038110 (that is slot 8 of 24). With more than 16 objects the list looked
  wrong and the script switched the visible traits off until the next scene. 4 times in 13500 frames of random play before, never in 27000 after, with up to 24 objects. Shots in slots 0-7
  also got no damage, speed or element. DS has the right start (checked: 0215211C, 24 slots). Now a wrong list is only skipped for that frame.
- **Triple after the Card Key:** slots keep the hit data of the object before, so the gun in Zero's hand (ID 03) looked like an attack and was tripled itself. Now ID 03 is never an attack.
  All 30 shots and bombs: the same number of objects from the Card Key as from a draw.
- **Triple with B mashed:** 02036700 stays 3 from one shot to the next, 02036701 goes back to 1. Only the first shot was tripled. Now every one (10 weapons GBA, 4 DS).
- **Spin (Hammer) missing:** a bomb or shot of the other weapon still in the air was taken for the swing. IDs of shots and bombs now never count as a swing (Spin, Wave, Giant, Gemini).
- **Checked, no fault found:** Orbit with all 54 weapons in both slots; SELECT during an attack does nothing in the game itself. Pause menu: traits go on (BizHawk 8 cases x 3; mGBA dev 5).
  Homing Rising Bomb turns to its target.
- **mGBA dev after the fix:** Orbit (4 weapons), Triple mashed and from the Card Key, Hammer Spin after Hive Bomb.
- **Open:** (cause found and fixed, see "color rows" below) wrong colors of the beam in the last part of the Particle Beam stage (Heat Genblem). Not seen yet. Suspect: the colors that floating shields, the Card Key's new weapon and
  Gemini write into a free color row are never put back. Stage 7 is the Artificial Sun (0.0 % on the screen), not this one.
- **Steam:** not tested with these changes (the gun has ID 03 there too).

## 2026-12-25: a play log (GBA, DS)
- **What:** `z4dd_log.txt` next to the script: settings, draws, Card Key, weapon in hand, attacks and copies, scenes, hits, deaths, wrong lists, color rows taken, errors. L + R + Down for one second
  writes a mark and a snapshot (objects, sprite colors). Lines are written once per second, only when there are new ones. Off on Steam.
- **Checked:** GBA J in BizHawk and the mGBA dev build, DS J in BizHawk: log and mark written, no error.
- **Buttons:** the game's own copy (0202E914) is not updated all the time, so the mark reads the console's register. In mGBA that must be the last call of the frame (docs/emu_api.md).
- **Not tested:** mGBA 0.10.5.

## 2026-12-25: Spin and Gemini cost damage on bosses (GBA J, DS J/US)
- **Reported:** a Hammer with Spin does 1 damage to a boss. **Cause:** the half-damage copy hits first, the boss is then invincible, and the swing itself does nothing. Six button rhythms of 360 frames
  each, 44 px away, two bosses: Flame Sword 165 and 160 without a trait, Spin 136 and 120, Gemini 124 and 113; MagPunch 64 and 60, Spin 45 and 52. The copy's touch on an invincible boss also delays the next swing.
- **Fix (Spin, Wave, Gemini):** a copy's hit does not start the boss's timer; the copies hit nothing for that time instead, nor while the timer runs. Now Flame Sword Spin 189 and 174, Gemini 186 and 176;
  MagPunch 72-76; Mega Hammer Spin 140 and 150, as without, Gemini 183 and 166. Never below "no trait" in the average. Wave as before.
- **How a hit is seen:** the boss's timer goes up while a copy has status bit 4. The copy's "opponent" is no use: it holds the last thing touched, often another part of the boss.
- **Out of the hammer's reach** only the copy hits (halved, and these two bosses halve again: 10 -> 2).
- DS: one boss, never below "no trait". Steam: offline tests only.

## 2026-12-25: sub-tanks after deaths and missions, Wave of the rods (GBA J, DS J/US)
- **Sub-tanks "sometimes" not refilled:** after a mission the game loads the base (stage 11) with a scene in which the in-game time stands still, then opens a menu (mode 05, not looked at; probably to save).
  The script refilled only while the time ran. It also never refilled after a death: the game keeps the used tanks.
- **Now:** a death or a new stage number asks for a refill; it is done as soon as the game mode is 0400 again, and every frame until Zero is in control (one frame after a respawn the game
  writes the old values back). A savestate from another stage does not count as a new stage. Seen: deaths on GBA and DS, the first boss to the base in mGBA (GBA). Game over: the game loads the saved tanks (full in this save).
- **All parts** are on by default (user's wish); they go into the save, as the recipes.
- **Wave, rods:** the part with flag 0x40 has the angle of the thrust at +24: 00 forward, 40 up, 20 between, E0 forward and down. The waves fly that way now, all 12 rods on GBA, 3 on DS.
  The Electric Nail's spark has no left or right of its own and flew backwards before.
- **Steam:** offline tests only.

## 2026-12-25: Giant does 2x damage (user's wish; it is rare, 5%)
- Blades and rods only; not shields or the Lamp's light. The larger hit area is a copy in RAM, so the damage is doubled there and in the weapon object.
- **GBA J:** all 17 blades and rods, enemy 24, 48 and 62 px away: every hit exactly twice the normal one, also a swing's first hit. Two bosses: the same. **DS US:** one boss, three weapons: twice or more
  (more hits through the larger reach). **Steam:** offline tests only.

## 2026-12-25: color rows are borrowed now (wrong beam colors in the Particle Beam stage; GBA J/US, DS J/US)
- **Cause:** the game loads most sprite color rows once, when a part of a stage starts, and never again. The script wrote its own colors into rows that were not on the screen at that
  moment and left them there. Stage 03, state s03_04: row 6 = the beam, row 4 = the big boss, row 5 = scraps; one write into any of them stays until the part ends.
  With a floating shield (row 3) and the Card Key shuffle, the script took row 4, or 6 or 7 when 4 was in use. The friend's exact moment was not replayed.
- **Everywhere, not only stage 03:** shield + Card Key + a Gemini swing, then compare the rows. Changed for good with the old script: GBA J 71 of 71 states, GBA US 15 of 16, DS J 19 of 20, DS US 21 of 21.
  With the new one: only what the game changes by itself with plain weapons, and DS row 1, where the game puts a shield's colors when it starts one.
- **Which rows (98 GBA states, 320 frames of walking each):** never on the screen: 1, 2, 3, 12; 4, 6 and 7 in most stages. Row 1: the shots of 0301, 0305, 0306, 0309, 050B; Gemini left it red.
  DS (131 states): never 2, 6, 9; row 1 once; 3 always on J; 4 in many boss rooms; 14 and 15 rarely.
- **Now:** a row is borrowed: the first free one of FREE_ROWS (GBA 3, 1, 7, 6, 4; DS 9, 1, 14, 15, 11, 4; Steam 9, 14, 15, 11, 4), its colors are kept and come back 3 frames after the
  end (sooner, the ended shield was black for one frame). Colors the game loads meanwhile stay. Gemini borrows only while its copies are there; on Steam it always used row 4, a boss row.
- **Steam:** offline tests only.

## 2026-12-25: the published 2.0-beta.1 in mGBA 0.10.5 (GBA J)
- No fault: Triple (also mashed and after the pause menu), Homing, Recoil, Ice, Gemini, Spin (also after a bomb), Wave in four directions, Giant, RGB, Orbit, four shields, Card Key, sub-tanks after a death,
  hits on the boss of stage 10, 65 s of random play at 59.5 fps with 6 draws. Lists right, no script error.

## Skipping scenes: how the game does it (2026-12-25, GBA J, BizHawk; study only, nothing built)

- **Scene = a list of 8-byte commands** (command, sub, u16, u32; FF ends). Runner at `0x0202E920` (+0C current command, +D4 wait), running while bit 0 of `0x0202E922` is set. Lists per stage: ROM `0x08842CF8`; start a scene: `0x080275F0`; commands: `0x08842C54` (41).
- **The game's skip** (`0x0801F80C`): Start pressed and bit 0x80 of `0x0202E918` on -> game mode 0xF00, then the stage is loaded again at the checkpoint (`0x0202E912`; `0x0202E913` replaces it unless FF). Command 1F sub 0 turns the bit on, 1F sub 1 off.
- **So a skip needs a checkpoint behind the scene.** The stage's code sets it (`0x0801F63C`) right beside the start of most scenes that allow a skip.
- **No "seen once" check found** in that code (only bit 0x40 of `0x0202E8B4`, 0 in all our states). New game, opening scene of stage 1: Start skipped it at the first viewing (free at frame 826 against 3995). The test copy had other save slots in use.
- **Without command 1F:** 15 of the 16 base scenes (stage 11), the operator's short messages, some scenes at the end of missions.
- **Tried:** bit 0x80 forced on during every scene with Start pressed again and again: 9 of 10 stages never got free, because the arrival itself was skipped and loaded again each time. Waits set to 0: stage 1's opening got stuck, 15 others fine.
- **Built (`FAST_SCENES`, GBA): hold Start = the scene runs fast.** No checkpoint is needed: every command is still played. While `0x02000760` (held buttons) has Start:
  waits (`0x0202E9F4`) lose 7 more frames per frame, never below 1; a message (`0x0202F388`: +0C 1/2 open, +0D step, +10 opening/closing, +20 next page) loses its next pages and closes.
  Text with the byte F6 (a question) is left to the player.
- **Full waits while Zero moves or the scene presses buttons for him** (`0x0202EA68`): else he jumped too early in stage 1's opening, missed the place the scene waits for, and it hung.
- **Checked:** base scenes 3-15 started by hand: all ended, the longest 5662 -> 966 frames, another 4192 -> 344; with the real script 7, 9, 13, 14: same progress flags as without Start.
  Openings of 16 stages (J) and 5 (US): same place, checkpoint and flags. mGBA dev build, `boss_low`: from the first boss's defeat to free play in the base, with results and save menu, 48 s;
  without Start, pressing A, the first scene was not over after 100 s.
- **Not checked:** the real scenes after 4 missions and after the second Area Zero (only scenes 9, 13, 14... started by hand), the ending, mGBA 0.10.5. Steam: not built.

## Fast scenes on DS (2026-12-25, J and US, BizHawk)
- **Same runner, other places:** RUNNER `0x021452F8`, message box `0x0214649C`, held buttons `0x020335B4` (US: -0x1D00, the buttons are at the same place). Scenes and texts are in RAM, so a list starts with address byte 02.
- **Openings:** 8 stages each on J and US with the game's own skip blocked: same end with and without Start (stage 1: 3707 -> 1425 frames, others 477-1151 -> about 260).
- **Base scenes started by hand:** 3-8, 10-12 on J and US, 9, 14 and 15 on US: same last command, mode and flags (14: 5993 -> 1002 frames, 9: 4523 -> 376, 15: 1103 -> 98). Scene 13: ended with Start, not compared.
- **Scene 9 has the game's own skip,** allowed a few frames after it starts. Start arriving just then skips it, as without the script.
- **First boss to the base, Start held (US):** free in the base 2388 frames after the boss, results screen included. Without Start, tapping A, the scene after the results was not over 8300 frames later.
- **First boss to the base (J):** the same way with and without Start: results, base scenes 14 and 3, then stage 0E. Arrived there about 3170 frames after the boss with Start held, 15660 without.
- **Log mark on DS:** BizHawk's `0x04000130` reads 0 on DS (= all pressed): one false MARK after a second and never a real one, in beta 1 too. Now `0x020335B4` is read there (L + R + Down = 0x380).

## Wave with its own pictures (2026-12-26, GBA J/US and DS J/US)
- **Why:** friends found the flying copy of the blade ugly. Chosen by the user from previews: the Z-Saber's crescent in the trait's color with a trail, dash dust only for a swing on the ground; for rods a second Zero with the whole rod.
- **Timing:** the crescent comes 2 frames after the swing's arc can hit and is drawn behind it (layer 0x14; weapon 0x10, trail 0x18). In front of the arc it looked wrong.
- **Same pixels on GBA and DS.** On DS the tile numbers in the sheet are a quarter (128 bytes per tile). The picture looks to the right by itself, Zero's own to the left.
- **Rods:** the main part (flags 0x41) knows the direction; a spark that is ready earlier waits for it. Bee Rod, Heat Sabre and Steel Claw are ready twice per thrust: the second hit flies unseen.
  Long Snapper needs 9 slots; lowest free seen 11 of 24 (Tang Rod 9). With less room only the rod flies, as before.
- **Damage against the version before:** the same for 5 blades and 11 rods at 90 px, GBA and DS, except Electric Nail (0604): its spark no longer flies as a wave of its own, one hit of 3 per thrust (before: sometimes two).
  The first hit area ended 4 px above the floor and missed low enemies on DS; it now reaches Zero's feet.
- **Bosses of stage 10 (GBA), 100 px away:** the same or more; the crescent is higher than the old copies and hits a boss they flew under.
- **Random play:** GBA 6 places x 2500 frames, DS 6 x 1500, Wave with and without a floating shield: lists right, no script error. mGBA dev build and 0.10.5: fine too (blades, rods). Steam: next section.

## The new Wave on Steam, and a crash there (2026-12-26)
- **Built:** the same crescent, dash dust and flying Zero. The DS numbers of the sheets are moved by one constant on Steam; the script finds it from the swing's own sheet and checks how the crescent's sheet starts. If that fails, Wave is the old copy of the weapon.
- **Seen in pictures:** crescent, dust, Long Snapper forward and up with the flying Zero, Electric Nail.
- **Crash (jump to address 0):** the script puts back a slot's old values when a copy ends. In a slot the game never used, the old draw function is 0, and the game draws an ended object once more. Now the draw function stays filled in. The same code is in 2.0-beta.2, so that version can crash on Steam too (rare: it needs a slot nobody has used yet).
- **First attack:** it was not tinted on Steam, because the colors on the screen are only loaded when they change. The row on the screen is recolored now, and put back.
- **Long random play:** 20 min, 19 places, 9 bosses, 134 draws with all traits: every list right, no script error, no crash; slowest step 47 ms.

## The play log on Steam (2026-12-26)
- **Was missing:** only because Cheat Engine knows the table's folder first when the box is ticked, and three addresses were GBA ones.
- **Now:** `z4dd_log.txt` next to the table. The snapshot of a mark has no sprite counts there (the game keeps its sprite list elsewhere).
- **Buttons:** `0x14256DDC0`, u16 with the GBA bits (Start 8), held buttons; also right in scenes and pause. Zero's own copy (`Zero+250`) stands still there.
- **Checked in the game:** settings, draws, attacks, R, scenes, a death, stages, one mark after 1 s of L + R + Down, written once per second.

## Fast scenes on Steam, and fixes checked in the game (2026-12-26)
- **Addresses:** scene runner `0x1423FE6D0` (+02 bit 0 on, +10 u64 command, +13C wait, +1CC the buttons it presses for Zero, 8000 = none), commands are 16 bytes in `0x141xxxxxx`;
  message box `0x1426377F0` (same as GBA up to +10, then u64 pointers: +18 text, +20 this page, +28 next page). Bit 0x80 of `0x1423FE6C8`: the game's own skip is allowed (scene already seen).
- **How found:** memory before and after the first message of the opening; the buttons by pressing Left and Right in a scene and looking for bytes that follow.
- **Times, Start held against pressing the button at each message:** opening 35.5 s / 68.3 s, stage 2 4.0 / 20.3 s, stage 4 9.8 / 16.6 s, stage 8 4.0 / 11.1 s. Zero ends at the same place; opening and stage 4: the same commands in the same order.
  The bit for the game's own skip was switched off for this, as in a scene never seen.
- **Not checked:** the scenes after 4 missions and after the second Area Zero, the ending.
- **Spin, Gemini on a boss** (stage 4, 9-11 runs of 4.6 s each): Flame Sword 10.9 without a trait, Spin 10.7, Gemini 9.4; Mega Hammer 6.4, Spin 7.7, Gemini 7.7. The boss moves on, so these numbers are rough; no loss beyond that.
- **On an enemy:** Flame Sword 10, Giant 10 + 10, Gemini 10 + 5. Triple is also tripled when B is mashed. Hammer Spin after a Hive Bomb: 3 swings, 3 copies. Borrowed color rows get their colors back.
- **Free color row:** the address for the sprite list was empty on Steam, so a floating shield could take a row in use. Now the script looks at the row each object names (+3B).

## Spin turned the wrong way for a Zero who looks to the left (2026-12-26)
- **Asked by the user; found:** the copy went round the right way (clockwise to the right, counter-clockwise to the left), but to the left its picture turned the other way: the draw function negates the angle (+24) of a mirrored object, and the script had mirrored it too.
- **Fix:** the same angle for both sides. **Checked by pictures, left and right:** Flame Sword, Mega Hammer, Bee Rod on GBA J and DS J, the sword also on DS US. Steam: its draw function (`140506E40`) negates the angle in the same way; seen in the game with the same three weapons, both sides right.
- **Orbit** (sword, hammer, GBA) was right on both sides.

## Late scenes, the ending and a long play on Steam (2026-12-26)
- **Scene lists:** table per stage at `0x141C667D0 + 8 * stage`; the base (17) has 16 scenes, stage 18 is the ending (225 commands). Started by hand: pointer to runner +08 and +10, bit 0 of +02.
- **All 16 base scenes with Start held:** all ended. Against pressing the button at each message, same last command, place and game mode: 9 17 / 116 s, 11 7 / 86 s, 13 15 / 164 s, 14 23 / 156 s, 15 4.5 / 27 s.
  The test pressed late at some messages, so the times without Start are a bit long. Ciel's question at the end of 7 (save?) waits for the player, also with Start held.
- **Ending, Start held:** about 3 minutes (5 without a key); the credits keep about their own speed. It ends in the base, at the question whether to save.
- **Not checked:** the same scenes reached by really playing 4 missions and the second Area Zero.
- **Random play, 25 minutes, log on:** 24 places, 11 bosses, 169 draws; no bad list, no error, no crash; slowest step 141 ms, once.

## Idea, dropped: a real skip with our own checkpoints (2026-12-26)
- **Dropped after beta 4.** Hold Start now takes about 1-5 s for base talks and under 1 s for most openings; a skip would have to load the stage again. The longest scene left, stage 1's opening (11 s), can already be skipped with the game's own Start.
- **Marking each scene's start and end by hand** does not help: the command lists already show both. What a scene changes in between is the problem (point 3).
- **Question:** the game's skip loads the stage again at a checkpoint, and most scenes have none behind them (see "Skipping scenes"). Could the script provide it?
- **Yes, scene by scene.** The checkpoint is a number in memory (GBA `0x0202E912`; `0x0202E913` replaces it unless FF). Each scene would need:
  1. a checkpoint the stage already has, right behind the scene; else the script also has to place Zero after the load;
  2. the mark that says the scene is over, else it starts again after the load (the endless loop of 9 of 10 stages when the skip was forced on);
  3. everything the scene itself changes (progress, next mission, doors). A missed one could get into the player's save and show up much later.
- **Cost:** finding and testing these for every scene, on GBA, DS and Steam. Hold Start is one rule for all scenes, and the game does its own steps.
- **Look at it again only** if a player names a scene that still feels slow with Start held; then that scene alone.

## Hold Start in mGBA 0.10.5 (2026-12-26, GBA J, the published 2.0-beta.3)
- **Openings, Start held:** stages 1, 2, 4, 8, 10: 1352, 192, 549, 192, 192 frames. Pressing A instead: stages 2, 4, 8 in 699, 774, 439 frames; same last command, checkpoint and place.
- **Base scenes 3-15 started by hand, Start held:** all ended, 27 to 964 frames. Pressing A: 9 4354 -> 344, 11 2551 -> 155, 13 3193 -> 492, 15 819 -> 97 frames; same last command and place.
- **Scene 7** ends with Ciel's question (save?): it waits for the player, as it should.
- No script error; 59-60 fps. The game's own skip was blocked for the test. Not checked: the ending, the US ROM, the scenes reached by playing.

## Faster hold Start (2026-12-26, GBA and DS; Steam: next section)
- **Waits** end at once when Zero has stood still for more than 3 frames; ducking (scene button Down alone) counts as standing. Before: 7 frames per frame.
- **Fades:** runner +144, low half = which one (2, 6, 10 out, 1, 5, 9 in), high half = 0-40. Set to 40 the game draws the final picture itself.
- **Stage title and "mission start":** command 16.00 waits for the object at runner +154. Object 3 (title): one count at +12 to exactly A0. Object 14: step at +0E, kind at +10, count at +12.
  In GBA these objects are at `0x03xxxxxx`; on DS the fields from +0C on are 4 bytes later.
- **Pictures by the scene's clock** (+D0): 25.01 and 25.04 act at exactly B0, 25.07 at C0, 25.0A (19 ending pictures) fades from 150 to 190 and ends after 1AE. The clock is set to 2 frames before.
- **A trap, seen only in the pictures, not in the data:** command 1B.01 starts the red alarm in the base (scenes 3, 5, 11, 13), which changes the colors for up to 62 frames.
  A fade to black in that time came back lit, without Zero. Now a fade out waits until 66 frames after the last 1B.01.
- **Frames, Start held, GBA J (pressing A -> beta 3 -> now):** base scene 9 2997 -> 343 -> 133, 13 3103 -> 492 -> about 250, 14 3723 -> 965 -> 134; stage 1's opening 3379 -> 1377 -> about 690; other openings 196 -> 196 -> 8; ending 16538 -> 9441 -> 388.
  Scenes 3 and 5 are about as before (alarm).
- **DS (beta 3 -> now):** scene 13 535 -> 284, 14 (US) 1002 -> 219, stage 1's opening 1386 -> 716, other openings 216 -> 45, stage 4's 576 -> 413.
- **Checked, old against new:** GBA J base scenes 3-15, ending, 10 openings: same place, checkpoint, mode, objects, progress data and end picture (one random number differs). All 252 scenes of stages 1-16 started by hand: none hangs that ended before.
  DS J and US: base scenes and 9 openings, same end. J scene 14 does not end in this test, with beta 3 neither. mGBA 0.10.5: openings 1, 2, 5, base 3, 11, 13, 14. mGBA dev: first boss to the base.
- **Not checked:** scenes reached by playing 4 missions and the second Area Zero; the ending on DS; Steam.

## Faster hold Start on Steam, and the lost save question (2026-12-26)
- **Runner on Steam:** clock +138 (wait +13C right after it), fade +1C8 (which one u16, progress u16 0-40), banner pointer +1D8. The banner object's fields from +0C on are 12 bytes later, its id at +11.
  Clock and fade read live; the banner handler (16.00, `140313DC0`) and the picture command (25, `140314670`) in the program's code. Clock values B0, C0, 1AE and banner counts as on GBA.
- **Why Steam was slower:** the script follows the in-game time, which stands still in scenes, so it ran only every 0.1 s there. Now it also follows the scene's clock: every frame.
- **Seconds, Start held (beta 3 -> now):** base scene 9 17 -> 2.5, 13 15 -> 4.6, 14 23 -> 2.4; most openings 0.4 (8-19 played normally), stage 1's 11, stage 4's 6.5; ending about 180 -> 8.
- **A bug in all versions since hold Start, beta 3 too (GBA J, DS J and US, Steam):** after base scene 7 Ciel asks whether to save. The game puts that question into the box as the "next page" while her last line closes;
  the script erased it with the other pages. The box then showed her old line with an arrow, and A opened the save menu.
  Now only pages of the same message are erased. Checked on all four: the question is complete and waits for the player.
- **Checked:** Steam base scenes 3-6, 8-15 (3-6, 10 against normal play: same place, mode and picture), openings of stages 1-8 and 10 (2, 3, 5, 6 against normal play), the ending into the base, a few minutes of random play.
  GBA J: all scenes of the list above again, same ends.
- **Not checked:** scenes reached by playing 4 missions and the second Area Zero; normal play of 8, 9, 13, 14 on Steam to the end (too slow for the test).

## 2026-12-26: Steam: keyboard mapping for the whole collection (read offline, tested without the game)
- **One reader for everything:** 141428D50 puts all keys (DirectInput or GetAsyncKeyState) into 256 bits; both ways meet at 141428ED4. Held bits: [142AAE288]+138.
- **The game's two layouts** (option "Keyboard Type", byte [1429C06D8]+43C): pairs of u32 at 1423DDA00. Menus (14128D710), the touch cursor (14128DCE0)
  and the choice of key or gamepad pictures (14128E160) have their keys fixed in the code, so changing the table is not enough.
- **Built:** `lua/steam_keys.lua`, box 2 of the Cheat Engine table: a jump at 141428ED4 exchanges the keys before the game looks at them.
- **Tested:** the game's own routine from a memory picture, run with the change: every key, both ways, 5000 random groups, no difference from the map.
  Real Cheat Engine against a stand-in: form, on, off, changed Keyboard Type. The running game: see the next section.

## 2026-12-26: Steam: keyboard mapping in the running game, and the key pictures
- **Keys, in the game (the arrows layout, DirectInput):** with 17 of the 19 keys moved (not Esc and Enter), the collection menu, Zero 4's title and the first stage of a new game follow
  the new keys, and the old keys do nothing. Seen in Zero 4: left, right, jump and dash move Zero; A, X, Y and RB arrive as button bits 1, 400, 800 and 100. No attack was seen.
- **Together with the randomizer:** both boxes on, the keys still arrive right and a draw is shown. Changing the keyboard type byte is followed within
  about a second (changed in memory, not through the option screen). Unticking box 2 puts the original code back and the old keys work again.
- **Key pictures:** one Direct3D 9 texture (512 x 512, DXT5, managed memory), found through its name `Font\IconFont\btn_icon_pcb_00_ID_HQ`. The device was
  made with the multithread flag (creation flags 46), so it can be locked and written from Cheat Engine. Tried by hand in the pause menu: the X picture
  copied over Space showed at once, and copying Space back gave the original sheet again.
- **Built after that:** the script draws the player's keys into that sheet and keeps the original to put it back. Tested with real Cheat Engine against a
  stand-in whose two texture calls are imitated: only the right cells change; Game default, the picture option off and box 2 off restore the sheet exactly.

## 2026-12-26: Steam: keyboard mapping, second turn: pictures and the other games
- **Names:** the option screen calls the arrows layout "Type 1" (byte 1) and the WASD layout "Type 2" (byte 0). Notes above use the internal order, 0 = Type 1.
- **Pictures drawn by the script in the game:** right in the collection menus, the menu during a game, and the pause screens of Zero 1, 3, 4 and ZX Advent.
- **Found and fixed:** after a change of the keyboard type, or box 2 off, some pictures stayed old. The new ones were in the texture, but the game had copied it
  to the graphics card while it was half drawn. AddDirtyRect after UnlockRect makes it copy again. Then 12 of 12 changes (box off and on, 6 times) were right.
- **Played with moved keys, new games only:** Zero 1, 3, 4 and ZX Advent (J and English): walk, jump, dash, pause; attack seen in Zero 1 and 4. Zero 2 and ZX
  only at the title, because an assist save was there. The touch cursor moved in all four directions (ZX title demo).
- **Both layouts** changed on the real option screen; WASD layout played in ZX Advent. LT and RT arrive, but do nothing in Zero 4.
- **Hold Start:** with other keys moved, stage 1's opening took 11.4 s, as before. Start itself on F opens and closes Zero 4's pause screen.
- One drawing takes about 0.5 s in Cheat Engine, only when the keys change.
- **Not tested:** play in Zero 2 and ZX; hold Start in a scene with Start itself moved; the form's look on other screen scales.

## 2026-12-26: Carpet hurts what it flies into (GBA J and US, BizHawk and mGBA dev, hidden)
- **How:** as Recoil, an unseen object with its own hit data: 48 x 20 px, 6 px ahead of the carpet, damage `ram` of the trait (6). Only faster than
  2 px a frame (when its red shadows are seen). After a hit none for 30 frames: that is one hit for an enemy it passes, one per 31 frames if it stays in it.
- **Weapons:** shots, bombs and blades of Zero hit the same enemy as often as without it (3 kinds of enemies, 1000 HP). Bosses take half (3 of 6) and
  are not protected by it: four bosses, Zero's shots hit in the same frames as before.
- **Enemies' HP** (most seen, 16 kinds): 4 (01, 02), 5 (0E), 6 (22, 5D), 7 (23), 8 (0F, 1E, 1F, 3A, 67, 68), 10 (18, 1D), 24 (44), 64 (39). One hit of 4 ends 2 kinds, 6: 5, 8: 12.
- **32 rides in 16 places, J:** 11 hits; Zero himself was hurt 6 times without it, 5 with 6 or 8. It does not make a ride safe.
- **Stage objects:** vines and the switches react to it as to any other attack (one vine, one switch tried). 1 other solid object of 32 took damage (13 in stage 0A).
- **Lists right, nothing left over, no script errors:** pause, death, 6 re-draws, Carpet to Carpet, R again and again, savestate, stage change, ten traits of the other
  weapon, 10800 frames of random play; US 20 rides; mGBA dev 60 fps, 0.2-0.4 ms a frame.
- **Not tested:** Steam (offline tests only), whole boss fights. DS and mGBA 0.10.5: next section.

## 2026-12-27: Carpet's 6 damage on the DS (J and US, BizHawk, hidden), and mGBA 0.10.5
- User: 6 it is; vines and switches stay as they are. The script needed no change for the DS.
- **Rides:** J 32 in 16 places, 6 hits; US 14 in 7, 5 hits; the same enemies lose the same HP as on GBA (0F 8 to 2, 0C 6 to 0, 18 10 to 4, 00 14 to 8).
- **An enemy held at one place:** one hit when passed, one every 31 frames when it stays in it. Zero's shots and blade (blade: J only) hit as often as without it.
- **Nothing while it waits or is stopped:** a boss held on a waiting carpet for 88 frames: 0. At a wall the hits end when it stops.
- **Bosses:** 3 of 6. J 7 bosses, US 3. In one J fight the carpet hit in frame 45 and Zero's shot in frame 66, as without it. In the other fights only one of the two
  reached the boss.
- **Vines and a switch:** 2 of 6 vines cut in one flight, the right switch in stage 0E pulled (J and US).
- **Pause, death and respawn, 4 re-draws, Carpet to Carpet, R again and again, R in flight, savestate, stage change, five traits of the other weapon** (J and US), random play
  J 8000 and US 3500 frames: lists right in every frame, what hits is gone with the carpet, no script errors, at least 6 weapon slots free.
- **Time:** 0.5-0.6 ms a frame, most 4-6 ms; 59 ms once with six emulators running (0.47 and 3 ms without damage).
- **mGBA 0.10.5** (GBA J): 280 carpet frames with five shields, 60 fps, weapon list right, nothing left over, no error. No enemy was hit there.

## 2026-12-27: Carpet's 6 damage on Steam
- The script needed no change. An enemy (18, held at 200 HP): 6 when passed, 6 every 0.5 s when it stays in it, 0 while the carpet waits (228 reads).
  With Zero shooting, his shot and the carpet hit 0.07 s apart.
- **Boss (stage 4, one boss):** 3 of 6 with no shot fired, two hits in a ride. In one of two rides with shots, Zero's shot hit 0.02 s after the carpet.
- **Vines (stage 6):** one flight cuts one of six stalks, none with the damage off. The switches were not tried on Steam.
- **Pause, death and respawn, re-draw to Reflect and to another Carpet, R in flight, box off, stage change:** nothing left over, lists right.
  Random play with Carpet only, 14 s in each of three stages (few flights in it): lists right. Longest step 16 ms.
- **Not tested:** Save-Assist load during a flight, whole boss fights, other bosses.

## 2026-12-27: Heavy, Giant and Rapid missing on some hits (GBA J in mGBA dev, DS J in BizHawk, hidden)

- **Seen:** a few hits kept the damage without the trait: Flame Sword with Giant 10 instead of 20, with Rapid 10 instead of 5, a bomb with Heavy 14 instead of 28.
- **Cause:** for blades and explosions the script corrects the HP after the hit, and asks the enemy (+0x80) which attack it was. That is only the last thing the
  enemy touched. In all 13 cases it was Zero himself, touched in the same frame, so nothing was corrected.
- **Fix:** if the enemy names Zero, take the attack that hit something in this frame (+0x8C, bit 2) and names this enemy (+0x80), else another one that hit now.
  If only a copy made by a trait hit, nothing is corrected: its damage is right already. (The first try did not ask for bit 2: Giant 30 instead of 15 on enemy 0A, DS.)
- **GBA:** enemies held 30, 48 and 62 px from Zero, six weapon/trait pairs, one kind of enemy, compared with the game's own formula (0x08005B30):
  13 wrong hits before (three distances), 0 of 155 after (30 and 48 px).
- **DS J:** four kinds of enemies held 16 and 36 px away, two weapons, with and without traits. At 16 px the old script lost the trait on nearly every hit; now the damage is the
  same as at 36 px. That shows the bug depends on touching Zero.
- Zero could not be hurt in the tests; how often this happens in normal play is not known. **Not tested in the game:** US versions.
- **Steam (Japanese), new game:** enemies held 14 px away, Flame Sword (10 without a trait). Before: Heavy and Rapid 10 in every hit that touched Zero, Giant 10 in most.
  After: Heavy 20 (4 hits), Rapid 8 (3), Gyro Boomerang with Heavy 20 (2). Giant 20 in 179 of 179 hits on enemy 23 (90 of them with extra logging in the script).
  In an earlier 45 s run of the same script 2 of 39 Giant hits stayed at 10, both late in the swing. Not seen again and **not explained**; the test's own HP writes may be the cause.
- **Boss touching Zero (Steam, stage 4, id 7; Flame Sword 7 without a trait):** Heavy and Giant 7 before (6 hits), 14 after (6 hits).

## 2026-12-27: Damage numbers (GBA in mGBA and BizHawk, DS in BizHawk, hidden; Steam)

- **How:** an object in the game's own list of effects that does nothing, drawn by the game's normal draw function, sprite priority 0. Its picture (16 x 8 pixels)
  is drawn by the script; how it is put together stands in the last 8 bytes of its own slot. Colors: the lightest and darkest of sprite color row 0.
- **What is shown:** HP lost in the frame of the hit, after the traits' correction; for the last hit the game's formula: power x table[armor kind][element] / 4,
  9 = none; flags of armor +9 and enemy (GBA +AF): 80 double, 20 half; at least 1. Table: GBA J 0882B044, US 08827B00, DS J 020F9E54, US 020F6454, Steam 141C9BCA0.
- **Only Zero's attacks:** a boss (id 05) placed in stage 3 lost 5 HP in every frame to a stage object: one number per frame. Such damage is not shown.
- **Bosses:** id 09 (stage 6) never has flag bit 0; asking for it hid its armor. Bit 0 or bit 2 is right.
- **GBA, picture memory:** in 82 stage places almost no sprite tile is free, and the second Zero of Gemini and Wave uses the traits' own tiles. A number takes the pair
  that stays off the screen longest and moves when it is needed. Broken numbers: Gemini + Flame Sword 251 of 360 frames before, 0 of 374 now; Wave + rod 171 of 316 before,
  0 of 401 now. Left: a small hole in the second Zero for one frame at a move (13 and 7 frames in these runs).
- **DS:** tiles 3FC-3FF are not used by anything else; J and US 0 broken. Single bytes do not reach the picture memory: 32-bit writes.
- **Menus:** numbers go away when the game mode leaves free play (seen with the pause menu) or the message box is open. The second check is needed: when a
  boss talks, the mode stays free play. Four boss talks on DS J: a number in front of the box for 23-33 frames without it, 0 with it.
- **Time a frame, off / on (4 numbers):** BizHawk GBA 0.3-0.6 / 0.7-1.2 ms, with Gemini 0.8-1.0 / 1.2-1.3; DS 0.4 / 0.6, with Gemini 2.4 / 2.6-2.7. mGBA 0.10.5: 59 fps.
- **Steam:** Zero 4's damage routine is 140375320 (the other copies belong to other games of the collection). Same formula, rules and sprite format.
  Japanese, new game: Flame Sword 10, Heavy 20, Rapid 8, Gemini 5, rod with Wave 5 on enemies 02 and 23; boss 07 (stage 4) 7, 14, 5, 3: always the HP lost. In front of the
  light beams in the foreground of stage 2. Pause menu, box off, stage change: nothing left over, lists right. 9 minutes of random play: 85 numbers, no error, one missed frame in 29,000.
- **Not tested:** normal play; a text box on GBA and Steam while the mode stays free play.

## The Cyber-elf at level 5 in a new game, GBA (2026-12-28)
- **Wish:** no feeding of crystals from level 0 to 5. Prices (08881FC8 J, 08886198 US): 50, 100, 300, 600, 1000, 1500, 3500; 0 to 5 = 2050.
- **How the game does it:** when the elf joins, 0803A6DC (J), 0803A6E8 (US) writes its name's number to +F5 (Alouette: 3). In easy mode it also sets level 5, all three
  abilities 5 and capacity 15; in ultimate mode level 7 and capacity 21. In normal mode it leaves the level alone. In hard mode the menu allows no level.
- **So:** the script writes the level once, while +F5 is FF (no elf yet), the level is 0 and it is not hard mode. Capacity and the three settings are not changed.
- **Checked, J and US, BizHawk, real new game with an empty save:** level 5 from stage 1 on, kept into the base; the pause menu says "no elves carried" until the elf
  joins. The game's own handover with Alouette's dialogue, started by hand on a person in the base: levels 0-5 in the menu with the script, only 0 without it.
  Hard mode (byte held at 1): stays 0. Three states with an elf (level 3, 7) and one set to level 0: unchanged. mGBA dev build: a state from stage 1 gets level 5.
- **Not checked:** the way from stage 1 to Alouette played by hand, saving and loading in between, and the real hard mode. DS and Steam: not made yet.
- **The capacity is not a limit** (user; tried in the pause menu, J): with capacity 0 all three abilities go to 5, total 15. Going over it costs points on the
  result page (user). The game keeps the highest total used in a stage at 0202E8F0 (08117F18), and the result page shows it (0802A3EA). The points were not checked.

## The points on the result page, GBA J (2026-12-28, research only, nothing in the script)
- **This stage, 0202E8E0:** +00 pointer to the save's record (02035910), +05 s8 TOTAL, +08 u32 time, +0C u16 kills, +0E u16 damage, +12 u16 retries, +10 highest elf
  total, +11 capacity; points: +07/+14 mission, +15 time, +16 enemies, +17 damage, +18 retries, +19 weather, +1A s8 elf.
- **The save, 02035910:** +01 rank, +02 and +04 code name, +0C s16 SUM of all totals (0203591C), +10 bits of the cleared stages, +14 u8 number of missions (02035924).
  The average is not stored: the page divides sum by number each time (0802A4BE).
- **Calculated once, at the end of the mission (0801EA34):** mission 0-20. Time 20, -1 for each 10 s begun over the stage's limit (088427F8). Enemies: q = 10 * wanted
  (0884283C) / (kills / (retries + 1)); q up to 10: 15, up to 24: 25 - q, else 0. Damage 20 - (damage - 1) / 6, none: 20, over 120: 0. Retries 15 - 3 each, 0 from 5 on.
  Weather 10 or 0. Elf: -1 for each level over the capacity. Total = sum of the seven, 100 at most.
- **Rank** from the average (08842880): under 46 F 0, 46 E 1, 56 D 2, 66 C 3, 76 B 4, 86 A 5, 96 S 6.
- **Tried on the real page (mGBA, first boss, 85 points, level B; the formula gives the same seven numbers):** sum = 100 x number and rank 6 written after the
  calculation: average 100, S; total 85 and the seven items as they were. With +05 = 100 as well: total 100. The items are never read again for these two.
- **What the rank does:** four places in boss and enemy code (0806F182, 0807DE8C, 0807E384, 0807EA70) act differently from rank 5 (A) up. The EX skill of a stage
  comes from the weather points (0802A5A4), not from the rank. The code name is chosen in the same calculation, so a later write does not change it.
- **Not checked:** what exactly the bosses do then, saving and loading afterwards, US, DS, Steam.
- **Over 100 (tried on the same page):** average 999 and 9999 are shown right; the sum is s16, so sum = average x missions must stay under 32768 (999: up to 32
  missions). The total is s8: 127 at most, 200 shows as -56. A total of 999 works only as a picture: the digits in the map at 06001000, row 11, columns 22-24
  (tile 6107 + digit) written after the count-up. The level stays S.
- **Ranges, read from the drawn digits (14 pages):** total -128 to 127, then it wraps (128 shows -128, 255 shows -1). Average -32768 to 32767 with one mission,
  all five digits and the minus fit. Sum 32767: 2047 with 16 missions, 128 with 255. The next mission's points are added without a check: 32767 + 83 = -32686,
  rank F. So keep sum + 100 below 32768: average x missions up to 32667.
- **Another letter for the level (Z, ZZ; tried on the page and in the pause menu):** the page draws tile 6106 - rank, so only F to S; rank 7-9 gives broken blocks
  (menu: the digits 9, 8 ...). Leave the rank at 6 and draw instead. Page: own 8x8 picture in the empty tile 130 (0x06006600), map row 13 from column 17
  (0x060016A2) = 6130, two columns for ZZ; stays while the page is open. Menu: the letter is one tile wide, pictures CA (rows 5-7) and EA (rows 0-4) at 0x06004000
  hold the S; they are loaded again at each opening, so write each time. ZZ in one tile is hard to read there.
- **Code name (the text below the level; all shown and mixed on the page):** two parts, 02035914 prefix and 02035912 name (after stage 10: 02035917 and 02035916).
  Prefix, first one that fits (0801EBF4): 4 time 20, 3 time 18 up, 5 time 0, 6 enemies 15 and q up to 5, 7 damage 19 up, 8 damage 5 or less, 9 no retry, 10 elf
  penalty, 1 mission 20, 2 mission 0, 11 weather, 12 none of them; 0 at rank S. Texts 1-12: カンゼンシュギの ウラギリの ハヤテの イダテンの ドンソクの レイケツの ムキズの
  キズダラケの フジミの タリキホンガンの ユウカンな レイセイな. Name: 0 センシ; rank S 1-4 ユウシャ エイユウ キュウセイシュ ゴッド; else by the counter with over 70 % of the uses
  (+1C, +1E, +20): 5-7 ガンマン シューター スナイパー, 8-10 ケンシ ケンキャク ケンセイ, 11-13 アイアン/ブラスト/マスターフィスト; higher ones by repeating the style
  (table 0884289C); 14 ウェポンマスター.
  Drawn at map row 14 from column 17 (prefix) and row 15 from column 19 (name; row 14 without a prefix), 8 tiles each, F300 + table 08881CFC / 08881D16.
  Any pair written before it is drawn is shown. Own text works like the Z: "DOUBLE DRAW" (11 letters) fits in row 14; O U L R W are own tiles, the rest is loaded.
  Also tried: ランダムカイジン from loaded tiles (10 columns of row 14), and 隨機怪人 as four 16x16 characters over rows 14-15 (16 own tiles 130-13F, the Z in 12A):
  both readable. The test took the shapes from Windows fonts: for a release use a free font or own drawing.
  カイジン / ランダマイザー on two lines fits as well (row 14 from column 17, row 15 columns 19-27); only マ needs an own tile, the rest is loaded.
  Own tiles: fill the empty part with color 1, not 0 (0 is black there); then there is no dark box around the letters.
- **Built (`RESULT_Z`, GBA J + US, on by default):** total 100, sum 100 x missions, rank 6 while the page's step (020303DC) is 1-7; Z and the name drawn once the
  game has drawn its S (map 17,13) and its name (17,14 in palette F). US has the same code 0xC later, the same places, other letters: KAIJIN / RANDOMIZER.
  Own tiles 1D3-1D8, 1DB, 1DC: empty and in no map on both pages (138-13F, used in the first tests, are in a map on the US page). Pause menu (mode 10201): S to Z.
  Tried: J in mGBA and US in BizHawk, first boss to the page and on into the stage, menu; items unchanged, no script errors. Not tried: later missions, the last
  stage, saving and loading, other weather texts.

## 2026-12-28: The Card Key's door in the ice stage is open from the start (GBA)
- **How the game does it:** the door (solid ID 0x04, kind 7) looks at 0202DADB when it appears; 0 = it goes to state 3 (locked, code 080EB9E4) and waits for a hit on the lock at its right, which then writes 1 there and sets the state to 0.
- **Script:** in stage 8 it writes the 1 itself and gives an already waiting door state 0 (`V.open_card_door`).
- **Checked** in BizHawk, J and US: setting on: door in state 0, Up leads into the sub-tank room (4808, 776); off: state 3, Up does nothing. No script error. Zero was put at the door by a memory write.
- **Whole way** (BizHawk, J): from the beaten mid-boss to the door with button presses only, the same presses with the setting on and off, 0202DADB = 0 at the start. On: Up leads in, the exit leads back to the door, Up leads in again. Off: the door sparks and stays shut. HP was refilled all the time.
- **Trap:** a savestate made while the script runs already has the 1 in it; then the door is open with the setting off, too.
- **The sub-tank is no gift anymore** where the door is open (GBA): checked in BizHawk J and US and in mGBA (J): it stands in the room, Zero picks it up (020366BF: FF, then 00).
- **Not tested:** a play by hand. DS and Steam do not have the open door; they still give the sub-tank.

## Two S-Crystals in a new game, GBA (2026-12-28)

- **Wish:** the player starts with 2 S-Crystals; Hirondelle (base, room 002) trades each for a sub-tank.
- **Where:** low 4 bits of 020358CA (J), 020358DC (US). The US version keeps its parts in another order: with J's address a US player got two Bombadeers. Found through the trade code: 080F3042 (J), 080F2A32 (US).
- **How:** written while there is no elf yet (020366F5 = FF) and outside the base, never lowered, so the trade in the base is not refilled.
- **Checked** in BizHawk, J and US: from a new game the parts list shows S-Crystal x2; two talks with Hirondelle: 2, 1, 0 crystals and sub-tanks 1 and 2 full (0x20); a third talk gives nothing.
  The base was reached by a memory write, and in the US run the 2 crystals there were put in by the test.
- mGBA dev build (J): a state without the elf gets 2, a state with the elf stays at 0.
- **Not tested:** a play by hand, saving and loading. DS and Steam do not have it.

## A hit no longer stops the countdown; new bar (2027-01-01)

- **Why it stopped (0.3 s, 17 frames):** a side effect. Zero's mode byte is 04 for a hit and for dying, and the script waited at any 04.
- **Now:** 04 with 00 or 01 after it, HP above 0 and free play is a hit: the countdown goes on, only a draw waits for the end of the hit.
- **Checked with real hits in a boss fight,** BizHawk, GBA J and DS J: each hit counts 17 frames; a draw at 0 s in a hit is given right after it. A killing hit and the
  death wait on both (GBA J: until Zero moves again, then the countdown goes on; the DS run ended while he was dead).
- **Steam:** the logs of two real plays show hits (04 with 00/01, HP left) apart from deaths (04 with 02, HP 0), so the same check is used.
  Checked in the game (2027-01-01, new game, an enemy put on Zero): four hits count 17 frames each; a draw in a hit comes on the first frame after it; the pause menu, a killing hit
  and the 5.6 s of the death wait, then the same seconds go on with the same weapon; no script error. The bar with the running script's data is right, too (headless Chrome).
- **Bar:** fills any browser width, no border, brighter fill, "paused" above the seconds. Pictures checked in zh, ja, en at 600, 900 and 1600 px, and with
  `body { zoom: 1.7778; }` at 1600 x 128. At 600 px long names are cut with "..."; the type's name gets shorter so that the trait stays whole.
- **Not tested:** the bar in OBS itself, the US versions and mGBA with real hits.

## 2027-01-02: the DLL version in the real Steam game
- **Action:** `dinput8.dll` and the `Z4DD` folder next to `MZZXLC.exe`, no Cheat Engine, new game; then 12 minutes of random play (12 places, 86 draws, 4 bosses).
- **Result:** loads and turns on by itself; numbers match the HP lost; Ctrl+0 off: nothing written, on: weapon back; after a death the same weapon and countdown. No crash, freeze, script error or bad object list.
  42,631 steps: 98.7 % under 2 ms, 2 from 8 to 16 ms, 1 of 25 ms. Memory of the script 2-4 MB, not growing. About 510 looks at the clock per second.
- **Conclusion:** fit for a test by a human. The freeze reported for the Cheat Engine version was not seen, which proves nothing yet.
- **Also seen:** the collection's Save Assist checkpoint is two floating green halves with a flickering hologram between them: perhaps the "broken shield sprites" of a player's report.
