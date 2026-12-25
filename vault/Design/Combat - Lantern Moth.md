# Combat - Lantern Moth

Hollow's own winged kagune. It started from the butterfly kagune in `ButterflyWings` / `ButterflyFX`, which is untouched. Third form on **G**: Marrow Lash, Myriad, Lantern Moth. Moves, timing, hitboxes and damage are Marrow Lash's.

![[lantern_moth_growth.jpg]]
![[lantern_moth_skewer.jpg]]
![[lantern_moth_block.jpg]]

## Look
- Four moth wings on black lacquered ribs, long hindwing streamers, burnt charcoal rims with live embers.
- Bluish crimson: wine at the root, crimson and rose mid-wing, violet and cobalt dust outside.
- Every surface is textured: overlapping scales, wavy bands, tapering veins, fur at the root, dusted eyespots, bamboo joints under lacquer, crazed charcoal, cord lashing at the hinge.
- Fire is crimson, going violet, with blue tips. Keep it deep: night bloom turns pale fire white or hot pink.

## Pull-out (1.55 s)
1. Sparks catch on the shoulder blades.
2. A tongue of fire runs out along each rib, the leading one first.
3. The folded wing follows inside the fire, then the fan opens.
4. The fire dies from the hinge outward. Putting it away runs the same thing backward.

## Files
- `blender/lantern_kit.py` builds the meshes and maps, `blender/lantern_preview.py` renders them.
- `src/client/Controllers/CombatController/LanternWings.luau` poses the wings and draws the fire. Colours and timing are at the top.
- `ReplicatedStorage.Hollow.Combat.LanternKit` holds the templates (Fore 7,392 tris, Hind 5,116 tris, 2048 px maps).
- The importer drops a bone that nothing is weighted to (b55 fore, b15 hind). The renderer skips them.
- Backups in ServerStorage: `ButterflyKagune_original_backup` (the scripts before this work) and `LanternKit_amber_v1` (the first, amber textures).

## Not checked yet
Two real players at once, phone performance, how the sounds sit in the mix.
