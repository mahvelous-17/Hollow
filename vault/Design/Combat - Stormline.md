# Combat: Stormline

The fast one. A kagune worn on the arms and legs: copper cords run from a cage on the back to porcelain cuffs and greaves, and glass-edged blades grow out of the forearms, elbows and calves, with mint lightning in the glass. Our own design. Aaron asked (Dec 26) for a fast fighter in the spirit of a lightning ghoul, quick like Executioner but not like it, and not more tentacles. The electric stun comes later.

Numbers are in `Combat/StormlineMoves`, body poses in `Combat/Poses`, sounds in `Combat/MyriadSounds`, the look in `CombatController/Stormline`. The model is built by `blender/stormline_kit.py` (then `stormline_holes.py`).

![[stormline_model.jpg]]
*The seven pieces on a stand-in body, in Blender.*

![[stormline_front.jpg]]
![[stormline_back.jpg]]
*In the game, on a square avatar.*

![[stormline_night.jpg]]
![[stormline_punch.jpg]]
*Jolt: the forearm blades shoot out to full length for the hit.*
![[stormline_cyclone.jpg]]
*Cyclone.*
![[stormline_surge.jpg]]
*Surge.*
![[stormline_tempest.jpg]]
*Tempest.*

## Moves

| Move | Input | Lands after | Damage |
|---|---|---|---|
| Jolt, a straight right | M1 1 | 0.15 s | 5 |
| Rake, the left elbow | M1 2 | 0.15 s | 6 |
| Cyclone, a spinning kick | M1 3 | 0.19 s | 7 |
| Thunderclap, a somersault into a heel drop | M1 4 | 0.30 s | 13 |
| Skyhook, a flip kick that launches | M1 4 with jump held | 0.18 s | 5 |
| Groundstrike | M1 in the air after it | 0.22 s | 12 |
| Surge, a dash up to 22 studs | E, 6 s | 0.34 s | 11 |
| Tempest, a spin on the hands, hits all round | R, 9 s | 0.20 s, then every 0.13 s | 3 + 3 + 3 + 5 |

## Balance

Worked out from the move data with the PvP rules (80% damage, 8% less per attack in a string), as in [[Combat - Bellwether]].

| M1 string on a player | Damage | Time | Damage per second | First hit lands after |
|---|---|---|---|---|
| Marrow Lash | 25 | 2.5 s | 10.1 | 0.19 s |
| Bellwether | 37 | 3.7 s | 10.0 | 0.36 s |
| **Stormline** | **21** | **2.2 s** | **9.6** | **0.15 s** |

- **Strength:** the first hit lands before anyone else's, so it wins a straight M1 race up close, and it is ready again soonest.
- **Weakness:** the M1s reach 8 to 10 studs against 11 to 13 for Marrow, one string does the least damage, and four blocked M1s take little from a guard. Breakout fills per attack taken, so it gives the target a way out after less damage than any other form.

## Effects

Aaron asked (Dec 26) for better effects than the thin white lines of the first version. All of the light is now painted by `tools/ui_art/stormline_vfx.py` and drawn by `StormlineFX` on beams and particles.

- **Lightning:** four pictures of forked lightning. A bolt changes picture and bend about 30 times a second, which makes it flicker.
- **Slashes:** each move has its own crescent along the path of the blade, tilted so a camera behind the player sees its face and not its edge.
- **Hits:** a 16-frame burst, sparks, a bolt from the blade that hit, and current crawling over the target. A heavy hit is bigger and crawls for longer.
- **Road:** Thunderclap, Groundstrike, Surge and Tempest send a web of lightning over the ground.
- **Brightness:** the place blooms a lot at night, so big lights are tinted mint and kept under a brightness of 1. Above that they turn into a white blob that hides the target.
- **A beam draws its picture from its second end to its first**, and its width can't be negative. Turn the attachments round to flip one.

![[stormline_thunderclap.jpg]]
![[stormline_groundstrike.jpg]]
![[stormline_surge_vfx.jpg]]
![[stormline_skyhook.jpg]]
![[stormline_cyclone_hit_day.jpg]]
![[stormline_thunderclap_day.jpg]]

## Adding the stun later

`StormlineMoves.CHARGE` says how much charge one hit of each move should leave on its target. Nothing reads it yet. The server would add it up where a hit lands (`CombatService`, `land`), and `StormlineFX.crawl(part, size, life)` keeps current crawling over a body and `StormlineFX.bolt(a, b)` draws lightning between two points, for the look.

## Tested in Studio (Dec 26, one player)

- Every move hit the sparring partner for the damage in the table. The four M1s landed 0.24, 0.31 and 0.45 s apart, and the air string (Jolt, Rake, Cyclone, Skyhook, Groundstrike) connected.
- 60 frames a second with it out, and no script errors from it.
- G goes through all six forms. The Kagune page had no room for six tabs, so they now sit three to a line.
- With the new effects: checked at night, and two moves by day. 60 frames a second through an M1 string, Surge and Tempest, no script errors, and nothing left behind after.
- Not tested: two players, a phone, a parry, and how loud the lightning is. Studio's sound was off, so the start and peak times of the seven `zap` and `sizzle` clips in `MyriadSounds` are guesses.
