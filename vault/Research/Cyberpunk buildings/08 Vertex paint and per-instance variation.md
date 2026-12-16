---
tags: [hollow, research, variation, roblox]
---

# Vertex paint and per-instance variation

Back to [[00 Index]]

## What CDPR and the industry do
- CDPR's main variation tool was the **multilayer mask + mlsetup swap** ([[05 Layered materials - the multilayer system]]), not vertex color. Same mesh, different "appearance".
- Industry-standard companions (inferred from general practice and Beyond Extent / 80.lv breakdowns): **vertex painting** to blend two tileables (clean ↔ dirty) on one mesh; **per-instance color variation**; **world-space dirt masks** across identical pieces.

## Roblox reality
- **Vertex colors**: imported FBX vertex colors do tint MeshParts that use `TextureID`/plain color, but **SurfaceAppearance ignores them** (DevForum report, staff reply 2021: not on roadmap). There's an open request for vertex-color support in SA; I found no sign it shipped. Treat vertex paint as unavailable for PBR buildings. (confirmed as of the sources; verify in current Studio)
- **No world-space masks** and no custom shaders.

## What to do instead
1. **SurfaceAppearance.Color + TintMask** — per-instance color, free performance-wise. Give every archetype 4–6 approved tints per style (avoid random RGB; use a palette).
2. **Clean / worn trim swaps** on the same UV template.
3. **Grime mesh cards** at different positions per instance ([[07 Decals and grime layering]]).
4. **Attachment variety**: different AC counts, sign boxes, laundry, plants, shutters open/closed. This sells variety more than surface tone does.
5. **Rotate/mirror** modules where it's not obvious; mix 2–3 window styles in one facade.
6. **Low-poly unlit props without PBR** (tiny clutter far from camera) can use vertex color instead of textures to save texture memory. (inferred)

Related: [[04 Modular kits and prefab buildings]]
