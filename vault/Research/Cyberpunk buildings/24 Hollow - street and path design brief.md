---
tags: [hollow, design-brief, urban-design, level-design, streets]
created: 2026-12-08
---

# Hollow: street and path design brief

Back to [[00 Index]] · principles in [[21 Urban design - why paths feel good]] · types in [[22 Building typology catalog for Hollow]] · rules in [[23 Anti-repetition rules]]

Written as an architect's brief for the person building the city in Studio. It replaces "a grid of streets lined with buildings" with **a network of different kinds of path, each with its own section, and a sequence of spaces along them.** It fits the project's own reference set (`02-scramble-crossing`, `03-yogiridai-station`, `04-under-the-viaduct`, `05-shotengai-arcade`, `06-yokocho-alley`, `07-residential-lane`), which already names most of these spaces.

## 1. Design intent
- **Explore by curiosity, not by map marker.** From any point the player should see at least one thing they want to go to: a lit sign, a gate, a tower, a bridge, a lantern glow.
- **Every route is a sequence**, not a corridor: approach, threshold, space, reveal.
- **Three layers of city**: street level, an upper layer (bridges, decks, roofs) and a lower layer (underpasses, subway, basements). Hollow's ghoul gameplay lives on all three.
- **Tokyo, not a generic city**: irregular blocks, narrow lanes off big roads, the rail viaduct as a spine, shrines tucked between buildings, a scramble crossing as the main node.

## 2. Street hierarchy: seven path types
Widths are wall to wall, in studs. Roblox characters are about 5 studs tall; these widths are scaled up roughly 1.5× from real Tokyo so the camera has room.

| Type | Width | Section (left wall → right wall) | Overhead | Ground | Speed / role |
|---|---|---|---|---|---|
| **P1 Avenue** | 70–90 | sidewalk 10, planter strip 4, 2–3 lanes, median with trees 6, lanes, sidewalk 10 | sign gantries every ~150 studs, skybridges, the rail viaduct crossing | coloured bus lane, hatch boxes at junctions | driving, long views, landmarks at the ends |
| **P2 Shopping street (shōtengai)** | 30–40 | shopfronts both sides, no curb or a flush curb, bollards | **arcade roof** or banner line every 12–16 studs | patterned paving, different from roads | walking, dense shops, the main exploring street |
| **P3 Nightlife street** | 24–32 | T1/T10 fronts, one car lane, narrow sidewalks | cables, lantern strings, vertical sign columns leaning in | wet asphalt, light pools | night destination |
| **P4 Lane / yokocho** | 6–12 | shack counters both sides | plastic roof sheets, lanterns, cables, AC units | worn concrete, drains, crates | reward, shortcut, ghoul ambush |
| **P5 Under-viaduct street** | 24–40 | arch shops on one side, street, older buildings opposite | the rail deck (24–30 studs up) | stained concrete, puddles | compression, warm light, rail noise |
| **P6 Upper walkway** | 8–16 | railing, kiosks, benches | pergola frames, lanterns (9:46:20) | deck plates | preview views over the streets, connects decks and roofs |
| **P7 Residential lane** | 12–18 | low walls, gates, plants, bikes, T2/T3/T4 | utility poles and cables only | painted edge lines, manholes | quiet, dark, horror pacing |

**Rule:** a player should never walk more than ~2 blocks on one path type. Turning off an avenue should lead into a P2, P3 or P7 street, and those into P4 lanes.

## 3. Block layout: from a grid to a deformed grid
Tokyo's blocks are not equal squares. Large roads form **superblocks**; inside, narrow lanes wander. For Hollow:
- **Superblocks** of roughly 250 × 300 studs bounded by P1 avenues.
- Inside each superblock, 1–2 **P2/P3 streets** that bend by 10–25° and don't line up across the avenue (offset junctions = closed vistas for free).
- **P4 lanes** cut through blocks diagonally or with a dog-leg; each connects two streets and has one widening (a mini-plaza of 3–4 shacks).
- **One node** (plaza, shrine, crossing, station forecourt) per superblock.
- **The viaduct** runs through the city at an angle to the grid, so it cuts across streets diagonally and creates triangular plots, which give odd-shaped buildings and corners. This is the single biggest anti-grid move available.

Plan sketch of one superblock (not to scale):

```
 ════════════ P1 avenue ═══════════════════════════════════
 ║ T5 tower   │ T1 T1  │ plaza  │ T10 big sign ◄ ends P2 view
 ║ on corner  │ zakkyo │ (node) │
 ║────────────┘    ╲   └──┐     │
 ║ T3 mansion       ╲ P2 shōtengai (arcade roof) bends ~20°
 ║ setback top  T2  ╲   T2  T7 ┐
 ║  ┌─ P4 lane dog-leg ─┐    ╲  │  shrine pocket ◄ ends P4 view
 ║  │ yokocho widening  │     ╲ │
 ╳╳╳╳╳╳╳╳╳ rail viaduct on a diagonal (P5 arches below) ╳╳╳╳╳╳
 ║ T9 coin lot (gap) │ T4 danchi at an angle │ P7 lane │
 ════════════ P1 avenue ═══════════════════════════════════
```

