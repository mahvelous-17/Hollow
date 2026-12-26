# Combat: Bellwether

The tank. Two ram-headed bone arms and one horned serpent. Aaron asked (Dec 26) for slower attacks, mostly the M1s, that do more damage and feel like a tank, but stay balanced. Whether Bellwether goes in the official game is still open.

Numbers are in `Combat/BellwetherMoves`, body poses in `Combat/Poses`, sounds in `Combat/MyriadSounds`.

![[bellwether_tank_windup.jpg]]
*Knell: both rams at the top of the wind-up.*

![[bellwether_tank_swing.jpg]]
*Peal, just after the hit.*

## What changed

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

- Checked in Studio with one player against an NPC: the M1 string (hits 0.57, 0.57 and 0.87 s apart, each inside the stun before it), the air combo, Stampede from 20 studs, Devour from 18, and four M1s into a block, which broke the guard on the fourth.
- Not checked: two real players, real network lag, phones, being parried, the sparring partner.
