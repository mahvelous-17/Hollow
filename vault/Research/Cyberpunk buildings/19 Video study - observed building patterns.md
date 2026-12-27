---
tags: [hollow, research, video-study, patterns, roblox, blender]
created: 2026-12-08
---

# Video study: observed building patterns

Back to [[00 Index]] · Evidence: [[18 Video study - frame log]]

These are patterns that repeat across the ~45 frames studied. Each one gives the evidence (timestamps from the frame log), what it tells us about how the city was built, and how to do it in Roblox and Blender. All of it is **technique**. Hollow's shapes, signs and text must be its own.

---

## 1. One window bay, many states
**Seen:** the residential block at 7:58:41 is a strict grid of one repeated window bay. Variety comes from (a) AC unit on the left, the right, or missing, (b) lit vs dark vs blinds, (c) a fire escape laid over some bays. The garage row at 6:45:00 repeats one shutter bay, with one shutter open and lit.
**Matches CDPR:** "prefab parts repeated, varied with textures, decals and graffiti" ([[04 Modular kits and prefab buildings]]).
**Roblox / Blender:**
- One window-bay MeshPart (frame + recess + sill), one glass/interior card, and **one AC-unit MeshPart placed as a separate instance**. Don't bake the AC into the bay; moving it is what creates variety.
- Window interior states from an atlas ([[11 Windows and fake interiors]]).
- Ground-floor shutter bay with 2 variants: closed shutter, open with a lit interior card. Open about 1 in 4.

## 2. Bolted-on layers over a simple mass
**Seen:** fire escapes and stair cages bolted to facades (1:14:30, 7:58:41); a corrugated box added on top of an older concrete base (6:41:40); projecting box balconies, slatted vent panels, porthole windows (1:15:53); framed lightboxes bolted to walls (6:45:00).
**Reading:** the base massing is simple. Richness comes from **attachments in front of it**, which is the depth stack in [[10 Facade anatomy and depth layering]].
**Roblox:** keep the building body as a few big instanced pieces; spend the part budget on a shared **attachment kit**: fire escape modules (landing + stair flight + ladder), AC unit, vent panel, cage, lightbox frame, box balcony. Attachments have **CastShadow on** when they're big (fire escapes throw great shadows) and off when small.

## 3. Things that cross the street
**Seen:** pedestrian skybridges (1:15:53, 7:53:40); overhead cable bundles (1:13:50); billboard gantries over the road (11:49:20); elevated highways framing vistas (4:12:10); lantern strings (9:46:00); viaducts and megastructure ceilings (7:13:50, 6:53:20).
**Reading:** almost every street view has **something overhead**. It closes the top of the "street canyon", gives depth layers and frames the end of the street. Hollow's screenshots show open sky above every street, which reads as empty.
**Roblox:**
- Overhead cables: `Beam` between Attachments on poles (cheap, curved with `CurveSize0/1`).
- Lantern strings: one Beam for the wire + instanced lantern MeshParts with a little emissive.
- Skybridges and sign gantries: kit pieces. One skybridge per 2–3 blocks is enough.
- Use them to **frame the end of long streets** so every street ends in a composed view.

## 4. Signage lives low, hero ads live big
**Seen:** on towers, signs stay on the lower ~10 floors with plain walls above (4:12:10). A few **very large** single-image ads on blank walls or tower faces (7:53:40, 7:58:41, 11:38:20). A round tower wrapped in **stacked billboard rings** (4:12:10). Rooftop **channel letters** and **billboards on steel frames** (6:41:40, 14:51:00). Billboards **on gantries and poles aimed at drivers** (11:49:20).
**Reading:** a clear hierarchy: a few huge hero ads, mid-size shop fascias at the ground and first floor, small plaques and stickers at eye level. Blank wall is kept as a canvas for the hero ad.
**Roblox:** sign kit types to build: fascia box with backlit letters, blade sign, rooftop steel-frame billboard, rooftop channel letters, framed lightbox, pole/gantry billboard, wall banner. Hero ads: **one per block, on a blank side wall**. Use original Hollow art. See [[12 Signage, neon and emissives]].

## 5. Lines of light
**Seen:** neon tubes outlining shop windows (0:56:52); a neon strip along the top of an awning that grazes the wall below (0:57:02); cyan LED lines up tower corners (11:00:50); neon lines along the base of mesh cladding (8:34:40); linear lights in soffits under canopies and arcades (6:53:20, 10:28:20); lit parapet strips on rooftops (10:01:30).
**Reading:** at night, buildings are **drawn with lines of light that follow their edges**. Even dark facades read because their outlines glow. This is the single most visible night trick in the video.
**Roblox:**
- Thin `Neon`-material Parts or MeshParts (0.1–0.2 studs thick) along edges: window frames, awning tops, tower corners, parapet tops. They glow through bloom and cost almost nothing.
- Where the line should **light the wall** (the awning grazing light), add a `SurfaceLight` facing down on a few hero spots. Light range 6–10, no shadows.
- Keep each building to **1–2 line colors**.

