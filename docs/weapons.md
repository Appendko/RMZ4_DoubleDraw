# Z-Knuckle weapons: Rockman Zero 4 (J)

Source: `Wep_array` in the original Z4DD script (Ver. 20250607, not in this repository).
Names and power come from the Mega Man Knowledge Base page
[Zero Knuckle](https://megaman.fandom.com/wiki/Zero_Knuckle).

**Status (2026-12-21):**
- Type/item IDs: **verified**, all 54. Each was equipped by memory write; the game's pause
  menu showed the Japanese name, and the captured picture matched both wikis' pictures
  (findings.md). Items 0x050C/0x050D: the script's English names were swapped (fixed).
- Power and element: 49 of 54 checked against the game's data (findings.md, 2026-12-22). Ammo: wiki numbers, not checked.
- The full table (en/ja/zh names, power, element, ammo, source enemy) is now
  [data/weapons.tsv](../data/weapons.tsv); the overlay's weapons.js is made from it.

## Encoding

A Z-Knuckle weapon is two bytes:
- **type**, written to `0x020366C0`;
- **item**, written to `0x020366C3`.

See [memory_map.md](memory_map.md). The GIF for each weapon is named `TTII.gif`.

| Type | Script label (zh, `Type_array`) | English | Items | Count |
|---|---|---|---|---|
| 0x01 | Z-Saber | Z-Saber | – | – |
| 0x02 | Z-Knuckle | Z-Knuckle (bare hand, no weapon) | – | – |
| 0x03 | 射擊類 | Shot (buster) | 0x01–0x12 | 18 |
| 0x04 | 防禦類 | Shield | 0x00–0x04 | 5 |
| 0x05 | 投擲類 | Throw (bomb) | 0x00–0x0D | 14 |
| 0x06 | 突刺類 | Thrust (rod) | 0x00–0x0B | 12 |
| 0x07 | 劈斬類 | Slash (sabre) | 0x00–0x04 | 5 |
| | | | **Total** | **54** |

Types 0x01 and 0x02 are only inferred from `Type_array` (1-based in Lua, so index 2 = value 2)
and from the script treating weapon display value `0x02` as the bare-hand case. TODO: verify.

Open questions:
- The shot type starts at item **0x01**, while every other type starts at 0x00. Is there a shot
  item 0x00 (left out on purpose, or a crash/glitch weapon)? Check in game.
- Is the list complete? MMKB lists the weapons Zero can take from enemies. Compare against the
  game's own table once its address is known.

## Weapon list

"Power" is as written in the script. Notation from MMKB:
- `AxB` means A damage per hit, B hits;
- `A/B` means two attack parts (for example the projectile and its explosion).

| Type | Item | Name | Power | GIF | GIF size (px) |
|---|---|---|---|---|---|
| 0x03 | 0x01 | Spread Shot | 2x4 | 0301.gif | 98x34 |
| 0x03 | 0x02 | Drill Shot | 5x4 | 0302.gif | 82x37 |
| 0x03 | 0x03 | Cross Shot | 4/2 | 0303.gif | 85x48 |
| 0x03 | 0x04 | Lamp Burner | 3x16 | 0304.gif | 50x43 |
| 0x03 | 0x05 | 2-Way Shot | 2 | 0305.gif | 42x38 (3 frames) |
| 0x03 | 0x06 | IM Shot | 2 | 0306.gif | 36x27 |
| 0x03 | 0x07 | Ice Buster | 6 | 0307.gif | 37x38 |
| 0x03 | 0x08 | Beam Shot | 6 | 0308.gif | 44x36 |
| 0x03 | 0x09 | Search Shot | 2 | 0309.gif | 41x34 |
| 0x03 | 0x0A | Blaze Shot | 4/7 | 030A.gif | 30x42 |
| 0x03 | 0x0B | Tri Shot | 4 | 030B.gif | 31x25 |
| 0x03 | 0x0C | Vertical Shot | 4 | 030C.gif | 32x33 |
| 0x03 | 0x0D | Wide Buster | 5/4 | 030D.gif | 30x47 |
| 0x03 | 0x0E | Bend Laser | 6 | 030E.gif | 33x30 |
| 0x03 | 0x0F | Reflect Laser | 4 | 030F.gif | 32x34 |
| 0x03 | 0x10 | Water Gun | 1 | 0310.gif | 48x35 |
| 0x03 | 0x11 | Cannon Buster | 8 | 0311.gif | 32x25 |
| 0x03 | 0x12 | Lamp | 0 | 0312.gif | 80x60 |
| 0x04 | 0x00 | Met Shield | 0 | 0400.gif | 24x23 |
| 0x04 | 0x01 | Lamp Shield | 0 | 0401.gif | 50x43 |
| 0x04 | 0x02 | Ice Shield | 1 | 0402.gif | 31x36 (4 frames) |
| 0x04 | 0x03 | Blade Shield | 1 | 0403.gif | 55x32 |
| 0x04 | 0x04 | Sharp Shield | 1 | 0404.gif | 36x27 |
| 0x05 | 0x00 | Bound Tire | 16 | 0500.gif | 34x27 |
| 0x05 | 0x01 | Joint Bomb | 8/8 | 0501.gif | 88x60 |
| 0x05 | 0x02 | Rising Bomb | 8/8 | 0502.gif | 34x28 |
| 0x05 | 0x03 | Egg Bomb | 12x12 | 0503.gif | 92x64 |
| 0x05 | 0x04 | Balloon Bomb | 8/4 | 0504.gif | 37x38 |
| 0x05 | 0x05 | Gear Bomb | 14 | 0505.gif | 64x64 |
| 0x05 | 0x06 | Hive Bomb | 2 | 0506.gif | 34x46 |
| 0x05 | 0x07 | Neon Bomb | 5x3 | 0507.gif | 26x36 |
| 0x05 | 0x08 | Gyro Boomerang | 10 | 0508.gif | 40x40 |
| 0x05 | 0x09 | Wave Bomb | 8/8x8 | 0509.gif | 44x24 |
| 0x05 | 0x0A | Burst Bomb | 4/6x4 | 050A.gif | 32x35 |
| 0x05 | 0x0B | 3-Way Bomb | 9/2 | 050B.gif | 44x41 |
| 0x05 | 0x0C | Mini Craban B | 12 | 050C.gif | 120x69 |
| 0x05 | 0x0D | Mini Craban R | 12 | 050D.gif | 120x69 |
| 0x06 | 0x00 | Long Snapper | 2x5 | 0600.gif | 54x56 |
| 0x06 | 0x01 | Electric Rod | 10/4 | 0601.gif | 38x61 |
| 0x06 | 0x02 | Tang Rod | 4x2 | 0602.gif | 49x25 |
| 0x06 | 0x03 | Bee Rod | 4 | 0603.gif | 34x34 |
| 0x06 | 0x04 | Electric Nail | 5/5 | 0604.gif | 34x24 (4 frames) |
| 0x06 | 0x05 | MagPunch N | 4 | 0605.gif | 48x28 |
| 0x06 | 0x06 | MagPunch S | 4 | 0606.gif | 48x29 |
| 0x06 | 0x07 | Drill Rod | 3x9 | 0607.gif | 50x54 |
| 0x06 | 0x08 | Card Key | 4 | 0608.gif | 38x41 |
| 0x06 | 0x09 | Electric Arm | 6 | 0609.gif | 39x41 |
| 0x06 | 0x0A | Heat Sabre | 12 | 060A.gif | 27x52 |
| 0x06 | 0x0B | Steel Claw | 10 | 060B.gif | 35x35 |
| 0x07 | 0x00 | Mega Axe | 16 | 0700.gif | 35x55 |
| 0x07 | 0x01 | Flame Sword | 10 | 0701.gif | 37x41 |
| 0x07 | 0x02 | Mega Hammer | 10 | 0702.gif | 34x53 |
| 0x07 | 0x03 | Death Pierce | 20 | 0703.gif | 87x92 |
| 0x07 | 0x04 | Iron Pipe | 12 | 0704.gif | 70x60 |

## Pictures

- The GIFs come from MMKB (CC BY-SA), and some were edited in GIMP. Each one shows the enemy
  the weapon is taken from, with its stage background.
- Identical files (same enemy, two weapons):
  - `0304` = `0401` (Lamp Burner / Lamp Shield);
  - `0306` = `0404` (IM Shot / Sharp Shield);
  - `050C` = `050D` (Mini Craban B / R).
- They will be replaced by our own emulator snapshots (phase 4).
- The old GIFs need per-file MMKB source links before any public push.

## TODO

- Japanese and Chinese (zh-TW) names for the overlay's `?lang=`. They come from the game's own
  text or a trusted list; ask the user for a source.
- Enemy (source) name and stage for each weapon. The snapshots need these to plan savestates.
- In-game check of the power values that matter for the overlay's bars.
