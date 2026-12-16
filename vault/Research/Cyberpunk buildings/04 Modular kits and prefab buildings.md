---
tags: [hollow, research, modular, blender, roblox]
---

# Modular kits and prefab buildings

Back to [[00 Index]]

## What CDPR did
- **Hand placed, not procedural** (confirmed). "It was all created by hand by our artists." Procedural building generation was tested and rejected: "we were never happy with the results." Every building silhouette was placed by hand.
- **Modular parts, like survival-game base building** (confirmed, GamersGlobal). Buildings were assembled from modular parts. **Prefabricated archetype buildings** could be dropped in and then customized. **Grid patterns in concept art** helped size the parts.
- **Prefabs repeated, varied by texture/decal/graffiti** (confirmed, GDC recap). Editing one source asset updates every instance across the city.
- **Kitbashing** existing assets into new prefabs kept things optimized (confirmed, outsourced team).
- **Semi-procedural spline tools** for roads, cables, foliage and terrain (confirmed). Roads were drawn as node splines that placed road/bridge/overpass meshes plus decorations; artists then hand-adjusted.
- **Real-world proportions** for doors and windows, "players notice when they don't fit" (confirmed).
- **First-person metrics rebuilt** from scratch; props like benches and bottles communicate building scale (confirmed).

## Three-level kit structure (inferred, standard practice that matches the above)
1. **Pieces** — wall bays, corners, window bays, floor slabs, cornices, storefronts, roof parapets, stairs.
2. **Archetype buildings** — a pre-assembled building (e.g. "5-storey zakkyo, 2 bays wide") saved as a Package.
3. **Placed instance** — a copy of an archetype, then customized: swap storefront, change tint, add signs, AC units, decals.

## Roblox translation

### Grid
- Roblox imports Blender units 1:1 as studs. 1 stud ≈ 28 cm (Roblox docs).
- Pick **one grid for the whole project**. Roblox's *Beyond the Dark* used a **16-stud** grid; the environment-art course used **5-stud** steps.
- Suggestion for Hollow (inferred; match whatever the city thread already uses):
  - **Floor height 12 studs** (~3.4 m, typical Tokyo mixed-use).
  - **Ground-floor height 16 studs** (taller shop level).
  - **Bay width 8 or 12 studs** (window bay), corners 4 studs.
  - Snap major pieces to a 4-stud grid; small dressing can ignore the grid (Beyond Extent advice: keep the main grid, loosen it for detail).

### Piece list for a Tokyo mixed-use kit (starter)
- Ground floor: shopfront bay (glass + shutter variant), entrance bay, stair-door bay, blank wall bay, corner pillar.
- Upper floors: window bay ×3 styles (horizontal strip, punched window, balcony), blank bay, corner.
- Horizontal bands: floor slab edge/cornice strip, parapet cap, sign rail.
- Roof: parapet, stair/elevator penthouse, water tank, railing.
- Attachments (separate MeshParts, reused everywhere): AC unit, vertical sign frame, horizontal sign box, balcony rail, drain pipe, external stair, fire-escape ladder.

### Rules that matter on Roblox
- **Upload each mesh once, duplicate in Studio.** Same MeshId + same SurfaceAppearance = one draw call (Roblox perf docs). Importing a whole building as one FBX can give identical pieces different asset IDs and break instancing.
- **Pivots**: forward-most lower corner, snapping in grid increments (Roblox env-art course).
- **Split big pieces into child MeshParts** so you can turn off collision/shadows per part.
- **Packages with auto-update** for archetypes and for the SurfaceAppearance material library, so one edit updates the whole city — the Roblox equivalent of CDPR's "edit once, update every instance". *Beyond the Dark* had one wall panel package with 1,000+ instances.
- Do **not** make one 20k-tri mesh per building. Many instanced small pieces batch better and stream better (see [[09 LOD, proxies and streaming]]).
- Archetype variety: 4–6 archetypes per ward, each with 2–3 storefront swaps and tint variants, is enough when signage and dressing change per instance.

### Spline tools on Roblox (inferred)
Studio has no built-in spline placer. Options: a community plugin, or a simple command-bar script that places a cable/road mesh between two Attachments. Overhead power lines (very Tokyo) can be Beams between Attachments on utility poles, cheap and easy to edit.

Related: [[06 Trim sheets and tiling materials]], [[10 Facade anatomy and depth layering]], [[16 Blender to Roblox workflow]]
