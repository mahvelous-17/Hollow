# Combat: Bellwether

The tank. A huge horned gauntlet on each of the user's own arms, and one horned serpent for a tail.

- Aaron asked (Dec 26) for slower attacks, mostly the M1s, that do more damage and feel like a tank, but stay balanced.
- Later that day he asked for the two fist tentacles to become gauntlets the user wears, each with a small stem to the back, and for the snake to be just a tail.
- Then he found it dull next to the other kagune and the gauntlets a little too big, and asked for effects made for fire instead of the borrowed electric ones.
- On Dec 31 he still found the effects a little odd and the snake tail too big. The fire was repainted in the style he liked on the other kagune, and the tail cut down.
- Whether Bellwether goes in the official game is still open.

Numbers are in `Combat/BellwetherMoves`, body poses in `Combat/Poses`, sounds in `Combat/MyriadSounds`. The models come from `blender/bellwether_kit.py`.

![[bellwether_molten_day.jpg]]
*Standing, under a daytime sky.*

![[bellwether_painted.jpg]]
*Toll, Knell, Stampede and Devour, from the player's camera.*

Earlier versions: [[bellwether_gauntlets.jpg]], then the simulated fire in [[bellwether_fire.jpg]].

## The gauntlets and the tail

- **Gauntlets:** a bone fist, stepped plates, a coiled ram horn on each side and an elbow spike, in black glass and gold with molten cracks between the plates. They are about 16% smaller than the first ones (`GAUNT_WIDTH`, `GAUNT_LENGTH`); hitboxes did not change. They are fixed to the lower arms, so a punch is a body pose and the user really throws it.
- **Stems:** one thin strand of muscle with three bone rings from each cuff to the upper back.
- **Stance:** while the kagune is out, the arms stay bent under the weight.
- **Tail:** trails behind in an S and swings against each punch. It is about 38% smaller than at first (`TAIL_SIZE` 0.5), so its head is smaller than a gauntlet. It only attacks in Devour.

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
- **In the attacks:** painted strokes with a white-hot edge, an orange body and charred tips. All of it is in `CombatController/BellwetherFX` and is used only by Bellwether.
- **One clear shape for each blow.** The old fire piled arcs, rings, smoke and a fireball on one spot, which from behind the player was a shapeless ball that hid him.
- **How it burns:** each shape has four paintings, from fresh to burnt out, so it tears into ink instead of fading. It stops with the hit-stop and is gone before the next punch lands.
- **The paintings** come from `tools/ui_art/bellwether_paint.py`. They are drawn on Beams, which run a picture along its height, so the script saves Slash, Edge and Wall turned on their side. Keep that if they are repainted.

| Move | What it paints |
|---|---|
| Toll, Peal | one slash along the path of the fist |
| Maw | a slash closing in from each side |
| Knell | two overhead slashes, then a ring and a pillar of flame and a pair of ram's horns |
| Upheave | two rising slashes and a small pillar |
| Felling | two falling slashes and the horns |
| Stampede | a ring at the start, a stroke behind each fist, the horns and a second ring where it lands |
| Devour | two burning jaws that shut on the target |
| Every hit | flames thrown out of the target, and embers |

| Painting | Ids, fresh to burnt out |
|---|---|
| Slash | 133071863989942, 91977894237919, 128410982625794, 84475482902075 |
| Wall (ring) | 73894699133714, 125376646809633, 71851179430159, 105036164118055 |
| Bloom (hit) | 121375475930557, 93382665124009, 94413420744626, 137611787768324 |
| Plume (pillar) | 125450641289698, 127713043985819, 81421772928376, 94587792878336 |
| Horn | 114807391167456, 85290554982645, 97831019281528, 135858270438192 |
| Hot edge | 114557957612433 |
| Small flames on the body | 86921538826781 |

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

- Checked in Studio with the painted fire, one player against a standing NPC, by day and by night: the M1 string (12, 12, 10, 20), Stampede (16), Devour (7), the block pose, 60 fps with no stalls during M1s on Aaron's Mac, no new script errors.
- The air combo was only looked at. The test clicks came too late for the server to count its two hits, so its damage (6, 17) was last confirmed with the version before. Nothing in it changed but the fire.
- The repo's `BellwetherMoves` and the shared combat scripts are behind the ones in the open Studio place, which other work has changed.
- Checked before the redesign and not again: four M1s into a block break the guard on the fourth.
- Not checked: two real players, real network lag, phones, being parried, the sparring partner.
