---
tags: [hollow, research, signage, roblox, kit]
---

# Tokyo sign kit: how Hollow's signs are built

Back to [[00 Index]] · builds on [[12 Signage, neon and emissives]]

Code: `src/HollowSignKit.lua` (builders) and `src/HollowSignDress.lua` (city-wide swap). Both live in ServerStorage in the place. Built 2026-12-14, saved as place version 55.

## What real Tokyo signs have (study notes)
- **Stacked tenant blade (袖看板 / 突き出し看板)**: one tall box projecting from the building corner, split into one lit panel per tenant, top floor at the top. Each panel: floor tag (2F, 3F, B1), small category word (スナック, 麻雀), big name in vertical type, romaji line and phone number at the foot. White acrylic faces with coloured type, or solid colour faces with white type, or dark faces with glowing type. Aluminium caps, stiles and dividers; steel arms and wall plates; a conduit and junction box on the wall.
- **Fascia (平看板)** over the shop: framed lightbox with a logo square, name and sub line; raised channel letters on a dark backer with gooseneck lamps; or a wooden board with brush-weight lettering for food shops.
- **Street level**: lit stand signs on casters with a power cord to the shop (電飾スタンド看板, about 450×450×1100 mm), chalk A-frame menu boards, nobori flags on poles with water-filled bases, scrolling LED message boards.
- **Upper floors**: square wall box signs and cut-vinyl lettering on windows with the tenant name, floor and phone.
- **Roofs (屋上広告塔)**: board on a steel lattice with cross-bracing, catwalk and handrail, floodlights on arms, red beacon.
- Latin names on a vertical sign run sideways, not letter-stacked. The long-vowel mark ー turns vertical (｜).

## Rules learned in Studio
- **SurfaceGui budget (confirmed by test).** With ~2,650 SurfaceGuis, far signs drew blank. Turning off the 1,675 shop-shelf labels fixed it. The fix that keeps them: `MaxDistance = 45` on shop-interior SurfaceGuis. Every kit sign also sets a MaxDistance (blades 450, fascias 260, street-level 90–150, rooftop unlimited).
- One SurfaceGui per visible face, with every panel drawn inside it, and a modest PixelsPerStud (blades 14, fascias ~20).
- The first screenshot after moving the camera often shows blank signs while text loads; take a second one.
- Z-fighting: the kit builds with 0 pairs. The A-frame's back leaf is 0.05 narrower, rooftop braces alternate depth, and wall plates are 0.13 thick so no face lands on the wall's window band plane.
- All names are invented. Phone numbers use 03-0xxx, which is never a real Tokyo number.
