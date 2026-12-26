# Combat - Lantern Moth

Hollow's own winged kagune. It started from the butterfly kagune in `ButterflyWings` / `ButterflyFX`, which is untouched. Third form on **G**: Marrow Lash, Myriad, Lantern Moth. It has its own M1 chain, and since Dec 26 its own E, Nightdive.

![[lantern_moth_close.jpg]]
![[lantern_moth_growth.jpg]]
![[lantern_moth_skewer.jpg]]
![[lantern_moth_block.jpg]]

## Look
- Four moth wings of thin living skin on ringed horn ribs, long hindwing streamers, torn crusted rims with live embers.
- Bluish crimson: wine at the root, crimson and rose mid-wing, violet and cobalt outside.
- The relief is sculpted: branching veins, folds, wrinkles, wet blister eyes, fur at the root. The mesh itself sags, ripples and curls, and the shading maps come from the same relief. Keep the self-glow low (`GLOW_DAY`, `GLOW_NIGHT`): a strong glow flattens it into a picture.
- Fire is crimson, going violet, with blue tips. Keep it deep: night bloom turns pale fire white or hot pink.

## M1 chain
![[lantern_moth_m1_chain.jpg]]

| Hit | What it does | Damage |
|---|---|---|
| Wingcut | the right wings sweep across the front, wide open | 7 |
| Pirouette | a full spin with the wings held out; hits all round | 4 + 4 |
| Scalestorm | three beats, each throwing burning scales 18 studs ahead | 4 + 4 + 5 |
| Last Light | rises on a downbeat, hangs, then both wings clap shut and launch | 15 |

43 in all (Marrow Lash: 37), because it is the slowest chain, about 0.5 s longer. Wings are posed as whole wings (`LanternMoves.Flight`), never by dragging the tip: that is what made them look like ropes.

## Nightdive (E, Dec 26)
![[combat_nightdive.jpg]]
*Right to left: 0.1, 0.22, 0.32, 0.41 and 0.52 s after the press. The grey figure is the target.*

A low dive, up to 18 studs to a target (9 without one), and the wings cut in from both sides. 11 damage, 1 s stun, 6 s cooldown, lands 0.4 s after the press, and an M1 combo follows. Marrow pulls people in, the moth goes to them.

A player's movement reaches the server about 0.18 s late even in Studio, so at the hit the server still sees the moth halfway. For moves with `rush` it therefore checks the whole lane, up to `rush.reach` (24 studs) from the start. The button icon is still Skewer's picture.

## Flight (T)
![[lantern_moth_flight.jpg]]

T takes off, with the wings out. Move to steer, Space climbs, C sinks, Shift flies fast. Pushing forward also follows the camera when it looks well up or down, which is how touch and gamepad go down. T again folds to a glide.

| | |
|---|---|
| Speed | 28 studs/s, 44 fast, 24 gliding (sprinting is 21) |
| Stamina | 4 a second, 8 fast; 20 to take off; none comes back until you land. At 0 you glide down |
| Attacks and dash | work in the air; an attack swoops to its target's height |
| What drops you | a hit that stuns, blocking (the wings close), putting the kagune away |
| In combat with a player | no take-off, and a flight under way becomes a glide down (`PvP.inCombat`) |

The body leans with speed and the wings beat round it: `FlightMotion` works out both, so they never drift apart. A downstroke is quicker than the way back up, the hind wings follow the fore wings, and the tips bend late.

## Pull-out (1.55 s)
Fire, ribs, fan and glow each run on one long ease curve, and all of them overlap, so no stage has a visible start or stop. Rib roots lead and tips trail, so the wing unrolls instead of scaling up.

The flames are an 8 x 8 flipbook from a small fire simulation, streamed from fixed points along the ribs that travel outward with the burn. Strikes use under half as much, so the target stays visible. Putting the wings away runs the same thing backward.

## Files
- Flight: numbers in `Config.Flight`, who may fly in `Combat/FlightRules.luau`, the server in `Services/FlightService.luau`, the local body in `CharacterController/Flight.luau`, the look in `CharacterController/FlightMotion.luau`.
- `src/shared/Combat/LanternMoves.luau` has the M1 numbers and wing poses, `LanternGusts.luau` the thrown fire, `Poses.luau` the body.
- `blender/lantern_kit.py` builds the meshes and maps, `blender/lantern_preview.py` renders them. `blender/flame_sim.py` simulates the fire flipbook.
- `src/client/Controllers/CombatController/LanternWings.luau` poses the wings and draws the fire. Colours and timing are at the top.
- `ReplicatedStorage.Hollow.Combat.LanternKit` holds the templates (Fore 11,208 tris, Hind 8,264 tris, 2048 px maps, with `ForeL` and `HindL` as mirrored left wings).
- The importer drops a bone that nothing is weighted to (b55 fore, b15 hind). The renderer skips them.
- Backups in ServerStorage: `ButterflyKagune_original_backup` (the scripts before this work), `LanternKit_amber_v1` (amber) and `LanternKit_v2_crimson` (flat crimson, before the resculpt).

## Not checked yet
Two real players at once, phone performance, how the sounds sit in the mix.
