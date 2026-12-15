---
tags: [hollow, research, pipeline, workflow]
---

# Production pipeline: blockout to final

Back to [[00 Index]]

## CDPR / partner pipeline (confirmed)
Treehouse Ninjas built ~130 Night City locations and described these phases (80.lv):
1. **Story brief** — beats, backstory, start conditions, outcomes.
2. **Art brief** — mood boards, concept, style, **color progression**. Each district has its own visual language.
3. **Level design brief** — flow and the options each playstyle gets.
4. **First environment pass** — grey-boxed layout, tested with level designers, color-coded. Architecture and key dressing placed in "broad strokes".
5. **Draft lighting + final environment** — light early; playtest feedback drives architecture tweaks; then set dressing, decals, detailing.
6. **Lighting polish** — forms, shadows, reflections, silhouettes, layering; works across all times of day and weather.

Plus: **peer review in rotating pairs** (artists playtest each other's spaces).

Other CDPR notes:
- City started as **simple blockout shapes**, then the grey-block city was moved onto the finished tech (GamersGlobal).
- **Lighting was added during grey-block** to set mood early.
- Concept artists painted over level designers' grey boxes before env artists built them (Jonkers).
- Open-world areas built by artists; combat-heavy quest spaces by level designers (Niepokólczycki).
- Work is iterative: "complete" tasks were reopened when the team saw room to improve.
- An **in-engine performance tool warned when an area had too many objects**.

## Hollow version
1. **Blockout with Parts** on the kit grid (see [[04 Modular kits and prefab buildings]]). Color-code: grey = building mass, blue = traversable roofs/ledges, orange = mission spaces, red = no-go.
2. **Lighting pass in blockout** — set Lighting, Atmosphere, a few street lights. Judge silhouette and readability at night first since Hollow is mostly a night game.
3. **Screenshot paint-over** — take screenshots, paint over (or ask AI concept tools) to decide styles per block.
4. **Kit build** — swap blockout boxes for kit MeshParts.
5. **Dressing + decals** — see [[13 Set dressing density and storytelling]] and [[07 Decals and grime layering]].
6. **Final lighting + perf pass** — check draw calls (Shift+F2 / Render Stats), test on a phone, set StreamingEnabled LOD.

**Object-count warning, Roblox style:** write a small Studio command-bar script that counts BaseParts, MeshParts, Decals, Lights per 128×128-stud cell and prints the worst cells. That mimics CDPR's density warning tool. (inferred)
