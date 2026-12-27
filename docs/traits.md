# Weapon traits

On by default: every draw also gives each weapon one trait, or none. The overlay shows it as a badge, with the
changed power and element. Traits last until the next draw (or until the Card Key changes the weapon) and are never saved.

A weapon and its shots take the color of the trait (`TRAIT_COLOR = false` turns this off). Barrier shields and Giant
shields keep their own colors.

The damage of every hit jumps out of the enemy, with the trait counted in (`DAMAGE_NUMBERS = false` turns this off).

- [2.0](#20)
- [1.1 and 1.2](#11-and-12)

## 2.0

The same on GBA, DS and Steam.

![Shots, bombs and the Lamp: Homing, Triple, Wild, Heavy, Rapid, Fire, Ice, Thunder and RGB](media/traits2_shots_en.webp)

![Blades, rods and shields: Wave, Gemini, Spin, Giant, Orbit, Barrier, Reflect, Recoil and Carpet](media/traits2_melee_en.webp)

One weapon for each of the 18 traits, recorded on GBA.

### What they do

| Trait | Effect |
|---|---|
| Homing | Shots turn toward the nearest enemy |
| Triple | Three shots instead of one, each with full damage |
| Wave | A swing sends a crescent of light forward; a thrust sends a second Zero with the rod in the direction of the thrust. It disappears at its first hit; half damage. |
| Gemini | A second Zero repeats your swing a moment later, where you did it; half damage. Lamp: the light only |
| Spin | A copy of the blade turns once around Zero; half damage |
| Giant | The swing and its reach are 1.5 times as large, with 2x damage; shields and the Lamp's light are 2 times as large, without more damage |
| Reflect | The shield turns enemy shots around, and they hurt enemies. Big beams are only blocked. The wall turrets' lasers go through every shield, as in the original game |
| Recoil | A parry: just as you raise the shield (B, the first 10 frames), it does 8 damage to what touches it and pushes it away. Holding it only blocks. Bosses are not pushed |
| Barrier | The shield blocks what comes from the front |
| Carpet | Press R: the shield lies down in front of Zero (in the air: under him). Jump on it and it flies for up to 10 seconds. Up and Down move it slowly, it stops before ceilings, floors and the top of the screen. When Zero jumps he keeps its speed, so he lands on it again; hold back to leave it. Red shadows and dust show its speed, and while they are seen it hurts what it flies into: 6 damage, one hit per enemy it passes. At a wall it is gone after 1, and 1.5 after you leave it. It blinks before it disappears. R again takes it back; one for each jump. A new draw takes it away at once |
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

### Which weapon gets what

Chances in percent:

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

### Card Key: Shuffle

Not a trait: in 2.0 the Card Key always does this. (It only opens the way to a sub-tank that you already have from the
start, so it was of little use. With `FREE_ICEWOLF_SUBTANK = false` it still opens it.)

![The Card Key is thrust, explodes, and the new weapon is in Zero's hand; the overlay changes the other card](media/cardkey_en.webp)

- Every thrust changes your **other** weapon. The card explodes, and Zero draws back his arm with the new weapon in his
  hand. Press R to use it. As often as you like.
- The new weapon gets a trait like any draw. Only a shield that would float by itself (Reflect, Barrier, Carpet, Giant)
  comes without one.
- The Card Key stays, and so does the countdown: the next normal draw comes when it would have come.
- The card still hits enemies as before, and the Card Key can have a trait of its own. With Rapid the thrust is too short to
  see the new weapon in the hand; it is changed all the same.
- `CARD_SHUFFLE = false` turns it off.

## 1.1 and 1.2

![The same weapon without a trait and with each of the seven traits](media/traits_en.webp)

(Also in [Japanese](media/traits_ja.webp) and [Chinese](media/traits_zh.webp).)

Seven traits: Heavy (all weapons), Rapid (shots, throws, blades), Wild and Swift (shots, throws)
and Fire, Ice, Thunder (shots, Hive Bomb). Swift shots fly twice as fast. Lamp, Met Shield and Lamp Shield do no damage,
so they get no trait.
