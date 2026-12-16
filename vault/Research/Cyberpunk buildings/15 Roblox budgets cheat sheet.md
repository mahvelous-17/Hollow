---
tags: [hollow, reference, roblox, performance]
---

# Roblox budgets cheat sheet

Back to [[00 Index]]

## Hard limits (Roblox docs, confirmed)
| Thing | Limit |
|---|---|
| Triangles per imported mesh | 20,000 |
| SurfaceAppearance texture map | 1024×1024 |
| General uploaded texture | up to 4096×4096 |
| UV sets | 1 |
| Materials per mesh | 1 (split meshes if you need two) |
| Normal maps | OpenGL tangent space |
| Metal workflow | metalness only |
| Unit scale | 1 Blender unit = 1 stud ≈ 28 cm |

## Recommended sizes (Roblox docs)
| Object size | Texture |
|---|---|
| ~5×5 studs | 256 |
| ~10×10 studs | 512 |
| ~20×20 studs | 1024 |
| minor images | ≤256 |
| Default Part material density | 1024 px over 8×8 studs |

Texture memory scales with **pixels**, not file size: 1024² = 4× a 512².

## Triangle guidance (inferred, from Roblox/third-party guidance)
| Asset | Triangles |
|---|---|
| Small clutter | tens – few hundred |
| Kit wall bay | 200 – 2,000 |
| Attachments (AC, sign box) | 100 – 600 |
| Hero landmark piece | few thousand, split into parts |

## Draw calls (Roblox docs)
- Draw calls matter more than triangles.
- **Instancing**: same MeshContent + matching SurfaceAppearance (or matching TextureContent/material) → one draw call.
- Upload each mesh **once**, duplicate in Studio.
- Decals, Textures, particles **don't batch well**.
- Check with **Shift+F2** (client) or Render Stats → Timing.

## RenderFidelity Automatic distances
Highest < 250 studs · Medium 250–500 · Lowest > 500.

## Streaming defaults
StreamingMinRadius 64 · StreamingTargetRadius 1024 · test at 64.

## Lights and shadows
- Shadows off below quality level 4.
- CastShadow off on small parts. Light.Shadows off unless needed. Small Range. Disable distant lights.

## Emissive (since Feb 12 2026)
SurfaceAppearance / MaterialVariant / TerrainDetail: `EmissiveMaskContent` (grayscale, red channel), `EmissiveStrength`, `EmissiveTint` (last two scriptable). Glow only, no light cast.

## Phone test
Always check a mid-range phone at street level and from a rooftop.
