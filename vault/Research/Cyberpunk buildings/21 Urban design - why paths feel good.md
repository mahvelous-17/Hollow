---
tags: [hollow, urban-design, level-design, wayfinding, architecture]
created: 2026-12-08
---

# Urban design: why some paths feel good and others feel boring

Back to [[00 Index]] · evidence in [[20 Video study - pass 3 urban frame log]] · applied to Hollow in [[24 Hollow - street and path design brief]]

This note puts the video observations next to the two classic urban-design frameworks that architects use for exactly this question, and next to what CDPR's own level designers have said. Every principle ends with a **Roblox rule** you can build.

## The short answer
A path feels good when **the player always has a reason to walk to the next point, and the view keeps changing as they do.** A path feels boring when you can see the whole thing from the start, nothing interrupts it, and the end shows nothing.

Hollow's current test street (`25_street_day`) shows the boring version. It runs dead straight, both sides keep the same height and build line, the signs repeat one format, the far end is open sky and fog, and the whole street is visible from the first step. The aerial (`01-aerial-night`) shows the same at city scale: a regular grid of blocks of similar height and flat roofs, with no plazas, no bends and no landmarks except one tower.

## Framework 1: Kevin Lynch, five elements of a legible city
Lynch's *The Image of the City* (MIT, 1960) found that people build mental maps from five kinds of thing: **paths, edges, districts, nodes and landmarks** ([Wikipedia](https://en.wikipedia.org/wiki/The_Image_of_the_City)). A city is easy to explore when each of these is clear.

| Element | What it is | Seen in the video | Hollow rule |
|---|---|---|---|
| **Paths** | channels people move along | road hierarchy: boulevard with tree median (4:12:10), avenue with coloured lanes (9:45:00), narrow lane (0:56:58), elevated walkway (7:11:20) | at least **4 street types** with different widths, paving and overheads (see [[24 Hollow - street and path design brief]]) |
| **Edges** | linear breaks: water, rail, walls | waterfront promenade (6:55:00), highway decks (6:34:40), city edge thinning to badlands (11:30:40) | give each ward one strong edge: the elevated rail, a canal, a retaining wall |
| **Districts** | areas with a shared character | "Entering a new area" at 11:01:10 with a change in light colour and building colour; red gate at 2:23:00 | ward = its own building mix + light colour + paving + sign palette (note [[02 Art direction and city readability]]) |
| **Nodes** | junctions and plazas you pass through | round lantern plaza seen from above (7:10:00), plaza with cherry tree (1:15:12), market plaza (1:14:02) | one named node per 2–3 blocks; never more than ~120 studs of street without a node or a turn |
| **Landmarks** | reference objects seen from afar | smoke stacks (1:14:42), monolith gate tower (9:45:00), Ferris wheel (12:56:40), ring-billboard tower (4:12:10) | each ward gets one **unique skyline silhouette** visible from most of its streets |

## Framework 2: Gordon Cullen, serial vision
Gordon Cullen's *Townscape* (1961; *Concise Townscape*, [Routledge](https://www.routledge.com/Concise-Townscape/Cullen/p/book/9780750620185)) describes a walk as a series of revealed views. Each "now" view should hint at a "next" view. His tools are:
- **Closure**: the view is stopped by a building, so the street becomes a room.
- **Deflection**: a bend or angled building that hides the next bit but hints at it.
- **Here and there**: you stand somewhere and see somewhere else you want to reach.
- **Narrows / release**: a tight or dark passage that opens into a big space.
- **Punctuation**: gates, arches, steps that mark a threshold.

The video uses every one of them:

| Cullen tool | Frames | What it does in the game | Roblox rule |
|---|---|---|---|
| **Terminated vista (closure)** | round neon sign at the end of the axis (0:56:20); lanterns + hologram at the end of a pedestrian street (0:56:47); monolith gate tower (9:45:00) | the player's eye lands on something at the end of the street, which gives them a reason to go there | **No street ends in sky or fog.** Put a lit sign, a building facade, a shrine, a tower or a bend at every street end. Check from both directions |
| **Deflection** | curved market corridor (7:05:50); curving pink tunnel (8:35:10); curving enclosed expressway (9:19:00) | the next view is hidden, light spills from around the bend | bend long streets by 10–25° every 80–150 studs, or shift the build line by 4–8 studs |
| **Here and there** | elevated walkway overlooking the lit destination street (7:11:20); view down onto a lantern plaza (7:10:00) | you see your goal before you can reach it, and the route to it is an exploration | give important places a **preview view** from a bridge, roof or stair before the entrance |
| **Narrows and release** | dark truss underpass opening to a bright street (7:58:20); road under a highway deck with a bright far end (6:34:40); canopy over the road (4:19:20) | the dark frame makes the next space feel bigger and brighter | alternate **covered and open**: viaduct, canopy, arcade, skybridge, then a plaza or crossing |
| **Punctuation / gate** | red portal frame with neon edges at a district edge (2:23:00); skybridges framing a boulevard (7:52:30); sign gantry (6:47:20) | thresholds tell you that you have entered somewhere new | put a gate object at every ward boundary and at the mouth of every special street |

