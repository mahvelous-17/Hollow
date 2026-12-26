# Combat: Bellwether

The tank. A huge horned gauntlet on each of the user's own arms, and one horned serpent for a tail.

- Aaron asked (Dec 26) for slower attacks, mostly the M1s, that do more damage and feel like a tank, but stay balanced.
- Later that day he asked for the two fist tentacles to become gauntlets the user wears, each with a small stem to the back, and for the snake to be just a tail.
- Whether Bellwether goes in the official game is still open.

Numbers are in `Combat/BellwetherMoves`, body poses in `Combat/Poses`, sounds in `Combat/MyriadSounds`. The models come from `blender/bellwether_kit.py`.

![[bellwether_gauntlets.jpg]]
*Front, back, a hook just after it lands, and walking at night.*

## The gauntlets and the tail

- **Gauntlets:** a bone fist, stepped plates, a coiled ram horn on each side and an elbow spike, with green muscle glowing between the plates. They are fixed to the lower arms, so a punch is a body pose and the user really throws it.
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

- Checked in Studio with the gauntlets, one player against a standing NPC: the M1 string (12, 12, 10 and 20 damage; hits 0.57, 0.56 and 0.87 s apart), the air combo, Devour from 19 studs, Stampede, drawing, putting away, the block pose, walking, day and night, 60 fps on Aaron's Mac.
- Checked before the redesign and not again: four M1s into a block break the guard on the fourth.
- Not checked: two real players, real network lag, phones, being parried, the sparring partner.
