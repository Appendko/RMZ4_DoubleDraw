# Credits

## Logo

**Logo** (`docs/media/logo.webp`): the Rockman Zero 4 logo is © CAPCOM. The "DOUBLE DRAW" name bar was drawn
for this project, in the style of the game's logo. This is an unofficial fan work and is not covered by this
project's license.

## Weapon pictures (`img/weapons/`)

Captured by this project from *Rockman Zero 4* (Capcom, 2005) in BizHawk:
- background layers hidden;
- Zero given each weapon by memory write and made to use it;
- the frames keyed to transparency and scaled up with nearest-neighbour.

Scripts: `tools/capture_weapons.py`, `tools/make_pictures.py`. The game's sprites are
© Capcom. This is a non-commercial fan tool.

No wiki weapon pictures are included. Both wikis' weapon pictures were used only to check that every
weapon ID shows the right weapon and to help choose each still frame (2026-12-21, docs/findings.md).

## Element icons (`img/elements/`)

The fire, ice and thunder body chips of *Rockman Zero 3* (Capcom, 2004), captured by this
project from the game's equipment menu (Rockman Zero 4 has no element icons of its own).
Script: `tools/make_element_icons.py`. © Capcom.

## Weapon data (`weapons.js`, from `data/weapons.tsv`)

- **Japanese names:** read from the game's own pause menu.
- **English names, power, element, ammo and source enemy (English):**
  [Mega Man Knowledge Base](https://megaman.fandom.com/wiki/Zero_Knuckle), page
  "Zero Knuckle", CC BY-SA.
- **Chinese names and source enemy (Chinese):**
  [Ainamk Wiki 洛克人中文維基](https://ainamk.fandom.com/wiki/%E3%82%B7%E3%83%BC%E3%82%B8%E3%83%B3%E3%82%B0%E3%82%A6%E3%82%A8%E3%83%9D%E3%83%B3),
  page "シージングウエポン", CC BY-SA.
- **Japanese source enemy names:** a Japanese enemy-by-stage list supplied by the project
  owner, matched by name, and the Japanese names on Ainamk Wiki pages (CC BY-SA) for the
  bosses and places; the six objects/attacks are worded by this project (2026-12-21).
- **Chinese type labels** (射擊類 …): the original Z4DD script by Append Huang.
