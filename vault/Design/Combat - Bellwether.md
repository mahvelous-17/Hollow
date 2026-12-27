# Combat: Bellwether

The tank. A huge horned gauntlet on each of the user's own arms, and one horned serpent for a tail.

- Aaron asked (Dec 26) for slower attacks, mostly the M1s, that do more damage and feel like a tank, but stay balanced.
- Later that day he asked for the two fist tentacles to become gauntlets the user wears, each with a small stem to the back, and for the snake to be just a tail.
- Then he found it dull next to the other kagune and the gauntlets a little too big, and asked for effects made for fire instead of the borrowed electric ones.
- Whether Bellwether goes in the official game is still open.

Numbers are in `Combat/BellwetherMoves`, body poses in `Combat/Poses`, sounds in `Combat/MyriadSounds`. The models come from `blender/bellwether_kit.py`.

![[bellwether_molten_day.jpg]]
*Standing, under a daytime sky.*

![[bellwether_fire.jpg]]
*Toll as it swings and as it lands, Knell, and Stampede.*

The version before this one: [[bellwether_gauntlets.jpg]].

## The gauntlets and the tail

- **Gauntlets:** a bone fist, stepped plates, a coiled ram horn on each side and an elbow spike, in black glass and gold with molten cracks between the plates. They are about 16% smaller than the first ones (`GAUNT_WIDTH`, `GAUNT_LENGTH`); hitboxes did not change. They are fixed to the lower arms, so a punch is a body pose and the user really throws it.
- **Stems:** one thin strand of muscle with three bone rings from each cuff to the upper back.
- **Stance:** while the kagune is out, the arms stay bent under the weight.
- **Tail:** trails behind in an S and swings against each punch. It only attacks in Devour.

| Move | What the body does |
|---|---|
| Toll, Peal | a right hook, a left hook |
| Maw | both fists clap shut on the target and drag it closer (was a serpent bite) |
| Knell | both fists go up and come down together |
| Upheave, Felling | both fists swing up, then hammer down |
| Stampede (E) | charges behind both fists |
| Devour (R) | the tail strikes 21 studs out and drags its catch back to the fists |
| Block | both gauntlets close in front of the face |

The ground M1s now reach about 13.4 studs with their step, against 14.4 with the tentacles. Damage, timing and stun did not change.

## The fire

- **On the body:** light is pumped down the stems into the fists and along the tail. Small flames sit on the horn tips, the elbow spikes and in the serpent's mouth. A wind-up heats the whole gauntlet until the hit lets it go.
- **In the attacks:** burning cuts, rings, pillars of fire, fireballs, embers and scorched road. All of it is in `CombatController/BellwetherFX` and is used only by Bellwether. Nothing is shared with Stormline.
- **How it burns:** `tools/ui_art/bellwether_flames.py` simulates a flame as a fluid and saves 14 frames: 8 burning, then 6 burning out. The shapes step through those frames, so a flame breaks up instead of fading.
- **Shapes:** `blender/bellwether_fx_kit.py` makes the arc, ring, pillar and scorch. In Studio they are in `ReplicatedStorage.Hollow.Combat.BellwetherFxKit`, with the frames in its `Flames` folder (`EmissiveStrength` 0.8; higher turns white at night).
- **If the arc is rebuilt**, copy its new size into `KIT` in BellwetherFX.

| Asset | Id |
|---|---|
| Shapes (model) | 117122164597444 (arc), 138638975286605 (ring, pillar, scorch) |
| Flame 1 to 8 | 83090648833649, 130301518494262, 122651194068214, 106815659871377, 112665344765116, 129524236415779, 108975990856673, 79382248672833 |
| Flame 9 to 14 | 94048829502719, 110374710152225, 127745139787775, 84921067292721, 136696836852444, 111913765416600 |
| Fireball, small flame | 119835115887841, 102263651031431 |
| Scorch, its glow | 116088054222931, 123658299250776 |

## Speed and damage

| Move | Lands after | Damage | Was |
|---|---|---|---|
| Toll, Peal (M1 1 and 2) | 0.36 s | 12 | 0.26 s, 9 |
| Maw (M1 3) | 0.34 s | 10 | 0.24 s, 8 |
| Knell (M1 4) | 0.62 s | 20 | 0.46 s, 16 |
| Upheave (air, up) | 0.36 s | 6 | 0.26 s, 6 |
| Felling (air, down) | 0.36 s | 17 | 0.27 s, 14 |
| Stampede (E) | 0.64 s | 16 | 0.52 s, 13 |
| Devour (R) | 0.42 s | 7 | 0.32 s, 7 |

- The extra time is all in the wind-up. The swing itself is as fast as before, so it reads as heavy and not as slow motion.
- Longer hit-stop and more camera shake on most hits, and slower walking during the M1s.
- Stuns are longer where the next hit comes later, so the string still connects.

## Balance

Worked out from the move data with the PvP rules (80% damage, 8% less per attack in a string). A string is four M1s and the wait after them.

| M1 string on a player | Damage | Time | Damage per second | First hit lands after |
|---|---|---|---|---|
| Marrow Lash | 25 | 2.5 s | 10.1 | 0.19 s |
| Myriad | 27 | 2.7 s | 9.7 | 0.20 s |
| Lantern Moth | 29 | 3.0 s | 9.7 | 0.20 s |
| Bellwether before | 29 | 3.0 s | 9.5 | 0.26 s |
| **Bellwether now** | **37** | **3.7 s** | **10.0** | **0.36 s** |

- **Strength:** the most damage from one string. Four blocked M1s cost 64 guard, and a full guard is 60, so the last one breaks it.
- **Weakness:** it loses a straight M1 race, because the others land first and a hit interrupts the wind-up. The wind-ups are easier to parry or dash through. Knell comes 0.86 s after Maw, enough for a blocking player to dash or hit first.
- **Best combo from one opening:** about 42 of 100, against 37 to 41 for the other three by the same calculation, with every special ready and every hit in reach.
- Breakout fills per attack taken, so two Bellwether strings (about 75 damage) fill it. Marrow's two do about 50.

## Checked and not checked

- Checked in Studio with the new look and fire, one player against a standing NPC: the M1 string (12, 12, 10, 20), the air combo (6, 17), Stampede (16), Devour (7), the block pose, 59 to 60 fps on Aaron's Mac, no new errors, and Stormline's own M1 effects.
- One 0.5 s stall showed up in the air combo run while screenshots were being taken. It did not come back in later punch runs without screenshots, but the air combo itself was not repeated that way.
- Checked before the redesign and not again: four M1s into a block break the guard on the fourth.
- Not checked: two real players, real network lag, phones, being parried, the sparring partner.
