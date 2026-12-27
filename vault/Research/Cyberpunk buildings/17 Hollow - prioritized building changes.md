---
tags: [hollow, action-list, buildings]
created: 2026-12-08
updated: 2026-12-08 (video study; pass 3 added Priority 0 layout and massing)
---

# Hollow: prioritized building changes

Back to [[00 Index]]

Based on the project screenshots `08_dressed_shopfronts`, `12_textures_daylight`, `13_night_wide` (Dec 8 build), CDPR's published methods, and the gameplay frame study ([[18 Video study - frame log]], [[19 Video study - observed building patterns]]). Ordered by **visual payoff per hour of work**. Items marked *(video)* were added or changed after the video study.

## What reads as "toy" right now
- Buildings are flat boxes: windows are flush, flat, **opaque orange or blue panels**; no frames with depth, no sills, no floor bands, no parapet.
- Signs are flat colored slabs with no housing, no brackets, no day state, and **they don't light anything**. At night the facades between signs are pure black voids.
- One wall material per building, no grime, no rain streaks, no ground band.
- Rooflines are bare, and the black night sky swallows tall buildings.
- Sign distribution is even across the whole facade, so nothing is the focus.
- *(video)* Streets have **open sky overhead** and **plain grey ground**. In the game, almost every street view has something crossing overhead, and the ground carries a lot of color and wear.

## Priority 0 — layout and massing (pass 3, do before facade detail)
The repetition comes mostly from **layout and massing**, not textures: equal block sizes, equal heights, flat roofs, one sign format and streets that end in sky. Fix these in blockout first; see [[24 Hollow - street and path design brief]].
- **A.** Close every street vista; bend or offset long streets ([[21 Urban design - why paths feel good]] principles 1 and 4).
- **B.** Mix building types and heights per [[22 Building typology catalog for Hollow]] and [[23 Anti-repetition rules]] (2+ floor difference between neighbours, setbacks, 3 roof types per view, special corners).
- **C.** Put a gap, setback or plaza in every block; add one node per superblock.
- **D.** Run the rail viaduct diagonally across the grid for arcades, triangle plots and compression/release.
- **E.** Apply the eight fixes to the current test street (section 8 of the brief).

## Priority 1 — biggest wins
1. **Real windows** ([[11 Windows and fake interiors]], [[10 Facade anatomy and depth layering]]). Replace flat panels with a window-bay kit piece: frame with a 0.5–1 stud recess, sill, glass set back, and a back card from a 12–16-state window atlas (curtains, blinds, lit warm, lit cool, office, dark). Night: emissive mask on lit states, ~50% dark. *(video)* Place **AC units as separate instances** (left/right/none) so one bay gives many looks.
2. **Facade depth layer**: floor-slab bands every 12 studs, corner pilasters, parapet cap, ground-floor sign rail. Bevel + weighted normals for crisp edges.
3. **Sign kit with housings + light spill** ([[12 Signage, neon and emissives]]): fascia box with backlit letters, blade sign, rooftop steel-frame billboard, rooftop channel letters, framed lightbox, neon tube on a backing board. Faces use SurfaceAppearance with an EmissiveMask; add a SurfaceLight to signs near walkways. *(video)* By day, dim the tube neon but **keep screens and lightboxes lit**.
4. **Night value fix** ([[14 Lighting the city]]): *(video)* the night sky is **never black**. Lift the sky and `Atmosphere` haze to a dark blue-grey, tinted per ward. Add light pools on sidewalks, a wet-asphalt MaterialVariant for reflections, and red aircraft beacons on tall towers.
5. **Lines of light** *(video)*: thin Neon strips tracing window frames, awning tops, tower corners and parapet tops, 1–2 colors per building. It's the cheapest way to make dark facades read at night (pattern 5).

## Priority 2 — surfaces
6. **Three trim sheets + tint masks** ([[06 Trim sheets and tiling materials]], [[05 Layered materials - the multilayer system]]): concrete/tile, metal frame, shopfront. Clean + worn versions on the same template. TintMask for per-building color.
7. **Grime pass** ([[07 Decals and grime layering]]): dirt band at the wall base, rain streaks under sills/AC/signs, edge wear on corners. *(video)* Keep graffiti and stickers in the **bottom ~10 studs**.
8. **Ground plane color** *(video)*: painted lanes, a colored curb strip, stencilled road words, hatched boxes, slab seams, litter and skid decals (pattern 7).
9. **Swap uniform brick** for a ward-appropriate mix: mosaic tile and plaster for Shōwa buildings, panel/curtain wall for newer towers. Brick only on a few.

## Priority 3 — the "lived-in city" layer
10. **Attachments everywhere** ([[13 Set dressing density and storytelling]]): AC condensers on brackets, drainpipes, balcony rails with laundry, fire escapes bolted to side/rear walls, vent panels, box balconies.
11. **Something overhead in every street** *(video, expanded)*: utility poles + cable bundles (Beams between Attachments), lantern strings, a skybridge or sign gantry every 2–3 blocks, shop rows under the elevated rail. Use them to frame the end of long streets (pattern 3).
12. **Lit shop interiors** *(video)*: about 1 in 4 ground-floor shutters open with a lit interior card and one light spilling onto the sidewalk (pattern 6).
13. **Finished rooftops** *(video; matters more for Hollow than for Cyberpunk, because ghouls run across roofs)*: HVAC, vents, tanks, antennas, dishes, blinking red beacons, steam emitters only near routes (pattern 9).
14. **Sign hierarchy**: one hero ad per block on a blank side wall, 3–6 medium signs, many small plaques/stickers at eye level; signs stay on the lower floors of tall buildings. Leave some walls calm.
15. **Ward identity**: accent color, style mix, light color and fog tint per ward ([[02 Art direction and city readability]], pattern 12), plus one skyline landmark each. Place old low buildings next to tall blocks (pattern 11).

## Priority 4 — scale and performance (do before the city grows)
16. **Kit discipline**: one grid (suggested 4-stud snap, 12-stud floors, 16-stud ground floor; match the current scale first), each mesh uploaded once, archetypes as auto-updating Packages ([[04 Modular kits and prefab buildings]]).
17. **Streaming**: buildings split into small models, `LevelOfDetail = SLIM` on static ones, Opportunistic stream-out, test at radius 64 ([[09 LOD, proxies and streaming]]). Ward fog helps hide the low-detail distance.
18. **Density checker** script per 128-stud cell (parts, decals, lights, particle emitters): Hollow's version of CDPR's object-count warning ([[03 Production pipeline - blockout to final]]).
19. **Phone test** every milestone ([[15 Roblox budgets cheat sheet]]).

## Suggested first sprint (one building, then roll it out)
Pick the corner building in `13_night_wide`. Build: window-bay kit (2 variants) + separate AC units + floor band + parapet + 3 sign housings + 1 trim sheet + grime cards + Neon edge lines + one overhead cable run + crossing paint on the corner. Set the sky and Atmosphere. Compare day and night screenshots against the current ones, then roll the kit out via Packages.