## 6. Shop interiors light the street
**Seen:** pink interiors spilling onto the sidewalk (0:56:52); recessed lit shopfronts under canopies (6:53:20); an open garage lit inside (6:45:00); lit vending machines everywhere.
**Roblox:** each lit shop gets a cheap interior (back card + 2–3 props) and **one SurfaceLight or PointLight just inside the glass**, aimed out, colored like the shop. Vending machines: emissive front + optional small PointLight. Do this only along walkable streets.

## 7. The ground plane carries a lot of color
**Seen:** green and blue painted lanes, red-painted curbs (1:15:53, 9:45:00, 6:29:10); hatched yellow boxes and stencilled road words (1:15:53, 6:53:20, 10:28:20); sidewalk slab seams (0:56:42, 10:35:30); tyre skids, litter, stains, puddles everywhere; manholes with steam.
**Reading:** the floor is a designed surface, not a flat grey plane. It's where much of the street's color and wear lives.
**Roblox:**
- Road markings as **thin MeshPart decal cards** or `Decal`s on road parts (crossings, stencilled words in original Japanese/English, hatched boxes).
- Sidewalk: tileable MaterialVariant with real slab seams, plus a **colored curb strip** kit piece.
- Litter/skid/stain decal cards from one shared atlas.
- Wet variant materials for rain ([[14 Lighting the city]]).

## 8. Graffiti and grime live at eye level
**Seen:** graffiti only up to ~3 m on the residential block (7:58:41) and the tiled wall (0:57:02); dirt and litter piles at the wall base (6:45:00); rust streaks under steel (1:14:30); edge wear on parapets (12:56:00).
**Roblox:** limit graffiti and sticker cards to the **bottom 10 studs** of walls, as people would actually reach. Rust streak cards under every steel attachment. A darker band at wall bases ([[07 Decals and grime layering]]).

## 9. Rooftops are finished
**Seen:** from above (10:01:30) every roof has HVAC, vents, hatches, antennas, dishes, red corner beacons and lit parapet edges. Steam rises from roof vents across the skyline (1:15:53, 10:35:30).
**Why it matters for Hollow:** ghouls travel across rooftops. Players will look at roofs more than in Cyberpunk.
**Roblox:** a rooftop kit (HVAC box, vent stack, water tank, hatch, antenna, dish, beacon) plus **red beacon Neon parts with a slow blink** on tall buildings. Steam: a `ParticleEmitter` on a few vents near the player's path only (particles batch badly; see [[15 Roblox budgets cheat sheet]]).

## 10. Haze makes depth (and hides distance)
**Seen:** fog layers on the highway (7:15:50), rain silhouettes (9:15:30), daytime haze (10:01:30), orange district fog (11:38:20). The **night sky is never black**: hazy blue-grey or orange.
**Reading:** fog does three jobs: depth layers, mood/district color, and hiding the low-detail distant city ([[09 LOD, proxies and streaming]]).
**Roblox:** `Atmosphere` with Density ~0.3–0.45 and Haze 1–2.5, **Color and Decay tinted per ward**. Night sky and Atmosphere color in the dark blue-grey range, never pure black. This also makes SLIM-LOD and skyline proxy buildings look fine.

## 11. Old against new, low against tall
**Seen:** pagoda-style market roofs against concrete towers (1:13:50); a gate roof framing a tower avenue (4:12:10); low shops under megastructures and viaducts (7:13:50, 6:53:20).
**Matches CDPR:** the "rule of contrast" and "town within a town" ([[02 Art direction and city readability]]).
**Hollow:** place small wooden/tile two-storey buildings (an izakaya, a shrine, an old house) next to 10+ storey blocks, and run shop rows under the elevated rail.

## 12. Each district has its own light color
**Seen:** sodium-orange industrial night (11:38:20), cyan/teal downtown (11:00:50), pink neon street (0:56:52).
**Matches CDPR:** district color coding ([[02 Art direction and city readability]]).
**Roblox:** per-ward `Atmosphere.Color`, street-lamp color, and ColorCorrection TintColor, blended with a client script when the player crosses a ward boundary.

---

## What the video adds or corrects in earlier notes
- **Corrected (note 12):** I had said signs should go dark or dim in daytime. In the daytime frames, **big screens and lightbox billboards stay lit**, and neon tube signs read through their colored housings. Updated: dim neon tubes in daytime, but keep screens and lightboxes on.
- **Strengthened (note 14):** the night sky is never black, and haze/fog is used heavily.
- **New:** lines of light, things crossing the street, ground-plane color, and finished rooftops weren't covered before. They are now in [[17 Hollow - prioritized building changes]].
