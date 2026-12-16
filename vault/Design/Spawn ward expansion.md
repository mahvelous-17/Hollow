---
tags: [hollow, city, level-design, spawn]
created: 2026-12-16
---

# Spawn ward expansion

Aaron (15 Dec): the spawn map "looks odd ... all the buildings are too compact. The map needs to be larger."

**Why it felt compact.** The spawn district (`Workspace._HeroLab`) was a 300 × 300 stud asphalt lot floating in the void: one 144-stud hero street, the apartment, the hunt yard and the shrine lane, all packed into the north half, with bare asphalt around them and nothing past the edge. Every view ended in black sky or an empty lot.

**What changed.** `src/HollowSpawnExpansion.lua` builds `Workspace._HeroLab.Expansion`, a ward about **1120 × 560 studs** (x -560..560, z -1820..-1262) around the old lot, about 7× the old playable area. Nothing inside the old lot was moved.

![[57_spawn_ward_aerial_before.jpg]]
![[57_spawn_ward_aerial_after.jpg]]

## Layout
Street hierarchy from [[24 Hollow - street and path design brief]]:

| Street | Type | Width | Where |
| --- | --- | --- | --- |
| Kiri Avenue | P1 avenue, tree median, signals | 60 | z -1500, the whole width |
| Trackside Street | P5, along the viaduct | 24 | z -1280, west and east of the old lot |
| West / East Street | P2-ish main streets | 34 | x -175 and x 215, framing the old lot |
| Far West / Far East | side streets | 28 | x -390 and x 410 |
| South Street | side street | 28 | z -1690 |

Blocks (each a different type, per [[23 Anti-repetition rules]]):
- **North-west:** a yokocho block (lantern alleys, gates) and a house block with lanes, poles and wires.
- **North-east:** a covered shotengai that runs from Trackside Street to the avenue, and an office block.
- **Middle:** a park between West and East Streets with a pond plaza, blossom trees, benches, lamps, a kiosk and a hokora at the end of a diagonal path (the reward).
- **South:** office towers that close the park's southern view; mixed infill and housing either side.
- **Old lot edges:** a row facing the avenue with two lanes and a pocket plaza cut through it, a row on West Street with a forecourt where the hero street points west, a row on East Street, and two mid-rise rows plus coin car parks in the empty corners west of the hero street.
- **Map edge:** a ring of tall backdrop buildings just outside invisible walls, so every street ends on a building face instead of sky (closed vistas). North-south streets end at T-junctions.

![[58_kiri_avenue_night.jpg]]
![[59_ward_shotengai_night.jpg]]
![[60_ward_park_night.jpg]]
![[61_hero_street_west_vista.jpg]]

## How it is built
```lua
local X = require(game.ServerStorage.HollowSpawnExpansion:Clone())
X.build()   -- streets, blocks, park, backdrop (VERSION attribute, skips if built; X.build(true) rebuilds)
X.dress()   -- kit props (HollowCityDress), PBR facades and windows, HollowSignDress signs, day/night tags
-- then HollowZFight: Z.fix(workspace._HeroLab.Expansion) until 0 pairs
```
- Buildings come from the same generators as the main city (`HollowCityBuilder`, `HollowCityDistricts`), so the look matches.
- **Overlap guard:** every building checks its footprint against existing `_HeroLab` parts before it is placed, so the apartment, hunt yard, warehouse, viaduct piers and hero street are never touched.
- The `HollowCityDetail` shop-interior pass is **not** run here (it adds about 100 parts per shop). Ground-floor shops are lit glass instead.
- Lights are tagged `HollowNightLight`, sign GUIs `HollowSign`, non-window neon `HollowNeon`.

## Checks (16 Dec)
- 15.5k parts from the build, 34k after dressing (kit meshes and printed signs).
- Z-fight: 0 pairs inside Expansion, 0 pairs between Expansion and the rest of `_HeroLab` (the 2 pairs left in `_HeroLab` were there before).
- Playtest under a minute: the player spawns in unit 302 as before (PrologueStage Intro), lands and runs on the avenue, park, shotengai and yokocho; pathfinding from the apartment's FrontStep reaches the park (313 studs), shotengai (394), yokocho (567) and the far east block (563). No warnings or errors.

## Not done yet
- Nothing north of the viaduct yet: the RailBackdrop wall still closes that side. A crossing under the viaduct into a northern ward, or a link to the big Yogiridai city at the origin, is the obvious next step.
- No traffic or pedestrians on the new streets.
- The new blocks use the generic city facades; the hero-quality kits (shophouses, zakkyo) are only in the old lot.
