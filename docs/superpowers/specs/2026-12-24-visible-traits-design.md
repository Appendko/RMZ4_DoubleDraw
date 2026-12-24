# Z4DD 1.3: visible weapon traits (design)

Status: approved by the user on 2026-12-24 (Spin, Giant, Orbit and Rapid for rods added the same day).

## Goal
A player should see which trait a weapon has without looking at the overlay. The 1.2 traits mostly change numbers,
and most enemies die in one or two hits, so the numbers do not show. The new traits change what an attack does.

GBA in mGBA and BizHawk only. DS and Steam keep the 1.2 traits.

## Traits
| Weapons | New | Kept from 1.2 |
|---|---|---|
| Shots, bombs | Homing, Triple, Orbit | Rapid, Wild, Fire/Ice/Thunder, Heavy |
| Blades | Wave, Gemini, Spin, Giant (rare), Orbit | Rapid, Heavy |
| Rods | Wave, Gemini, Spin, Giant (rare), Orbit | Rapid (new for rods), Heavy |
| Shields | Barrier, Orbit | Heavy (not Met Shield and Lamp Shield: they do no damage) |
| Lamp | Fire/Ice/Thunder (its light does 1 damage, user), RGB, Gemini and Giant (light only, no damage), Orbit | none |

Swift is removed on GBA (its effect could not be seen). The 1.2 rules on which weapon can get which old trait stay.

- **Homing**: a shot turns toward the nearest living enemy or boss within 200 px, at most 8 degrees per frame, and keeps its
  speed. No target: it flies as usual. Not for Lamp Burner.
- **Triple**: two copies of each new shot, turned 18 degrees up and down, full damage. Bosses are protected by their
  invincible time; one-hit kills of small enemies are fine (user). Not for Lamp Burner. If fewer than 6 of the game's
  24 weapon slots are free, no copy is made. Parts of a bursting bomb are not copied.
- **Wave** (called flying slash in the tests): a copy of the blade (or rod head) flies forward, 5 px per frame, for up to 36 frames. Half damage.
  It disappears at its first hit, like a bullet (user).
- **Gemini** (called Shadow or Echo in the tests): a second Zero in the colors of the game's dash shadow (color row 12, always loaded) repeats the swing 24 frames later, in the place where Zero did it. Half damage. It is recorded
  from the swing itself, so air, dash and crouch swings and each weapon's timing are right without a table.
- **Spin** (replaces the first Orbit test, where the slash circled Zero): a copy of the slash turns once around Zero in 30 frames, following on from the swing. Half damage;
  it may hit the same enemy again when it comes round. No shadow Zero with it.
- **Rapid** for rods: the thrust is cut 13 frames after it starts (75% damage, as for blades). The long rods (Long Snapper, Tang
  Rod, Drill Rod) need a later cut, or they do not get Rapid.
- **Giant**: the whole swing is 1.5 times as large, and so is its hit area. Full damage, one hit. Strong, so it is rare (user).
  2x was tried and is too large (user); only the Lamp's harmless light is 2x. Rods made of several parts have to be tested first.
- **Barrier** (user's idea; shields only): the shield floats in front of Zero from the draw to the next one and blocks what touches it from
  that side, while he uses the other weapon. It is always the second weapon; Zero never holds it and R does not switch to it.
  It has its own colors. A blade beside it does not get Gemini (their pictures need the same place).
- **RGB** (user's idea, a joke trait for the Lamp): the light runs through the rainbow once per second. The color at the moment it
  touches an enemy decides the effect: red burns, yellow and green shock, cyan and blue freeze; 1 damage.
- **Orbit** (user's idea; a trait like the others, and every weapon can roll it): only a weapon with this trait does it. The attack
  itself is normal; when the weapon is thrown away with SELECT, it circles Zero twice in 80 frames, 8 damage per hit as the game's own throw, then disappears. One at a time: a second
  throw meanwhile is a normal one.

"Half" is rounded up, at least 1. The swing itself always keeps its full damage.

## Odds
In percent. The Orbit and Barrier shares are Claude's proposal; the user has not checked them yet.

| Weapons | New | Kept | None |
|---|---|---|---|
| Shots, bombs | Homing 20, Triple 20, Orbit 10 | Heavy, Rapid, Wild, element: 10 each | 10 |
| Blades, rods | Wave, Gemini, Spin 15 each, Giant 5, Orbit 10 | Rapid 15, Heavy 15 | 10 |
| Shields | Barrier 40, Orbit 20 | Heavy 20 | 20 |
| Lamp | Fire, Ice, Thunder, RGB, Gemini 15 each, Giant 5, Orbit 10 | | 10 |

The percentages belong to the type, not to the weapon (user): a trait that a weapon cannot have becomes "no trait". So Lamp Burner has
50 none (no Homing, no Triple), bombs without an element 20, Met Shield and Lamp Shield 40. The same for Gemini on a blade beside a
Barrier shield. The Lamp is a type of its own here (user); its numbers are Claude's proposal.
Still a new trait at every draw, on by default, with the `TRAITS` setting.

## How it works
Everything runs once per frame after the game's own frame, as data writes; no game code is changed.

- **Slots**: read and write the game's own list of weapon objects (header 0x0202FE48, 24 slots). The 1.2 code reads only 16 of
  them; it will read all 24. Taking a slot follows the game's own steps.
- **Copy**: all fields except the list links and the slot's ID; pointers into the object itself are moved along.
- **Wave, Gemini, Spin**: the copy's update function is one that only returns, and the script moves it. To end it, the update
  function becomes the game's own "free this object".
- **Homing, Triple**: the game moves the shot; the script turns the step it made. No speed is written.
- **Pictures**: with a blade or rod in hand, tiles 0x30-0x5F (slash) and 0x90-0xBF (shadow Zero) are unused,
  and so is color row 1. The shadow Zero uses the game's own dash shadow colors; its weapon gets row 1, filled with reds
  as light or dark as the weapon's own colors. The shadow is drawn behind Zero.
- **Parts in the script**: slots (take, copy, free, check), shots (Homing, Triple), melee (Wave, Gemini, Spin, Giant), Orbit, roll. Each works
  on the memory interface, so the offline tests can run it.

## When copies must end
Every copy the script moves is freed when: the weapon in hand changes (a new draw or a swap), the scene is not normal play
(menu, dialogue, stage change, death), or the script stops. While the game is paused, nothing is moved or counted.
A copy found in the list that the script does not know (a savestate made while a slash was flying) is freed too.
If the list looks wrong (links or count), the script makes no copies until the next scene.

## Overlay
New badges with their own colors, in English, Chinese and Japanese. Drafts for the user to check:
Homing 追蹤 ホーミング; Triple 三重 トリプル; Wave 劍氣 ウェーブ; Spin 迴旋 スピン; Giant 巨大 ジャイアント; Gemini 雙子 ジェミニ;
Orbit 環繞 オービット; Barrier 護盾 バリア.

## Tests
- Offline (fake memory): slot taking and freeing, full list, copy pointers, half damage, first hit, every end condition, odds.
- Hidden BizHawk: all weapons with each trait; the list checked every frame; long random play.
- Still open, to be tested before the user plays: bosses, walls and ladders, other stages (are the tiles and
  color row 1 free there too?), weapon swap during a flight, enemies that block, several enemies in a line, savestates, the US ROM's
  addresses, and mGBA (also its speed: Gemini moves about 3 KB per frame).
- The user plays it before any release.

If the tiles turn out to be used in some stage, the trait is not given there rather than showing broken pictures.
