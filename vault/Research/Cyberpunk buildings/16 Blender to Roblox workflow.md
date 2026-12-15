---
tags: [hollow, reference, blender, roblox, workflow]
---

# Blender to Roblox workflow

Back to [[00 Index]]

## Scene setup
- Unit scale so **1 Blender unit = 1 stud** (Roblox reads imported units as studs). Model a 12-stud floor as 12 units.
- Grid snapping on, increment = kit grid (4 studs; see [[04 Modular kits and prefab buildings]]).
- Keep a "kit board" .blend: every piece laid out in a row, origin set per piece.

## Per piece
1. **Origin/pivot** at the forward-most lower corner (or logical attach point for props).
2. Quads where possible, watertight, no zero-thickness faces (Roblox spec).
3. Bevel visible edges + **Weighted Normal** modifier (applied) for crisp highlights.
4. **One material** per mesh. UV to trim sheet or tileable ([[06 Trim sheets and tiling materials]]).
5. Apply scale/rotation (Ctrl+A).
6. Naming: `KIT_<Style>_<Piece>_<Variant>` (e.g. `KIT_Showa_WinBay_A`). Props `PRP_`, decal cards `DCL_`.

## Export
- FBX (or OBJ for static), selected only, apply transforms, Forward/Up matching your Studio test (check one piece first).
- One file can hold many pieces; the 3D Importer creates one MeshPart per object. Make sure duplicated pieces in the .blend **aren't exported twice**: export the unique pieces only, then duplicate in Studio so they share MeshIds.

## Studio
1. Import via 3D Importer; delete auto-created TextureIDs if you'll use packaged SA.
2. Create `SurfaceAppearance` nodes per trim set (`SA_Concrete_Tile_Clean`, `_Worn`), package them, auto-update on.
3. Assemble archetypes; package each archetype.
4. Set `RenderFidelity = Automatic`, `CastShadow` per piece, collision fidelity Box for simple pieces.
5. Group into small models per building section for streaming, set `LevelOfDetail`.

## Texturing
- Substance Designer/Painter or Blender bake → export **OpenGL normal**, albedo, roughness, metal (skip metal for non-metals), emissive mask.
- Downsize roughness/metal 2× vs albedo/normal.
- For TintMask: paint tintable areas near-white grayscale in albedo, alpha = tint strength.

## Using AI generation tools (Roblox Studio has mesh/material/texture generators)
Fine for blockout props and quick variants; for kit pieces, hand-model so pivots, grid and trim UVs line up.
