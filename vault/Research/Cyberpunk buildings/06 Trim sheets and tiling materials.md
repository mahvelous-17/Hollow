---
tags: [hollow, research, trim-sheet, textures, blender, roblox]
---

# Trim sheets and tiling materials

Back to [[00 Index]]

## Where this comes from
CDPR's equivalent is the tileable multilayer library ([[05 Layered materials - the multilayer system]]). On Roblox, **trim sheets are the closest practical substitute**, and Roblox's own showcase *Beyond the Dark* built **~90% of its architecture from a few swappable trim sheet sets** (confirmed, Roblox docs).

## What a trim sheet is
One square texture with horizontal bands: each band is a different surface treatment (cornice molding, tile, metal panel, window frame, concrete edge, rubber seal…). Meshes are UV'd so each face lands on the right band, and bands tile along one axis. Many different meshes share one texture → fewer textures, more batching, consistent texel density.

## Roblox rules (confirmed, Roblox docs)
- **Square, max 1024×1024** for SurfaceAppearance.
- Maps: Albedo, Normal (**OpenGL**), Roughness, Metalness (+ optional Emissive mask).
- **Avoid details that only suit one object** — anything on a trim shows up everywhere.
- **Keep trims clean**: stains repeat visibly. Put heavy grime in decals or unique maps.
- **Make a trim template first**, then every trim set shares it, so you can swap sets (clean metal → rusted metal) without re-UVing.
- Name SA nodes with `_SA` suffix, package them as a material library.
- SurfaceAppearance doesn't work on Parts (no UVs); it needs MeshParts.

> [!question] Test in Studio
> Whether SurfaceAppearance repeats a band when UVs go past 0–1 horizontally is not documented. Roblox's avatar spec says UVs must stay in 0–1, while environment trim workflows commonly let strips run long. **Test once** with a long cornice mesh whose UVs run from 0 to 4 in U. If it doesn't wrap, cut long strips into repeated segments (each 0–1) instead — the instancing makes that cheap anyway.

## Hollow trim set proposal (original design, not CDPR)
Three 1024 trim sheets cover most buildings:
1. **T_Concrete_Tile** — bands: exposed concrete floor-edge, small square mosaic tile (very Shōwa), large ceramic wall tile, rendered plaster, rain-streak plaster, metal flashing cap, louver/vent strip, drain gutter.
2. **T_Metal_Frame** — aluminum window frame profiles, shutter (roller) slats, steel railing bars, corrugated sheet, sign box edge, painted steel with chips, rubber seal.
3. **T_Shopfront** — awning fabric, tiled shop base, stainless kick plate, wooden noren rod/frame, sign rail, glass block, menu board frame.

Plus **tileable MaterialVariants** for big flat areas: brick (2 colors), concrete (clean/stained/wet), asphalt (dry/wet), sidewalk tile, roof membrane.

Each trim has **clean** and **worn** versions on the same layout.

## Blender trim UV workflow (confirmed steps, Blender 4.x)
1. Model in quads running along one axis; terminate big faces with an edge loop or Inset so edges can land on a strip.
2. Edit Mode, face select. Select one strip of faces.
3. `U` → Smart UV Project, then select one quad and **Follow Active Quads**.
4. If the quad isn't rectangular, Align Auto edges first, then Follow again.
5. `R 90` if rotated wrong, then `G`/`S` to drop the strip onto its band in the trim image.
6. Only scale by **whole numbers** along the tiling axis to avoid seams.
7. Pie caps (cylinders): stack the triangles onto one slice and drop on a strip.
8. Big plain areas: don't force trims; put them on a tileable material on a separate MeshPart, or on a plain band of the sheet.

## Texel density
CDPR targeted **2× The Witcher 3's texel density** for first-person close-up, then relaxed it (confirmed). Hollow is third-person on Roblox: a sensible target (inferred) is **~64 px per stud** for trims at street level (Roblox recommends 512² for 10×10-stud objects ≈ 51 px/stud and 1024² for 20×20 studs). Upper floors can use half.

Related: [[05 Layered materials - the multilayer system]], [[16 Blender to Roblox workflow]]
