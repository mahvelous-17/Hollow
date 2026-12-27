---
tags: [hollow, research, sources]
---

# Sources

## Gameplay footage (visual analysis)
- MKIceAndFire, "CYBERPUNK 2077 Gameplay Walkthrough FULL GAME [4K 60FPS PC ULTRA] - No Commentary" (17 h 39 m). No commentary; analyzed frame by frame in [[18 Video study - frame log]]. https://www.youtube.com/watch?v=-dCEr1a3qz4

Back to [[00 Index]]

## CD Projekt Red staff (primary)
- **80.lv — "How Night City was built almost entirely by hand"** (Kacper Niepokólczycki, lead environment artist; Jakub Knapik, art director). Hand placement, failed procedural tests, road spline tool, texel density 2× Witcher 3, decals for texel density, rule of contrast, visual-noise guidelines, path-traced lighting. https://80.lv/articles/interview-how-cyberpunk-2077-s-night-city-was-built-almost-entirely-by-hand
- **BeyondGames — GDC 2022 "Building Night City" recap** (Niepokólczycki). Blockout first, art bible styles, district color coding, Kabuki on a slope, landmarks as compass, "town within a town", Road/Cable/Foliage/Terrain tools, prefab parts varied with textures/decals/graffiti. https://www.beyondgames.biz/21023/gdc-2022-building-cyberpunk-2097-night-city/
- **GamersGlobal — "Making of Night City" (German, GDC 2022 recap)**. Buildings assembled from modular parts like survival-game base building; archetype buildings placed then customized; grid patterns in concept art; "Who lives here?"; in-engine object-count warning tool; lighting added at grey-block stage. https://www.gamersglobal.de/report/cyberpunk-2077-making-of-night-city?page=0%2C1
- **Domus — "Night City: how the megacity was built"** (Niepokólczycki). Four styles described; references L.A., Detroit, Tokyo, Hong Kong; concept → 3D env artists → level art team assembly. https://domusweb.it/en/architecture/gallery/2020/12/21/night-city-how-the-cyberpunk-2077s-megalopolis-was-built.html
- **RPGSite — interview with Marthe Jonkers (senior concept artist)**. Urban planner on the team; grey boxes painted over; architecture reads as era; gang graffiti; district transitions. https://www.rpgsite.net/interview/8896-cyberpunk-2077-interview-exploring-the-environment-with-senior-concept-artist-marthe-jonkers
- **Adobe Substance magazine — "Cyberpunk 2077: A World Full of Substance"** (Krzysztof Krzyścin; Mark Foreman; Marcin Klicki). Multilayer runtime blending, material library in Substance Designer, microblends, overrides, sparse masks, Painter plugin. https://www.adobe.com/products/substance3d/magazine/cyberpunk-2077-a-world-full-of-substance.html
- **GDC Vault — "Cyberpunk 2077: Bringing Light to Night City"** (Knapik, Yablonsky, Poo). "Living digital film set", fully dynamic 24h cycle. Abstract only is free. https://www.gdcvault.com/play/1027959/Advanced-Graphics-Summit-Cyberpunk-2077
- **Feed4Gamers/Sector.sk interview with Niepokólczycki**. New first-person metrics, "put your face into everything", rooftops artist-driven first. https://feed4gamers.com/game-news/273974/cyberpunk-2077-interview-kacper-niepokolczycki-on-how-cdpr-built-night-city-and-how-the-game-s-release-caused-huge-changes-in-the-company.htm
- **80.lv — Blocktober: behind the scenes of a Cyberpunk 2077 quest** (Andrzej Giełzak et al.). https://80.lv/articles/blocktober-behind-the-scenes-look-at-cyberpunk-2077-s-quest

## Outsourced partners who worked on Night City
- **80.lv — "Making locations for Cyberpunk 2077"** (Mauro Frau, Treehouse Ninjas, ~130 locations). 6-phase pipeline, four styles' shape/material/detail-density rules, primary/secondary/tertiary POVs. https://80.lv/articles/making-locations-for-cyberpunk-2077
- **80.lv — "Creating lighting and environments for Cyberpunk 2077"** (Bojan Tomic, Jack Hunter, Levi Gajdos, Szabolcs Matefy). Kitbashing prefabs, microstories, broad/mid/high frequency, breathing room, grates casting shadows, light spill coordination. https://80.lv/articles/creating-lighting-and-environments-for-cyberpunk-2077/
- **80.lv — Megascans in Cyberpunk 2077**. https://80.lv/articles/creating-cyberpunk-2077-world-with-megascans-assets

