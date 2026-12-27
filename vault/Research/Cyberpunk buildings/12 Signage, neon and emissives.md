---
tags: [hollow, research, signage, neon, emissive, roblox]
---

# Signage, neon and emissives

Back to [[00 Index]]

## What CDPR did
- Dedicated shaders (modding docs): **`signages.mt`** — "standard neon for advertising fonts", many colors, customizable with **textures and gradients**; **`neon_tubes.mt`** — glowing tube with a color parameter; **emissive mesh decals** with recolor + tiling; **holograms** (half-transparent, multi-tint); device diodes with up to three glow shades.
- Lighting team goal: "a living, digital film set" with an **unusually high density of light sources** (GDC 2022 abstract). Signs are part of the lighting, not just textures.
- District **color coding** shows up mostly through signage and light color.
- Ads were placed by hand like everything else.

## Anatomy of a convincing sign (inferred, applies to any city)
A sign has 4 parts. Hollow's signs currently have only #2.
1. **Housing** — a box with depth, a metal frame/edge, bolts, a mounting bracket to the wall. Visible when unlit (daytime!).
2. **Face** — the graphic. Lightbox signs glow evenly through a translucent face; **neon tube signs** are thin bright tubes on a dark backing.
3. **Glow** — bloom around the bright part.
4. **Spill** — the sign actually lights the wall, sidewalk and people under it.

Plus **daytime state**: in the gameplay video ([[18 Video study - frame log]]), **screens and lightbox billboards stay lit in daylight**, while neon tube signs read mainly through their colored housings. So dim tube neon in daytime, but keep screens and lightboxes on. *(Corrected 2026-12-08 after the video study; the earlier version said all signs go off by day.)*

## Roblox translation
| Part | Roblox |
|---|---|
| Housing | Kit MeshParts on the metal trim sheet: vertical blade box, horizontal box, roof billboard lattice. Reused everywhere. |
| Face | MeshPart with SurfaceAppearance: ColorMap = sign art, **EmissiveMaskContent** = where it glows (letters only for tube signs; full face for lightboxes). Shipped to live games Feb 12 2026. |
| Glow | Emissives use the Neon pipeline → bloom via `Lighting.Bloom`. Keep Bloom threshold so only emissives bloom. |
| Spill | Emissives **do not light other geometry**. Add **SurfaceLight** (facing out of the sign, Range 8–16, color = sign color) or a PointLight for big signs. Only on signs near the player path; `Shadows = false`. |
| Day/night | `EmissiveStrength` and `EmissiveTint` are scriptable at runtime: one client script tied to `ClockTime` dims tube-neon signs in daytime (screens and lightboxes stay on). Also flicker a few broken signs. |
| Light lines | Thin Neon parts along window frames, awning tops, tower corners. See pattern 5 in [[19 Video study - observed building patterns]]. |
| Neon tubes | Thin bent tube meshes with `Material = Neon` (cheap, glows), on a dark backing board. |
| Big screens | Scrolling `Texture` (animate OffsetStudsU) or a SurfaceGui with an ImageLabel sprite sheet on a few hero screens only. |

### Rules
- **Pure black ColorMap areas can't glow**; give letters a color or use EmissiveTint.
- High EmissiveStrength clips to white; keep color by staying moderate.
- One emissive mask channel = one glow color per texture (red channel only). Multi-color signs need the color to come from the ColorMap.
- **Sign art is all original**: invent Hollow shop names, ward names, faction ads, in-world products. Use real Japanese words for shop types (居酒屋, 質屋, カラオケ) — those are generic, not anyone's IP.
- Density: cluster signs at corners and on the first 3–4 floors; upper floors get a few tenant signs and one rooftop billboard. Leave some walls calm ([[02 Art direction and city readability]]).
- Hierarchy: 1 hero sign per block (big, animated or roof), 3–6 medium blade/box signs, many small window stickers.

Related: [[14 Lighting the city]], [[11 Windows and fake interiors]]
