# Visible Weapon Traits (Z4DD 1.3) Implementation Plan

> Executed task by task in the session that did the tests (superpowers:executing-plans). Steps use checkboxes.

**Goal:** a player sees which trait a weapon has by looking at its attack (GBA in mGBA and BizHawk).

**Architecture:** one new block in `lua/z4dd.lua`, "visible traits", that runs once per play frame from
`randomizer_step`. It reads the game's list of weapon objects, takes free slots for copies, and moves those copies by
data writes. DS and Steam have no `A.WLIST` and keep the 1.2 traits and odds.

**Tech stack:** Lua 5.4 in one file; `tests/test_z4dd.lua` with fake memory; BizHawk through `work/hidden.py`.

Design: `docs/superpowers/specs/2026-12-24-visible-traits-design.md`. Measured addresses and fields: `docs/findings.md`.

## Global constraints
- GBA only (J and US). No game code changed, no graphics of the game in the script.
- Copies do half damage, rounded up, at least 1; a hit value of 0xFF means "no damage" and stays.
- A copy is made only while at least 6 of the 24 slots are free.
- Run `lua tests/test_z4dd.lua` after every change: 0 failed. Emulators only through `work/hidden.py`.
- No push and no release without the user's word; the user plays it before a release.

## Task 1: slots
Files: `lua/z4dd.lua` (address table, emulator adapter, new block), `tests/test_z4dd.lua`.
Produces: `A.WLIST`, `A.ZOBJ`, `A.VRAM`, `A.NOT_SHOT`, `A.THROWN_END`; `M.w32(a, v)`, `M.get(a, n)`, `M.put(a, block)`;
`objects()` -> array of live objects, or nil when the list is wrong; `take(src)` -> new object or nil;
`own(src)` -> a copy the script moves; `release(o)`; `half(o)`; `end_copies()`.
- [ ] Tests on a fake list of 24 slots: a copy is linked at the tail, count and pointers right, slot ID kept; none below 6 free;
  release sets the free function and gives the slot's old values back; a broken link gives nil and no copies.
- [ ] Implement, all tests pass, commit.

## Task 2: Homing and Triple
Produces: `steer(objs)`; a track per shot `{ x, y, turn, age, trait }`, with the trait it was fired with.
- [ ] Tests: turns at most 8 degrees per frame, keeps the step's length, ignores dead and far enemies; Triple makes exactly two
  copies at +18/-18 degrees, only of a shot fired just now near Zero, none of copies.
- [ ] Implement, tests, commit.

## Task 3: Wave and Spin
Produces: `swings(objs)` -> blades/rods ready to be copied, once per swing; `wave_step`, `spin_step`.
- [ ] Tests: one copy per swing, half damage, 5 px per frame both ways, gone after 36 frames or at the first hit; Spin one turn in 30 frames
  around Zero's present place, mirrored to the left; blade pictures copied to spare tiles.
- [ ] Implement, tests, commit.

## Task 4: Gemini
Produces: `gemini_step(objs)`; record of the last 24 frames.
- [ ] Tests: body and weapon appear 24 frames later at the recorded place, in color rows 12 and 1, behind Zero; all freed at the end;
  Lamp uses other tiles and keeps "no damage".
- [ ] Implement, tests, commit.

## Task 5: Giant
Produces: `giant_step(objs)`.
- [ ] Tests: size 0x180, hit boxes 1.5x (all of them, up to 8); rods point to the scaled boxes, blades get a second object; spare slots freed
  and the slot's size back to 0x100 afterwards.
- [ ] Implement, tests, commit.

## Task 6: Orbit
Produces: `orbit_step(objs)`.
- [ ] Tests: only with the trait, only one at a time, two circles in 80 frames, ends with the game's own "disappear"; still circles
  when the weapon comes back after `BUFFER`.
- [ ] Implement, tests, commit.

## Task 7: roll, Rapid for rods, end conditions
Produces: `trait_odds(w)` -> `{ { trait, share }, ... }`; `forget_copies()`.
- [ ] Tests: shares of the design table for each weapon type; no Homing/Triple for 0304; no Swift on GBA, DS and Steam unchanged; the
  first pair gets new traits when the game turns out to be DS/Steam; rods cut 13 frames after the thrust starts; all copies freed on
  a swap, a new draw, dialogue, a resume after the menu, script stop; nothing written during the pause; copies of a savestate freed.
- [ ] Implement, tests, commit.

## Task 8: in the game (hidden BizHawk, then mGBA)
- [ ] All weapons with each of their traits, list checked every frame; combos; facing left; jump; wall; ladder; swap during a flight; boss;
  other stages (free tiles, color row 1); savestates with copies; US ROM; leftover values after Giant; long random play.
- [ ] Rapid for Long Snapper, Tang Rod, Drill Rod: find a later cut that keeps their reach, or take Rapid away.
- [ ] mGBA: same script, frame rate with Gemini.

## Task 9: overlay, README, version
- [ ] Badges and names (en, zh, ja) in `overlay/z4_common.js`, README trait table, `docs/findings.md`, `docs/memory_map.md`, version 1.3.
- [ ] Commit; give the user something to play.
