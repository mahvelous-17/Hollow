---
tags: [hollow, research, windows, interiors, roblox]
---

# Windows and fake interiors

Back to [[00 Index]]

## What CDPR has
- Shipped shader list includes `parallaxscreen.mt` (parallax glass for screens) and **parallax decals** / mesh-decal parallax (modding docs). The industry-standard trick for city windows is **interior mapping**: a shader that draws a fake 3D room (back wall, floor, ceiling, side walls) behind flat glass using the camera angle. I could not find a CDPR source confirming exactly which Night City buildings use interior mapping vs. blocked glass, so treat that part as (inferred).
- Most windows in open-world cities are **dark/reflective glass with blinds, curtains or lit/unlit variation**, not real rooms.

## Roblox options (best to worst for Hollow)
1. **Layered window card (recommended).** Glass pane set back 0.5–1 stud into the frame, with a second card ~1–2 studs further back carrying an interior image (curtain, blinds, room silhouette). Real geometry depth gives real parallax for free. Night: give the back card an **EmissiveMask** (lit room) at varied `EmissiveStrength`; leave ~40–60% of windows dark. Cost: two quads per window, instanced.
2. **Window atlas variants.** One trim/atlas with 8–16 window states (curtain closed, blinds half, lit warm, lit cool TV, dark, office fluorescent). UV different windows to different cells. Variety without extra textures.
3. **Glass material + interior props** only for ground floor shops the player walks past (cheap low-poly shelves, counters, a light). Hollow's 11_shop_interiors already started this.
4. **SurfaceGui interior mapping** (community systems on DevForum). Proven at ~800 windows by one author, but SurfaceGuis per window are considered too expensive for general worldbuilding by other devs, and they don't work on meshes. Use only for a few hero windows, if at all.

Roblox has **no native parallax/interior shader** (there's an open feature request).

## Night window rules (inferred)
- Mix color temperatures: warm 2700K homes, cool 5000K offices, blue TV flicker on a few.
- Lit windows should cluster (whole floor lit = office), not be random confetti.
- Upper floors of residential = curtains; office floors = fluorescent strips visible on the ceiling card.
- Do not make glass fully opaque flat color — that's what currently reads as "toy" in Hollow's screenshots.

Related: [[12 Signage, neon and emissives]], [[10 Facade anatomy and depth layering]]
