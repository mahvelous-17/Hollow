---
tags: [hollow, research, facade, architecture, blender]
---

# Facade anatomy and depth layering

Back to [[00 Index]]

## Why Night City facades read as "real"
From CDPR statements and the techniques above (confirmed parts marked):
- **Layered history**: styles from different eras overlap on the same street, and buildings carry later additions (signs, AC, cages, extensions) on top of the original architecture (Jonkers; GDC recap).
- **Real proportions** for doors/windows (confirmed).
- **Broad / mid / high frequency** detail balance plus resting space (confirmed).
- **Shadow-casting depth**: bars and grates cast shadows, so decoration was kept simple to avoid clutter (confirmed). Depth itself is a lighting tool.

## The depth layer stack (inferred; standard environment-art practice)
Think of a facade as 5 depth layers. Flat buildings (like Hollow's current boxes) have only layer 2.

| Layer | Depth from wall plane | Examples (Tokyo mixed-use) |
|---|---|---|
| 0 Recess | −0.5 to −1.5 studs | Window glass set back from frame, recessed entrances, balconies cut into the volume |
| 1 Wall | 0 | Tile/concrete/plaster surface |
| 2 Trim | +0.2 to +0.5 | Floor-slab bands, window frames, sills, cornice, parapet cap, pilasters |
| 3 Attachments | +0.5 to +3 | AC units on brackets, balcony rails, drainpipes, external stairs, sign boxes, awnings, shutters boxes |
| 4 Overhang | +3 to +8 | Vertical blade signs, horizontal awnings, overhead cables, elevated walkways |

| 5 Across the street | spans the street | Skybridges, cable bundles, lantern strings, sign gantries, viaducts (in almost every street shot of the video study) |

**Rule of thumb:** every facade the player sees from the street needs **at least layers 0, 2, 3**. Layer 4 on main streets, and something from layer 5 in most street views.

Gameplay evidence: one window bay repeated with AC units placed as separate instances, fire escapes bolted on as a layer, simple massing with rich attachments. See patterns 1–3 in [[19 Video study - observed building patterns]].

## Tokyo zakkyo building anatomy (for Hollow's original design)
- **Ground floor (16 studs):** full-width shopfront glass or roller shutter, a separate narrow door to the stairwell, a sign band above, an awning or noren, stand signs on the sidewalk.
- **Floors 2–N (12 studs each):** horizontal window strips with aluminum frames; each floor is a different tenant → **one vertical blade sign** on the corner listing tenants, plus window-stickers/lettering on the glass per floor.
- **Side walls:** often blank (neighbors were going to build against them) with exposed concrete, rain streaks, a few small windows, AC units and pipes. Great place for big billboards.
- **Roof:** parapet, rooftop billboard frame (steel lattice), water tank, stair/elevator penthouse, antenna, railing.
- **Back side:** external steel fire stairs, laundry, gas meters, pipes.

## Blender modeling notes
- Bevel visible edges slightly (0.05–0.1 stud) with **weighted normals** so edges catch light — huge for "sharp and clean" look at low cost.
- Recessed windows: model the frame with depth instead of a flat colored plane; glass as a separate MeshPart (so it can be Glass material or a fake interior card).
- Keep each kit piece under a few hundred to ~2k triangles; attachments under ~500.

Related: [[11 Windows and fake interiors]], [[04 Modular kits and prefab buildings]], [[17 Hollow - prioritized building changes]]