## Shipped-game file documentation (community)
- REDmodding wiki — Multilayered shader (up to 20 layers; mlmask/mlsetup/mltemplate). https://wiki.redmodding.org/cyberpunk-2077-modding/for-mod-creators-theory/materials/multilayered
- REDmodding — Decal materials list. https://wiki.redmodding.org/cyberpunk-2077-modding/for-mod-creators-theory/materials/decal-materials
- REDmodding — Materials cheat sheet (signages.mt, neon_tubes.mt, parallaxscreen.mt, hologram). https://wiki.redmodding.org/cyberpunk-2077-modding/for-mod-creators-theory/references-lists-and-overviews/cheat-sheet-materials
- REDmodding — LOD and proxy meshes. https://wiki.redmodding.org/cyberpunk-2077-modding/for-mod-creators-theory/files-and-what-they-do/level-of-detail-lod
- REDmodding — Environment LOD / auto-hide distance. https://wiki.redmodding.org/cyberpunk-2077-modding/for-mod-creators-theory/files-and-what-they-do/file-formats/the-whole-world-.streamingsector/environment-level-of-detail
- Rendering analysis of Cyberpunk 2077 (frame capture breakdown). https://zhangdoa.com/rendering-analysis-cyberpunk-2077/

## Roblox official docs
- Surface appearance. https://create.roblox.com/docs/art/modeling/surface-appearance
- SurfaceAppearance API (Emissive*, Color, AlphaMode). https://create.roblox.com/docs/reference/engine/classes/SurfaceAppearance
- Texture specifications (SA max 1024; sizes per stud). https://create.roblox.com/docs/art/modeling/texture-specifications
- Mesh specifications (20k tris). https://create.roblox.com/docs/art/modeling/specifications
- Materials / MaterialVariant. https://create.roblox.com/docs/parts/materials
- Textures and decals. https://create.roblox.com/docs/parts/textures-decals
- Meshes in Studio (RenderFidelity distances). https://create.roblox.com/docs/building-and-visuals/studio-modeling/meshes-in-studio
- Improve performance (draw calls, instancing, texture memory, lights). https://create.roblox.com/docs/performance-optimization/improve
- Streaming techniques (ModelStreamingMode, LevelOfDetail SLIM). https://create.roblox.com/docs/workspace/streaming/techniques
- Lighting properties (LightingStyle, PrioritizeLightingQuality). https://create.roblox.com/docs/environment/lighting
- Beyond the Dark — building architecture (16-stud grid, 90% trim sheets, packages). https://create.roblox.com/docs/resources/beyond-the-dark/building-architecture
- Mystery of Duvall Drive — materialize the world (3-tier material system, tint masks, texture downsizing). https://create.roblox.com/docs/resources/the-mystery-of-duvall-drive/materialize-the-world
- Environmental art curriculum — develop polished assets (5-stud kit, pivots, trim sheets). https://create.roblox.com/docs/en-us/tutorials/curriculums/environmental-art/develop-polished-assets
- DevForum — Emissive masks live (Feb 12 2026). https://devforum.roblox.com/t/emissive-masks-are-now-live-for-published-experiences/4357705
- DevForum — Interior mapping with SurfaceGuis. https://devforum.roblox.com/t/interior-mapping-fake-3d-interiors-with-a-flat-image/2441916
- DevForum — Parallax window interiors feature request. https://devforum.roblox.com/t/parallax-based-window-interiors/4952253
- DevForum — SurfaceAppearance ignores vertex colors (staff reply 2021). https://devforum.roblox.com/t/surfaceappearence-colormap-does-not-respect-baked-vertex-colors/985602
- Mesh streaming / improved LoDs status (third-party summary, check in Studio). https://zehn-studio26.com/news/mesh-streaming-improved-lods-default/

## General industry technique
- Beyond Extent — Balancing modularity and uniqueness. https://www.beyondextent.com/articles/balancing-modularity-and-uniqueness-in-environment-art
- Trim textures in Blender (Follow Active Quads workflow). https://devforum.roblox.com/t/3171223
- 80.lv — Cyberpunk environment production techniques (Sergei Panin, not CDPR). https://80.lv/articles/cyberpunk-environment-production-techniques

## Not reachable during research
- ArtStation portfolios of CDPR artists (e.g. Mark Foreman "Megabuilding Appearances", Maciej Caputa "Neokitsch Architecture Set", Krzysztof Olborski "Megabuilding") blocked automated reading. Worth browsing by hand for visual reference of how one mesh gets many material "appearances".
- GDC Vault full videos (paywalled).

## Added in pass 3 (urban design)
- CDPR, *Answered* podcast ep. 30 "Paths and Possibilities" (level design): https://www.cdprojektred.com/en/blog/188/answered-podcast-episode-30-paths-and-possibilities-the-art-of-level-design-transcript-included
- Miles Tost (CDPR), GDC 2023 "Benefits of Missing Out: What Cyberpunk 2077 Taught Us About Non-Linear Level Design": https://gdcvault.com/play/1029213/Level-Design-Summit-Benefits-of — summary: https://www.gamepressure.com/newsroom/cyberpunk-2077-and-non-linearity-cd-projekt-red-explains-what-wen/z05308
- Kevin Lynch, *The Image of the City* (1960): https://en.wikipedia.org/wiki/The_Image_of_the_City
- Gordon Cullen, *Concise Townscape*: https://www.routledge.com/Concise-Townscape/Cullen/p/book/9780750620185
