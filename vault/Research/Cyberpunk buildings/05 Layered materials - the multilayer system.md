---
tags: [hollow, research, materials, shaders, roblox]
---

# Layered materials: CDPR's multilayer system

Back to [[00 Index]]

## What CDPR did
**The single biggest technique behind Night City's surfaces.**
- Layering was applied "to almost all our models": weapons, characters, environment objects, terrain (Krzysztof Krzyścin, Substance magazine) (confirmed).
- **No unique textures** for most assets. "We won't store any unique textures, but rather a library of common materials that will blend in runtime." (confirmed)
- Artists **paint masks** that choose which library material shows where. The engine flattens the layers per pixel (compute shaders bake visible layers into a runtime texture). (confirmed)
- **Material library** built almost entirely in Substance Designer. Every template outputs albedo, normal, roughness, metalness and **tiles on both axes**. Started with basics (concrete, plastic, brick) and grew. (confirmed)
- **Microblends**: small heightmap+normal patterns used at mask edges, so the transition from paint to rust or concrete to grime looks physical, not a soft blur. (confirmed)
- **Overrides**: each template has predefined variants (e.g. concrete → weathered, wet). (confirmed)
- Masks are unique per object but **sparse**, so they compress small. (confirmed)
- Tooling: a Substance Painter plugin with a preview shader matching the engine, and a "Remote Browser" linking engine + Painter + Designer. (confirmed)

### File structure (modding docs)
- `.mltemplate` — one surface (steel, plastic, concrete…) with color/normal/roughness/metal maps.
- `.mlsetup` — the list of layers on a mesh: which template, tiling, color, normal strength, roughness/metal scale, microblend.
- `.mlmask` — up to **20 masks**, one per layer, hand-authored per mesh.
- One mesh can blend up to 20 surfaces through one mask set.

**Why it matters:** the same building mesh can get completely different "appearances" (clean, dirty, painted, rusted) by swapping the mlsetup, without new textures. CDPR artist portfolios show "megabuilding appearances" built exactly this way.

## Roblox reality
Roblox has **no custom shaders** and **no runtime layer blending**. A MeshPart gets one SurfaceAppearance (4 PBR maps + emissive mask) or one MaterialVariant. So we fake the *benefits* of the system:

| Multilayer benefit | Roblox technique |
|---|---|
| Shared library instead of unique textures | **Trim sheets + tileable MaterialVariants**, packaged as a material library (Roblox *Duvall Drive* 3-tier system: unique 1:1 SA for hero props, shared trim SA for MeshParts, MaterialVariants for Parts/terrain). See [[06 Trim sheets and tiling materials]]. |
| Color variants from one texture | **SurfaceAppearance.Color tint** + **AlphaMode = TintMask** (alpha controls how much each area tints). Tinting costs nothing in performance. Paint the colorable areas near-white grayscale. One SA → many building colors. |
| Clean/dirty "appearances" | Make **2–3 versions of each trim sheet** with the **same UV template** (clean, worn, grimy). Swap the SA on a building to change its condition, as *Beyond the Dark* swapped clean ↔ rusted trim sets. |
| Mask-painted wear and edges | Bake wear into the trim strips themselves (edge strips with chipped paint), and add **decal/overlay meshes** for unique grime. See [[07 Decals and grime layering]]. |
| Wet override | Separate **wet MaterialVariants** for ground (lower roughness, darker). *Duvall Drive* used dry vs wet concrete variants and wet terrain overrides. |
| Microblend edges | Use alpha-cutout grime decals with sharp, noisy edges rather than soft gradients. |

### Practical texture settings (Roblox docs)
- SurfaceAppearance maps max **1024×1024**.
- Downsize roughness/metalness 2–4× vs color/normal without visible loss (*Duvall Drive*: normal 1024, color 512, roughness 256, no metalness).
- Leave MetalnessMap empty for non-metals.
- Delete the auto-applied MeshPart.TextureID when using a packaged SA (otherwise texture memory duplicates).
- Most SA properties can't change at runtime; `Color`, `AlphaMode`, `EmissiveStrength`, `EmissiveTint` can.

### Blender side
- Build trims in Substance Designer, Blender (bake from high-poly strips), or Material Maker.
- In Blender, keep each kit piece on **one material** (Roblox: one material per mesh). If a piece truly needs two materials (e.g. glass + frame), split it into two MeshParts.

Related: [[06 Trim sheets and tiling materials]], [[08 Vertex paint and per-instance variation]]
