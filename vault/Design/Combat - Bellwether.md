# Combat: Bellwether

The tank. A huge horned gauntlet on each of the user's own arms, and one horned serpent for a tail.

- Aaron asked (Dec 26) for slower attacks, mostly the M1s, that do more damage and feel like a tank, but stay balanced.
- Later that day he asked for the two fist tentacles to become gauntlets the user wears, each with a small stem to the back, and for the snake to be just a tail.
- Then he found it dull next to the other kagune and the gauntlets a little too big, and asked for effects made for fire instead of the borrowed electric ones.
- On Dec 31 he still found the effects a little odd and the snake tail too big. The fire was repainted in the style he liked on the other kagune, and the tail cut down.
- He liked the repaint better and asked for the effects to look more 3D. Every flame became a solid shape.
- The solid shapes felt like making 3D models with each punch. He asked for 3D flames, not solid objects, so each blow threw single moving flames.
- Those still did not look like flames: they were smooth, separate and followed the swing, and read as orange feathers. The fire now comes from a real fluid simulation.
- He liked that better, but it took up too much of the screen and parts still looked like PNGs. It is now a little over half the size, with soft edges.
- Whether Bellwether goes in the official game is still open.

Numbers are in `Combat/BellwetherMoves`, body poses in `Combat/Poses`, sounds in `Combat/MyriadSounds`. The models come from `blender/bellwether_kit.py`.

![[bellwether_molten_day.jpg]]
*Standing, under a daytime sky.*

![[bellwether_small_fire.jpg]]
*One Toll from the player's camera.*

Earlier versions: [[bellwether_gauntlets.jpg]], the simulated fire in [[bellwether_fire.jpg]], the flat painted fire in [[bellwether_painted.jpg]], the solid flames in [[bellwether_3d_fire.jpg]], the single flames in [[bellwether_live_fire.jpg]], then the large fire in [[bellwether_real_fire.jpg]].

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
- **In the attacks:** simulated burning gas. Fuel burns to heat, the heat makes it swell and rise, its swirls tear the edges, and it cools through yellow, orange and red to smoke. All of it is in `CombatController/BellwetherFX` and is used only by Bellwether.
- **What makes it read as fire and not feathers:** a few large pictures that overlap into one body, edges that are ragged at every size, and flames that leave the fist and then climb. Never stretch a flame thin, and never space flames out evenly.
- **Two kinds of picture:** a *lick* burns from a root and has a direction, a *billow* rolls out from a point. Billows are for hits and the heart of a heavy blow, everything else is licks.
- **What makes it look like a pasted picture:** a hard outline, a flat foot, appearing at full size, and standing still. So the edges go thin and orange (`soften` in the script), roots fade out, flames flare up from under half size, and fire keeps moving at 35% speed during the hit-stop (`HELD`).
- **Size:** flames along a punch are about 3 to 4 studs. Keep them under the height of the player, so that the target and the street stay in view.
- **Brightness:** `GLOW` 0.16 and `BRIGHT` 1.2. At 0.3 and 1.25 the middle washed out to white. At 0.06 and 0.95 it looked painted.
- **The player stays visible.** Flames on the near side of a ring are lower, and the Stampede streams go past the shoulders.
- **One clear shape for each blow.** Heavy moves come in steps: Knell's strokes land first and its horns rise as they burn out.
- Strokes slow down with the hit-stop and are gone before the next punch lands.
- Emitters are made ahead and reused, at most 420 flames at once for everybody together.

| Move | What it shows |
|---|---|
| Toll, Peal | fire along the path of the fist, streaming back off it and up |
| Maw | the same, closing in from each side |
| Knell | two overhead strokes, a ring of flames, then two great flames that part like horns |
| Upheave | two rising strokes and a pillar of fire |
| Felling | two falling strokes and the horns |
| Stampede | a ring at the start, flames streaming off each fist, the horns and a second ring where it lands |
| Devour | two burning jaws that shut on the target |
| Every hit | flames thrown out of the target, half of them toward the camera, and embers |

| Asset | Id |
|---|---|
| Licks (`tools/ui_art/bellwether_fire_sim.py`, drawn with `Q=0.85`), 4 x 4 frames each. The first and third are also on the body | 100988611642958, 104381971085741, 97480092493551 |
| Billows, same script | 118661317615906, 111382889915369, 119414060654621 |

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

- Checked in Studio with the simulated fire, one player against a standing NPC: the M1 string (12, 12, 10, 20), the air combo (12, 12, 10, then 6 and 17), Stampede (16), Devour (7), no new script errors. Every move was viewed by day from behind the player. The larger fire ran at 60 fps during the M1 string on Aaron's Mac, and it was also viewed from the side at night; the smaller one was not checked again for either.
- Measured on the clips: at its biggest the fire covers about 7% of the screen, against 28% before.
- The console says "No asset content representation found" for the six fire pictures, which were minutes old. They show all the same; look again later whether the lines are gone.
- The repo's `BellwetherMoves` and the shared combat scripts are behind the ones in the open Studio place, which other work has changed.
- Checked before the redesign and not again: four M1s into a block break the guard on the fourth.
- Not checked: two real players, real network lag, phones, being parried, the sparring partner.