## Framework 3: what CDPR's level designers say
From the CDPR *Answered* podcast, episode 30 ("Paths and Possibilities", [transcript](https://www.cdprojektred.com/en/blog/188/answered-podcast-episode-30-paths-and-possibilities-the-art-of-level-design-transcript-included)) and Miles Tost's GDC 2023 talk "Benefits of Missing Out" ([GDC Vault](https://gdcvault.com/play/1029213/Level-Design-Summit-Benefits-of); [summary](https://www.gamepressure.com/newsroom/cyberpunk-2077-and-non-linearity-cd-projekt-red-explains-what-wen/z05308)):
- **Guidance should be diegetic**, part of the world, and in a visual language the player learns early. The tools named are structure, contrast, negative space, framing the field of view, colour, movement and narration. Yellow arrows feel out of character. *(confirmed)*
- **Flow carries meaning.** Consistent down-flow reads as progress; an unexpected climb reads as backtracking. *(confirmed)*
- **Guidance is layered**: composition, lighting, movement and flow together; it is hard to test in an early blockout, so blockouts should already carry compositional elements. *(confirmed)*
- **Alternate routes need distance, isolation and justification.** Each route needs a clearly separate entrance and "something special" at the end, or players just take the obvious one. Tost said the game's generic route was too easy, so players rarely took the others. *(confirmed)*
- Removing the minimap from one area broke navigation; **some guidance is always needed**, so the question is how subtle it can be. *(confirmed)*

**Lesson for Hollow:** every side alley, rooftop route and underground passage needs a visible *entrance* that looks different from the main street and a *reward* at the end (a shop, a lore object, a view, a shortcut, a ghoul nest). An alley with nothing in it teaches players to stop exploring.

## Twelve design principles (the checklist)
Use these when you lay out or review any street in Hollow.

1. **Every street end is closed.** A sign, a building face, a gate or a bend. Test: stand at each end and look down the street; if you see sky or fog at eye level, fix it.
2. **Change the view every 30–60 studs of walking** (about 3–5 seconds at Roblox walk speed 16). Something new appears: a sign, a gap, an overhead, a turn, a light pool.
3. **Alternate compression and release.** Narrow, covered, dark → open, bright, wide. A plaza after an underpass feels twice as big.
4. **Bend, step or offset long streets.** No straight run longer than ~150 studs without a bend, a shift in the build line, a plaza or an overhead frame.
5. **Corners are special.** The video almost never shows a plain box corner: they are rounded (1:15:12, 4:16:20), chamfered with an entrance (0:56:32), cantilevered (6:32:40) or carry a corner sign. Corners are where two streets see a building, so they get the most design.
6. **Level changes everywhere.** Roads dip under buildings (0:56:20), ramp under overpasses (1:16:12), stairs climb beside roads to upper decks (4:19:20), raised plinths with steps (0:56:32). In Hollow every change of level is also a gameplay space for ghoul chases.
7. **Something crosses overhead** in most views: cables, lanterns, footbridges, skybridges, gantries, decks. It frames the view and gives scale ([[19 Video study - observed building patterns]] pattern 3).
8. **Ground carries graphics.** Hatch boxes, coloured lanes, crosswalk colours, paving changes for plazas and sidewalks (6:32:40, 9:45:00, 4:16:20).
9. **Light leads.** The far end of a street or tunnel is brighter than where you stand (6:34:40, 8:35:10). Lantern strings and light lines point the way. People walk toward light.
10. **Mix old and new, low and tall, on purpose.** Low pagoda-roofed shops in front of towers (1:14:02); old tenement facing a neon club (10:26:00). Contrast creates interest; sameness is boring.
11. **Leave gaps.** A vacant lot (1:14:24), a plaza, a set-back forecourt. A continuous wall with no gaps is the main source of repetition at street level.
12. **Reward every detour.** A side path needs a visible entrance, a reason to enter and a payoff.

## Why Hollow looks repetitive right now (diagnosis)
From the current screenshots (`01`, `15`, `24`, `25`):
- **Same height, same line, same width.** Neighbouring buildings share floor heights, cornice height and the street build line, so the skyline of each street is a flat line.
- **One block size.** The aerial shows a near-uniform grid of square blocks with similar footprints.
- **Flat roofs everywhere.** No crowns, no setbacks, no pitched or stepped tops. From above and at night, every building reads as the same box.
- **One sign format.** Blade signs repeat in identical rectangles at the same spacing on both sides.
- **Open-ended vistas.** The test street ends in sky with a gantry; the gantry is a good start, but nothing behind it closes the view.
- **No nodes.** No plazas or forecourts to break the street walls.

Fixes are in [[22 Building typology catalog for Hollow]], [[23 Anti-repetition rules]] and [[24 Hollow - street and path design brief]].

## Sources
- Lynch, K. *The Image of the City* (1960): [Wikipedia summary](https://en.wikipedia.org/wiki/The_Image_of_the_City)
- Cullen, G. *Concise Townscape*: [Routledge](https://www.routledge.com/Concise-Townscape/Cullen/p/book/9780750620185), [Wikipedia](https://en.wikipedia.com/wiki/Gordon_Cullen)
- CDPR *Answered* podcast ep. 30: [transcript](https://www.cdprojektred.com/en/blog/188/answered-podcast-episode-30-paths-and-possibilities-the-art-of-level-design-transcript-included)
- Miles Tost, GDC 2023: [GDC Vault](https://gdcvault.com/play/1029213/Level-Design-Summit-Benefits-of), [Gamepressure summary](https://www.gamepressure.com/newsroom/cyberpunk-2077-and-non-linearity-cd-projekt-red-explains-what-wen/z05308)
- Frames: [[20 Video study - pass 3 urban frame log]], [[18 Video study - frame log]]
