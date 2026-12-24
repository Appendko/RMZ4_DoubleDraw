# Rockman Zero 4 Double Draw (Z4DD)

A Z-Knuckle weapon randomizer: every 30 seconds of play, Zero gets **two new Z-Knuckle weapons** in
**Rockman Zero 4** on GBA (**mGBA** or **BizHawk**), in the DS *Zero Collection* (**BizHawk**) or in the Steam
*Zero/ZX Legacy Collection* (**Cheat Engine**), on Windows.
R switches between the two. An OBS overlay shows both weapons and the time to the next draw.

![Countdown bar](docs/media/bar.png)

![Cards (?lang=en): R switches weapons and that card comes to the front; a new draw deals a new pair](docs/media/cards_en.webp)

The cards switching and drawing (also in [Japanese](docs/media/cards_ja.webp) and
[Chinese](docs/media/cards_zh.webp)).

![The same weapon without a trait and with each of the seven traits of 1.1](docs/media/traits_en.webp)

New in 1.1: every drawn weapon gets a random **trait** and takes its color (also in
[Japanese](docs/media/traits_ja.webp) and [Chinese](docs/media/traits_zh.webp)).

New in 2.0, GBA and DS: traits you can see. Shots home in or come in threes, blades fly off or are repeated by a second
Zero, shields float in front of him by themselves. Steam keeps the traits of 1.2; the tables are under
[Traits](#traits). 2.0 is not released yet: it is still being tested.

![Shots, bombs and the Lamp: Homing, Triple, Wild, Heavy, Rapid, Fire, Ice, Thunder and RGB](docs/media/traits2_shots_en.webp)

![Blades, rods and shields: Wave, Gemini, Spin, Giant, Orbit, Barrier, Reflect, Recoil and Carpet](docs/media/traits2_melee_en.webp)

The 18 traits of 2.0, one weapon each (recorded on GBA).

New in 1.2: the DS and Steam collections. Also fixed: in 1.1 the damage of some shots with a trait could pile up from shot
to shot (a Heavy Ice Buster soon did far more than 2x).

Z4DD 1.0 is the first numbered release. It rewrites the original Z4DD script (Ver. 20250607,
shared before without a release): same idea, checked game addresses, a countdown that only runs while you play, and a browser-source overlay with pictures
captured from the game. It is one Lua script that runs inside the emulator (or, for Steam, inside Cheat Engine):
no Python needed.

Tested with mGBA 0.10.5, mGBA 0.11 (development build 2026-12-13), BizHawk 2.11.1 and Cheat Engine 7.7, all on
Windows 11.
Supported games (the script finds out by itself which one is running):

| Game | Runs in |
|---|---|
| GBA *Rockman Zero 4* (J, `B4ZJ`), *Mega Man Zero 4* (US, `B4ZE`) | mGBA or BizHawk |
| DS *Rockman Zero Collection* (J, `B6ZJ`), *Mega Man Zero Collection* (US, `B6ZE`), new in 1.2 | BizHawk (mGBA can't run DS games) |
| Steam *Mega Man Zero/ZX Legacy Collection*, new in 1.2 | Cheat Engine: see [Steam version](#steam-version) |

In the collections, only Zero 4 is changed; during the other games and in the menus the script waits.
With any other game, including the European GBA and DS releases, it writes nothing. The weapon names in the overlay
come from the wikis, so on the US game they can differ from the in-game English names.

## What it does

- **Draws two weapons** of two **different types** from the 54 Z-Knuckle weapons (5 types:
  射擊類 Buster, 防禦類 Shield, 投擲類 Bomb, 突刺類 Rod, 劈斬類 Saber), owned or not. A new
  pair never repeats a weapon of the pair before.
- **Each weapon gets a random trait**, for example Homing, Triple, Giant or Fire. The weapon takes the
  color of its trait in the game. Which weapon can get what: [Traits](#traits). `TRAITS = false` turns them off.
- **R switches** between the two (the game's attack type C is set for you).
- **The countdown counts play time only.** It stops at the title screen, in the pause menu,
  while dying, during the teleport/stage loading, and (setting `PAUSE_IN_TALK`) in dialogue
  and menus. A new pair is put in on the next moment you are in control.
- **Weapons stay full:** ammo is refilled. If you throw the weapon away (SELECT) or pick up an
  enemy's weapon, the drawn weapon comes back after 0.5 s (`BUFFER`).
- **Extras** (each can be turned off; see [Settings](#settings)):
  - refill your sub-tanks whenever you are in the base;
  - give the sub-tank of the Cold Sleep Facility (Ice Wolf stage);
  - unlock all recipes; optionally all parts;
  - optional shorter weapon cooldown;
  - shorter boss invincibility after a hit (60 frames instead of the game's 90).

> **Your save:** the extras write into the game's memory, so they become part of your save the
> next time the game saves (recipes, parts, sub-tanks). Back up your `.sav` first if you want
> to keep a clean one.

## Quick start

For the emulators; for Steam see [below](#steam-version).

1. Download the latest zip from the **Releases** page and unpack it. Keep `z4dd.lua` and the
   `overlay/` folder together. Use a folder whose path has no Chinese or Japanese characters
   (the emulators can't open such paths from Lua).
2. Start the game in your emulator, then load the script:
   - **mGBA:** *Tools → Scripting…*, then in that window *File → Load script…* → `z4dd.lua`.
   - **BizHawk:** *Tools → Lua Console*, then *Script → Open Script…* → `z4dd.lua`.
3. The scripting window / Lua console shows `[Z4DD] ON (...)` with the first pair. Play: the
   first pair goes in as soon as you can move Zero.
4. To stop: in mGBA close the game or the scripting window; in BizHawk turn the script off in
   the Lua Console. The overlay hides itself.

## Steam version

The Steam game has no scripting of its own, so the script runs in [Cheat Engine](https://www.cheatengine.org/)
(free). Nothing in the game's folder is changed.

1. **Back up your save** (see the note above): with the game closed, copy
   `Steam\userdata\<your number>\999020\remote\RZZC\savedata.dat` somewhere safe.
2. Install Cheat Engine. Its installer may offer other programs: decline them.
3. Unpack the Z4DD zip and keep `Z4DD_Steam.CT` and the `overlay/` folder together.
4. Double-click `Z4DD_Steam.CT`. Cheat Engine asks whether to run the table's Lua script: answer **Yes**.
5. Tick the box in front of *Rockman Zero 4 Double Draw*, then start the game (or the other way round: both work)
   and play Zero 4. The first pair goes in as soon as you can move Zero.
6. To stop, untick the box or close Cheat Engine.

Good to know:

- **Close Cheat Engine before you play any online game**: their anti-cheat programs may ban you for having it open.
- **Settings** and the weapon pool are inside the table: *Table → Show Cheat Table Lua Script*. Untick
  the box, change them at the top, save the table (*File → Save*) and open it again.
- 53 weapons instead of 54: the **Gear Bomb** crashes the Steam game, so it is never drawn there. If you steal one
  from an enemy yourself, don't throw it: wait half a second and your drawn weapon is back.
- The game's Save-Assist stores the whole state of the game, so it also stores the extras.
- The first time a weapon with a trait is used, it can show its own colors for a moment.
- If Cheat Engine's window ever stops answering after you restart the game, close it and open the table again.
- The script knows one build of the game (the current one, December 2026). After an update of the game it says
  *this version of the game is not known* and writes nothing: please report it.

## Overlay (OBS)

Add a **Browser Source** → *Local file*, for each page you want:

| File | Size | Shows |
|---|---|---|
| `overlay/overlay.html` | 900 × 72 | **The countdown bar** (keep it on screen): both weapons, the one in use lit; the bar fills as the countdown runs and turns grey with 暫停 / Paused while it waits |
| `overlay/cards.html` | 280 × 270 | Optional: the two weapons as overlapping cards (picture, type, name, element, power, the enemy it comes from). A new pair is dealt on every draw; when you switch with R, that card comes to the front. Put it anywhere, e.g. over the chat |

![Countdown bar, paused](docs/media/bar_paused.png)

URL options (combine with `&`, e.g. `cards.html?lang=en&anim=1`):

| Option | Pages | Effect |
|---|---|---|
| `?lang=en`, `?lang=ja` | both | English / Japanese names (default: Traditional Chinese, `zh`) |
| `?anim=1` | both | Animated pictures: Zero uses the weapon in a loop (default: still pictures) |
| `?power=0` | cards | Hide the power |
| `?source=0` | cards | Hide the enemy the weapon comes from |
| `?deal=0.6` | cards | Seconds between the two cards when dealing (default 0.6) |

The small icon at the top right of a card is the weapon's element: fire, ice or thunder.
`overlay/deck.html` (open it in a browser) shows all 54 weapons as cards.

![All 54 weapons as cards (overlay/deck.html, English)](docs/media/deck_en.png)

All weapons, also in [Japanese](docs/media/deck_ja.png) and [Chinese](docs/media/deck_zh.png).

If OBS shows an old version after an update, use the Browser Source's
*Refresh cache of current page*.

## Settings

Open `z4dd.lua` in a text editor (Notepad is fine; save as UTF-8). The settings are at the top. (Steam: the same
settings are inside the table, see [Steam version](#steam-version).)

| Setting | Default | Meaning |
|---|---|---|
| `RANDOMIZE` | `true` | The weapon draw. `false` = only the extras run |
| `PERIOD` | `30` | Seconds of play per pair |
| `BUFFER` | `0.5` | Seconds before a thrown-away or replaced weapon comes back |
| `PAUSE_IN_TALK` | `true` | The countdown waits in dialogue and menus |
| `TRAITS` | `true` | Weapon traits: each drawn weapon also gets a random trait ([tables below](#traits)); `false` = plain weapons, as in 1.0 |
| `TRAIT_COLOR` | `true` | A weapon with a trait takes the color of the trait in the game |
| `SUBTANK_REFILL` | `true` | Refill owned sub-tanks in the base (saved) |
| `FREE_ICEWOLF_SUBTANK` | `true` | Give the Cold Sleep Facility sub-tank (saved) |
| `FREE_RECIPE` | `true` | All recipes (saved) |
| `FREE_PART` | `false` | All parts (saved) |
| `COOLDOWN_BOOST` | `false` | Shorter weapon cooldown |
| `BOSS_INVINCIBILITY` | `60` | Boss invincibility frames after a hit (game: 90); `0` = leave the game alone |
| `STREAM_FILE` | `"overlay/z4_stream.js"` | The overlay's data file, the script's only output; `""` = off |

Below the settings is the **weapon pool**: put `--` in front of a line to take that weapon out
of the draw. If the pool has only one type left, both weapons are of that type.

### Traits

On by default: every draw also gives each weapon one trait, or none. The overlay shows it as a badge, with the
changed power and element. Traits last until the next draw and are never saved.

A weapon and its shots take the color of the trait (`TRAIT_COLOR = false` turns this off). Barrier shields and Giant
shields keep their own colors.

**GBA and DS (2.0).** Chances in percent:

| Trait | Shots | Bombs | Blades | Rods | Shields | Lamp |
|---|---|---|---|---|---|---|
| Homing | 20 | 20 | | | | |
| Triple | 20 | 20 | | | | |
| Wave | | | 15 | 15 | | |
| Gemini | | | 15 | 15 | | 15 |
| Spin | | | 15 | 15 | | |
| Giant | | | 5 | 5 | 5 | 5 |
| Reflect | | | | | 25 | |
| Recoil | | | | | 25 | |
| Barrier | | | | | 15 | |
| Carpet | | | | | 15 | |
| Orbit | 10 | 10 | 10 | 10 | 10 | 10 |
| Heavy | 10 | 10 | 15 | 15 | | |
| Rapid | 10 | 10 | 15 | 15 | | |
| Wild | 10 | 10 | | | | |
| Fire, Ice, Thunder | 10 together | 10 together | | | | 15 each |
| RGB | | | | | | 15 |
| No trait | 10 | 10 | 10 | 10 | 5 | 10 |

| Trait | Effect |
|---|---|
| Homing | Shots turn toward the nearest enemy |
| Triple | Three shots instead of one, each with full damage |
| Wave | A copy of the blade flies forward and disappears at its first hit; half damage |
| Gemini | A second Zero repeats your swing a moment later, where you did it; half damage. Lamp: the light only |
| Spin | A copy of the blade turns once around Zero; half damage |
| Giant | The swing and its reach are 1.5 times as large; shields and the Lamp's light are 2 times as large |
| Reflect | The shield turns enemy shots around, and they hurt enemies. Big beams are not turned |
| Recoil | A parry: just as you raise the shield (B, the first 10 frames), it does 8 damage to what touches it and pushes it away. Holding it only blocks. Bosses are not pushed |
| Barrier | The shield blocks what comes from the front |
| Carpet | Press R: the shield lies down in front of Zero (in the air: under him). Jump on it and it flies for up to 10 seconds. Up and Down move it slowly, it stops before ceilings, floors and the top of the screen. When Zero jumps he keeps its speed, so he lands on it again; hold back to leave it. Red shadows and dust show its speed. At a wall it is gone after 1, and 1.5 after you leave it. It blinks before it disappears. R again takes it back; one for each jump. A new draw takes it away at once |
| Orbit | Thrown away with SELECT, the weapon circles Zero twice, 8 damage per hit |
| Heavy | 2x damage; shots and throws fly at half speed (Ice Buster and Water Gun keep theirs) |
| Rapid | Much shorter cooldown, and bosses can be hit again after 30 frames (or `BOSS_INVINCIBILITY`, if that is lower); half damage, blades and rods 75% |
| Wild | Every shot flies off at a random angle, 15 to 45 degrees up or down |
| Fire, Ice, Thunder | Changes the element: enemies burn, freeze or get shocked. With one of these the Lamp's light does 1 damage |
| RGB | The Lamp's light runs through the rainbow, and its color decides the element: red burns, yellow and green shock, blue freezes; 1 damage |

- **Shields with Reflect, Barrier, Carpet or Giant float in front of Zero by themselves** until the next draw. You don't
  hold them: such a shield is always the second weapon, and R does not switch to it.
- If a weapon can't have a trait of its type, that share becomes "no trait": Lamp Burner gets no Homing or Triple, bombs
  with power 8 or more no element (they kill most enemies at once), and a blade next to a floating shield no Gemini.
- "Half" is rounded up, and a changed hit never does less than 1 damage. At point-blank range a shot can still hit with
  its original element.

**Steam** keeps the seven traits of 1.2: Heavy (all weapons), Rapid (shots, throws, blades), Wild and Swift (shots, throws)
and Fire, Ice, Thunder (shots, Hive Bomb). Swift shots fly twice as fast. Lamp, Met Shield and Lamp Shield do no damage,
so they get no trait there.

## For developers

- `lua/z4dd.lua` is the script. `lua tests/test_z4dd.lua` runs it against a simulated game
  (fake mGBA/BizHawk/Cheat Engine and fake memory); run it after every change.
- `python tools/build_ct.py` packs the same script into the Cheat Engine table for Steam.
- Running from the repository: the script writes its files next to itself, so set
  `STREAM_FILE = "../overlay/z4_stream.js"`, or build the release layout.
- `python tools/build_release.py` builds `work/release/Z4DD-<version>.zip`.
- Pictures: `tools/capture_weapons.py` captures every weapon in BizHawk (backgrounds hidden),
  `tools/make_pictures.py` makes the pictures (still frames from `data/picture_frames.tsv`),
  `tools/match_wiki_frames.py` compares frames with the wiki pictures.
- Weapon data: `data/weapons.tsv` → `tools/make_weapon_data.py` → `overlay/weapons.js`.
- `tools/emu.py` drives mGBA or BizHawk through a small Lua bridge (memory, keys, savestates,
  screenshots); `tools/render_overlay.py` renders the overlay with headless Chrome.

Docs:
- [docs/memory_map.md](docs/memory_map.md): the game addresses and how each was confirmed
- [docs/findings.md](docs/findings.md): experiment log
- [docs/weapons.md](docs/weapons.md): the weapon list
- [docs/emu_api.md](docs/emu_api.md): verified mGBA and BizHawk scripting facts

## Credits and license

Code and docs: [zlib License](LICENSE). Original Z4DD idea and script: Append Huang.

- Weapon pictures: captured from the game by this project (sprites © CAPCOM).
- Element icons: the element chips of *Rockman Zero 3*, captured by this project (© CAPCOM).
- Weapon names, power, element and source enemies: the
  [Mega Man Knowledge Base](https://megaman.fandom.com/wiki/Zero_Knuckle) and
  [Ainamk Wiki](https://ainamk.fandom.com/) (CC BY-SA); Japanese names from the game.
  Details in [overlay/CREDITS.md](overlay/CREDITS.md).
- *Rockman Zero 3* and *Rockman Zero 4* © CAPCOM. This is an unofficial fan project, not affiliated with CAPCOM.
  No game files are included: you need your own copy.
