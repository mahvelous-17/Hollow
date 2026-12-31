# Combat: Stormline

The fast one. A kagune worn on the arms and legs: copper cords run from a cage on the back to porcelain cuffs and greaves, and glass-edged blades grow out of the forearms, elbows and calves, with mint lightning in the glass. Our own design. Aaron asked (Dec 26) for a fast fighter in the spirit of a lightning ghoul, quick like Executioner but not like it, and not more tentacles. Since Dec 31 its hits leave a charge: see Polarity below.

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

Aaron asked twice on Dec 26: first for better effects than thin white lines, then for a more 3D, realistic feel, because painted pictures still looked like flat images. So the effects are now solid meshes (`blender/stormline_fx_kit.py`, in `ReplicatedStorage.Hollow.Combat.StormlineFxKit`), played by `StormlineFX`.

- **Lightning:** four forked bolts with a bright channel inside a glow. A bolt swaps to another mesh, turned another way, about 20 times a second.
- **Slashes:** a sharp edge with torn streams behind it that spread and fall away, and current twisting round it. They pass behind and in front of a body.
- **Hits:** a star of shards, lightning thrown out on all sides, embers that bounce off the road, smoke, and small arcs that leap over the target.
- **Road:** Thunderclap and Groundstrike heave up slabs with light in the cracks, throw chunks and roll out smoke. Surge and Tempest send lightning over the road without breaking it.
- **Light:** each hit and slam has a lamp with real shadows. The smoke (`tools/ui_art/stormline_smoke.py`) has no light of its own, so it takes the colour of whatever is near.
- **Brightness:** the place blooms a lot at night, and neon over about half green turns white or cyan. That is why the colours in the script look darker than they do on screen, and why dying light cools to mint.
- **Still painted** (`tools/ui_art/stormline_vfx.py`): the fine sparks and the thin trail on each blade. Its other sheets are no longer used.
- **Limits:** 24 bolts, 70 chunks and embers and 5 lamps at once, for everybody together.

![[stormline_groundstrike.jpg]]
![[stormline_tempest_vfx.jpg]]
![[stormline_skyhook.jpg]]
![[stormline_jolt.jpg]]
![[stormline_surge_vfx.jpg]]
![[stormline_cyclone_hit_day.jpg]]
![[stormline_thunderclap_day.jpg]]

## Polarity (Dec 31)

Aaron asked for five abilities and turned down a first set because they all felt like heavy attacks. He picked the polarity idea, with a bar, to give the kagune more tech. So the three new abilities do not hit anybody themselves. They change the rules of the fight. Every number is in `Combat/Polarity`, the server side is `CombatService/Polar`, the look is `CombatController/PolarityFX` and `PolarityBar`.

You are plus (mint) or minus (violet). Whoever you hit takes your charge for 7 seconds, and shows a plus or a minus over their head. **Likes repel, opposites attract.**

| Input | Name | What it does |
|---|---|---|
| Z, 1.4 s | Invert | Changes your pole. It does not break an M1 string. The bar crosses over and keeps 80% |
| X, 11 s | Polarity | Everyone charged within 42 studs reacts: your own charge is thrown away (up to 46 studs), the other one is dragged to you. It spends the bar |
| V, full meter | Dynamo | For 9 s the bar stays full, X comes back in 3.2 s, Z in 0.9 s, and every Z pulses everyone charged nearby |

- **The bar** fills toward your pole, 10 for a light hit and 20 for a heavy one, half on a block. It holds for 10 s and then leaks. The fuller it is, the harder X throws. From the mark at 70 on, X breaks a block.
- **Slam:** a body thrown into a wall, a post or another body takes 7 more and is stunned. A throw bends up to 20 degrees to find something to hit.
- **Turn:** Z while they are in the air reverses them, once per X.
- **Short:** a hit on someone who carries the other charge does 2 more damage and fills the bar twice as fast. That is the reason to press Z in the middle of a string.
- **Surge** goes up to 36 studs toward the other charge. **Tempest** drags the other charge in first.
- X with nobody charged costs 2.5 s instead of 11. The X tile says Repel, Attract or Both before you press it.

The longest string tried so far is Jolt, Rake, Cyclone, Z, Tempest, X into a wall: 46 damage on an NPC, near Myriad's best (about 42 by the same count).

### Tested in Studio (Dec 31, one player)

- Worked: throw, pull, wall and body slams, the turn in the air, breaking a guard with a full bar, long Surge, Tempest's drag, Dynamo and its pulses, an M1 string that goes on through Z, and an NPC with Stormline throwing the player into a wall. No script errors. Myriad still works.
- Not tested: two real players, a phone, a parry against X, and how the sounds are balanced.

Pictures are kept with the project files until it is settled what of the new interface goes into this public repo.

## Tested in Studio (Dec 26, one player)

- Every move hit the sparring partner for the damage in the table. The four M1s landed 0.24, 0.31 and 0.45 s apart, and the air string (Jolt, Rake, Cyclone, Skyhook, Groundstrike) connected.
- 60 frames a second with it out, and no script errors from it.
- G goes through all six forms. The Kagune page had no room for six tabs, so they now sit three to a line.
- With the new effects: checked at night, and two moves by day. 60 frames a second through an M1 string, Surge and Tempest, no script errors, and nothing left behind after.
- Not tested: two players, a phone, a parry, and how loud the lightning is. Studio's sound was off, so the start and peak times of the seven `zap` and `sizzle` clips in `MyriadSounds` are guesses.
