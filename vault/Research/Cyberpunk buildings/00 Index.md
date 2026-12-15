---
tags: [hollow, research, environment-art, cyberpunk-2077, roblox]
created: 2026-12-08
---

# Cyberpunk 2077 building techniques → Hollow (Roblox)

Research vault on **how CD Projekt Red built Night City's buildings**, translated into what Hollow can actually do in **Roblox Studio + Blender**.

> [!warning] Techniques only
> Everything here is about *methods* (kits, trims, layering, lighting logic). Hollow stays an original Tokyo design. Do not copy Cyberpunk 2077 art, logos, signage text, building silhouettes, district names or assets. Where CDPR used a named style system, Hollow should invent its own (see [[02 Art direction and city readability]]).

## Start here
- [[24 Hollow - street and path design brief]] — how to lay out streets so exploring feels good (pass 3).
- [[25 Tokyo sign kit - how Hollow's signs are built]] — real Tokyo sign types, how the kit builds them, and the SurfaceGui budget rule.
- [[17 Hollow - prioritized building changes]] — the short action list, based on the current screenshots.
- [[15 Roblox budgets cheat sheet]] — numbers you'll need while modeling.

## How CDPR did it (with Roblox translations in each note)
1. [[02 Art direction and city readability]] — four-style system, district colors, landmarks, verticality, "rule of contrast", visual noise rules
2. [[03 Production pipeline - blockout to final]] — the 6-phase location workflow
3. [[04 Modular kits and prefab buildings]] — hand-placed modular buildings, archetypes, kitbashing, spline tools
4. [[05 Layered materials - the multilayer system]] — CDPR's "supershader" and how to fake it on Roblox
5. [[06 Trim sheets and tiling materials]] — the main texture strategy for Roblox buildings
6. [[07 Decals and grime layering]]
7. [[08 Vertex paint and per-instance variation]]
8. [[09 LOD, proxies and streaming]]
9. [[10 Facade anatomy and depth layering]]
10. [[11 Windows and fake interiors]]
11. [[12 Signage, neon and emissives]]
12. [[13 Set dressing density and storytelling]]
13. [[14 Lighting the city]]

## What the shipped game shows (gameplay video study)
14. [[18 Video study - frame log]] — ~45 timestamped frames from a 17.6 h no-commentary playthrough (day, night, rain, rooftops, under viaducts)
15. [[19 Video study - observed building patterns]] — 12 repeating patterns (window-bay states, bolted-on layers, things crossing the street, lines of light, ground-plane color, finished rooftops, haze…) with Roblox steps

## Architecture and street design (pass 3)
16. [[20 Video study - pass 3 urban frame log]] — ~40 more verified frames focused on streets, corners, plazas, level changes, gateways and district edges
17. [[21 Urban design - why paths feel good]] — Lynch's five elements, Cullen's serial vision, CDPR level-design statements, 12 principles, and why Hollow looks repetitive
18. [[22 Building typology catalog for Hollow]] — 12 Tokyo building types with plinth/body/crown rules and a mix per ward
19. [[23 Anti-repetition rules]] — numeric rules at skyline, street-wall and detail scale, a Luau picker, and a screenshot test
20. [[24 Hollow - street and path design brief]] — seven path types with sections, superblock layout, a 600-stud sample walk, plazas, ward transitions, vertical network, and fixes for the current test street

## Reference
- [[15 Roblox budgets cheat sheet]]
- [[16 Blender to Roblox workflow]]
- [[01 Sources]]

## Confidence legend used in these notes
- **(confirmed)** stated by CDPR staff or official Roblox docs, linked in [[01 Sources]]
- **(modding docs)** from the community REDmodding wiki, which documents shipped game files
- **(inferred)** my reading or standard industry practice; test before relying on it
- **(observed)** seen in gameplay frames ([[18 Video study - frame log]]): shows *what* the shipped game does, not *how* CDPR made it