## 4. A sample walk: station to shrine (about 600 studs, ~40 s)
This is the sequence to build first. Each beat is a change the player feels. Distances are approximate.

| # | Beat | Space | What the player sees | Cullen tool |
|---|---|---|---|---|
| 1 | Station exit | forecourt, wide and bright | the scramble crossing ahead; the ward landmark on the skyline | here and there |
| 2 | Scramble crossing (0–80) | big node, screens on 3 corners | the mouth of a covered shōtengai with a gate sign | punctuation |
| 3 | Shōtengai (80–240) | P2 under an arcade roof, bends 20° halfway | lit shops both sides; the bend hides the end; banners lead on | deflection |
| 4 | Small plaza (240–280) | a release with a tree, kiosk island, benches | a dark lane mouth with lanterns on the left | narrows / release |
| 5 | Yokocho (280–380) | P4 lane, 8 studs wide, very warm | a stair at the end climbing to an upper walkway | compression |
| 6 | Upper walkway (380–460) | P6 over the nightlife street | a view down over P3 neon; the viaduct and a shrine gate visible beyond | here and there (preview) |
| 7 | Under the viaduct (460–540) | P5, dark ceiling, warm arches | the bright end framed by the arch | narrows → release |
| 8 | Shrine pocket (540–600) | a calm gap: stone path, tree, gate | no neon; one warm lantern; quiet audio | closure, contrast |

Check every beat with the screenshot test in [[23 Anti-repetition rules]].

## 5. Nodes: four plaza designs
1. **Scramble crossing.** A 5–6 way junction with screens on 3 corner buildings at different heights, hatch and zebra paint on the ground, a raised station forecourt on one side with steps. The busiest, brightest node.
2. **Pocket plaza.** 40 × 40 studs carved from a block corner. A single tree or a sculpture as the focus, a kiosk island, a planter bench ring, a different paving colour. Buildings around it get their **best facades** facing in (1:15:12, 1:14:02).
3. **Lantern court.** A round or oval court inside a block, reached only by lanes, with a lantern ring and a central lit kiosk (like the round plaza at 7:10:00, but in Hollow's own form). It's visible from above as a reward for climbing.
4. **Shrine pocket.** Described in T8 ([[22 Building typology catalog for Hollow]]).

## 6. Transitions between wards
A ward change must be felt in under 5 seconds of walking:
- **Gate object** at the boundary: the viaduct itself, a ward-specific gate frame with light edges, or a sign gantry (2:23:00 shows the idea; Hollow should design its own form).
- **Change of light colour and fog tint** across ~60 studs (11:01:10 shows the light colour changing at a district entry).
- **Change of ground**: paving pattern and road paint palette.
- **Change of type mix and height** per the table in [[22 Building typology catalog for Hollow]].
- Optional: a "Now entering" toast, as the game does, tied to the same boundary.

## 7. Vertical network (Hollow-specific)
Ghouls move across roofs, so the upper layer is gameplay, not decoration.
- **Every block has 2+ ways up**: fire escape, external stair, a ramp in a car park, a stair from a plaza to a walkway, a ladder on a billboard frame.
- **Roof-to-roof gaps** of 6–14 studs between buildings of similar height for jumps; bigger gaps bridged by cables, signs or planks.
- **Rooftops are designed spaces** ([[19 Video study - observed building patterns]] pattern 9): tanks, plant rooms, fenced gardens, a rooftop bar, billboard frames to climb.
- **Down routes**: subway entrances, basement bars, a drainage tunnel. The curving lit tunnel at 8:35:10 is the mood to aim for underground.
- **Downward flow reads as progress** (CDPR podcast, [[21 Urban design - why paths feel good]]), so quest routes should end lower or at street level, not on a climb.

## 8. Fixing the current test street (`25_street_day`)
Concrete changes for the street already built, in order:
1. **Close the vista.** Put a T10 building with one big sign, or a T5 tower base, at the far end behind the gantry, so the street no longer ends in sky.
2. **Bend it.** Shift the far half of the right-hand build line by 6–8 studs, or bend the street 15° at the halfway point.
3. **Vary heights.** Make the right side's balcony block step down 3 floors at mid-block (setback crown), and drop one left-side building to a 2-floor T2 shophouse with a tile roof.
4. **Add a gap.** Replace one building with a coin lot or a shrine pocket; dress the exposed side walls.
5. **Mix sign formats.** Keep the blade signs on one side only; add fascia boxes, a lantern row and one rooftop frame on the other.
6. **Treat both corners** at the near crossing: one chamfered with an entrance, one with a corner sign column.
7. **Ground.** Change the sidewalk paving at the shops, add a hatch box at the crossing and a coloured curb strip.

## 9. Order of work (for the city build)
1. Block out the **path network and superblocks** with grey parts first (no detail), walk it, and fix the vistas.
2. Place **landmarks and nodes** next.
3. Fill blocks with **types**, following the anti-repetition rules.
4. Only then dress facades with the kits from [[17 Hollow - prioritized building changes]].

This matches CDPR's own order: blockout with compositional elements first, art later ([[03 Production pipeline - blockout to final]]; CDPR podcast in [[21 Urban design - why paths feel good]]).
