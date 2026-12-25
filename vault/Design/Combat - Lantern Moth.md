# Combat - Lantern Moth

Hollow's own winged kagune. It started from the butterfly kagune in `ButterflyWings` / `ButterflyFX`, which is untouched. Third form on **G**: Marrow Lash, Myriad, Lantern Moth. It has its own M1 chain; E is still Marrow Lash's Skewer.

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
| Scalestorm | three beats, each throwing burning scales 18 studs ahead | 3 + 3 + 4 |
| Last Light | rises on a downbeat, hangs, then both wings clap shut and launch | 15 |

40 in all (Marrow Lash: 38), and about 0.4 s longer. Wings are posed as whole wings (`LanternMoves.Flight`), never by dragging the tip: that is what made them look like ropes.

## Pull-out (1.55 s)
Fire, ribs, fan and glow each run on one long ease curve, and all of them overlap, so no stage has a visible start or stop. Rib roots lead and tips trail, so the wing unrolls instead of scaling up.

The flames are an 8 x 8 flipbook from a small fire simulation, streamed from fixed points along the ribs that travel outward with the burn. Strikes use under half as much, so the target stays visible. Putting the wings away runs the same thing backward.

## Files
- `src/shared/Combat/LanternMoves.luau` has the M1 numbers and wing poses, `LanternGusts.luau` the thrown fire, `Poses.luau` the body.
- `blender/lantern_kit.py` builds the meshes and maps, `blender/lantern_preview.py` renders them. `blender/flame_sim.py` simulates the fire flipbook.
- `src/client/Controllers/CombatController/LanternWings.luau` poses the wings and draws the fire. Colours and timing are at the top.
- `ReplicatedStorage.Hollow.Combat.LanternKit` holds the templates (Fore 11,208 tris, Hind 8,264 tris, 2048 px maps, with `ForeL` and `HindL` as mirrored left wings).
- The importer drops a bone that nothing is weighted to (b55 fore, b15 hind). The renderer skips them.
- Backups in ServerStorage: `ButterflyKagune_original_backup` (the scripts before this work), `LanternKit_amber_v1` (amber) and `LanternKit_v2_crimson` (flat crimson, before the resculpt).

## Not checked yet
Two real players at once, phone performance, how the sounds sit in the mix.
