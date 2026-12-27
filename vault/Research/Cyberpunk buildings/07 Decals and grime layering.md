---
tags: [hollow, research, decals, roblox]
---

# Decals and grime layering

Back to [[00 Index]]

## What CDPR did
- **Decals used heavily** — including to cover places where texel density fell short (confirmed, Niepokólczycki).
- **Prefabs varied with textures, decals and graffiti** so repeated buildings don't read as copies (confirmed).
- **Gang graffiti** shows territory; each gang has its own researched visual style (confirmed, Jonkers; GamersGlobal).
- Alley build-up demo: empty alley → dumpsters, litter, manhole covers, graffiti → lighting (confirmed, GDC recap).
- Shipped shader list (modding docs) shows the decal toolbox: plain/tintable decals; **normal-only, roughness-only, normal+roughness+metal** decals (they change surface response without color — e.g. wet patches, dents); **parallax decals**; **emissive decals**; **gradient-map recolor decals**; **puddle decals**; terrain-projected decals; animated/glitch decals; **mesh decals** (geometry with a decal material, not projected).
- Decals render in their own pass after static geometry (rendering analysis).

## Roblox translation

### Tools
| Need | Roblox object | Notes |
|---|---|---|
| One-off image on a face (poster, graffiti, stain) | `Decal` | Stretches to the face. Per face of a Part/MeshPart. Tint + transparency. |
| Repeating pattern on a face | `Texture` | `StudsPerTileU/V`, `OffsetStudsU/V`. Good for grime gradients that repeat along a long wall. |
| Grime that follows a mesh shape / wraps corners | **Mesh decal card**: thin plane MeshPart slightly off the wall with SurfaceAppearance `AlphaMode = Transparency` | Closest to CDPR mesh decals; supports normal + roughness, so stains can be glossy/wet. |
| Surface-only change (wet patch, dent) | Mesh decal card with near-transparent color but a normal/roughness map | Inferred; test visually. |
| Emissive decal (glowing sticker/sign) | Mesh card with SA EmissiveMask | Decal objects don't support emissive yet (Roblox, Feb 2026). |

### Performance (confirmed, Roblox docs)
- **Decals, Textures and particles don't batch well.** Each is extra draw cost.
- **Overlapping semi-transparent surfaces** make the engine draw pixels several times. Keep decals from stacking 3–4 deep.
- Prefer **separate small textures over atlases** for Decals (texture streaming loads the whole atlas at the highest requested resolution).
- For **mesh decal cards**, the opposite: put many grime shapes on **one atlas SA** so all cards share one material and instance well. (inferred trade-off)

### Grime layering recipe for a Hollow building (inferred)
1. **Base**: trim sheet + tileable (clean).
2. **Ground band** (0–3 studs): dirt/splash strip along the base of every wall — one Texture or one long mesh card, dark, rough.
3. **Rain streaks** under every window sill, AC unit and sign — mesh cards from a streak atlas. This is the single most "real city" detail.
4. **Corner and edge wear**: worn trim strips on corners and parapets.
5. **Story layer**: posters, sticker bombing on poles, graffiti tags in back alleys (original Hollow tags, e.g. ghoul-faction marks or notices from Hollow's own ghoul-hunter agency). Keep graffiti and stickers in the **bottom ~10 studs**, where people can reach. The gameplay video shows exactly this ([[19 Video study - observed building patterns]], pattern 8).
6. **Ground decals**: gum spots, manhole covers, cracks, puddles (puddles: mesh card with low roughness + dark color).

Related: [[13 Set dressing density and storytelling]], [[08 Vertex paint and per-instance variation]]
