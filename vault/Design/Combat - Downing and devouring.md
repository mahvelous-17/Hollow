# Combat: downing and devouring

A hit that would kill a player or an NPC puts them on the ground instead. They get up by themselves unless a player devours them with **B**. Numbers: `src/shared/Combat/Downed.luau`. What each kagune does, its timing and sounds: `src/shared/Combat/Devours.luau`. How it is wired: `docs/FOUNDATION.md`, "Going down and devouring".

- **Kid friendly (Aaron, Dec 30):** the kagune does it, never the mouth. It drains the body as light. No blood and no wet sounds.
- **One arm, then a second one, and every kagune its own way (Aaron, Dec 30):**

| Kagune | How it devours |
|---|---|
| Marrow | The right arm goes in, then the left, and both lift the body |
| Myriad | Three tails, one after another, that wind into one drill |
| Lantern Moth | The right wings fold over the body, then the left: a cocoon that burns |
| Bellwether | Right fist, left fist, then the serpent snaps shut |
| Stormline | One arm blade, then the other, and the charge runs through |
| Executioner | One tail: a stab, all the way out, a deeper one, then it pumps |
| Aristocrat | Two quick thrusts and a slow last one |
| Omen | The wing as a lance, up again, then down as a shroud |

- **Sound:** every hit is a layer of whip, stab, thud and low boom, with the kagune's own voice on top and a hum that rises while it drains. The whole mix is `LEVEL` in `DevourAudio`.
- **Short, like Grand Piece Online:** 1.6 s with the kagune out (1.4 before the second arm), plus the 1.6 s it takes to pull it out if it was away. No published number for GPO turned up, so this is an estimate.
- Down for 15 s after a player, 7 s after an NPC. Up again with 30% health and 3 s of safety.
- Any hit on the one who devours saves the one on the ground. Whoever devoured gets 35% health. Only players give the win and fill 40 hunger.
- Story parts are left alone. The man in the first hunt and the Butcher do not go down.

Seen in Studio, frozen or at full speed halfway through:

![[109_devour_each_kagune.jpg]]
