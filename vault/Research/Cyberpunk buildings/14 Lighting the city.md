---
tags: [hollow, research, lighting, roblox]
---

# Lighting the city

Back to [[00 Index]]

## What CDPR did (confirmed)
- Goal: a **"living, digital film set"** with cinematic, physically accurate lights, a **fully dynamic 24-hour cycle** and living weather; an **unusually high density of light sources** (GDC 2022 abstract, Knapik / Yablonsky / Poo).
- Lighting starts **in grey-block** to set the mood; the same artists who dress a space also light it, so they can move geometry to suit the light.
- Lighting driven by **district color scheme, architecture, inhabitants, mood**, plus film/photo references.
- **Light and shadow guide the player**; playtests found where NPCs/enemies walk so those areas stay readable without flattening contrast.
- **Grates and bars cast shadows** → keep decoration simple where shadows are strong.
- **Coordinate light spill** between neighboring areas in dense districts; lights got an optimization pass.
- Before path tracing: **~10 active shadow-casting lights** budget; probes for GI were "the hardest part" (Knapik).
- Everything must work in day, night, rain.

## Roblox translation
### Global setup (Roblox docs)
- `Lighting.LightingStyle = Realistic` (the newer unified lighting; `Soft` is the flat retro look). `ShadowSoftness` only applies in Realistic.
- `PrioritizeLightingQuality` — choose lighting quality over view distance when quality drops (good for a night city).
- `EnvironmentDiffuseScale` / `EnvironmentSpecularScale` near 1 so PBR metal and wet ground pick up the sky.
- `Atmosphere` with some Density/Haze for depth layering of the skyline (distant buildings fade into colored haze = free depth).
- `Bloom` modest (Intensity ~0.5–1, Threshold high) so neon/emissives glow but walls don't.
- `ColorCorrection`: slight contrast, slight teal-shadow/warm-highlight split is classic night-city grading. Don't overdo saturation; let signs carry color.
- Shadows on local lights are disabled below graphics quality 4 (Roblox docs), so the scene must still read without them.

### Light budget (inferred from Roblox perf docs)
- Prefer **few, purposeful lights**: street lamps (SpotLight down, warm or cool by ward), a SurfaceLight per hero sign, shop interior SurfaceLights spilling onto the sidewalk.
- `Shadows = false` on almost all local lights; enable on 1–3 hero lights per street (e.g. a lamp under a grate).
- Limit Range; disable lights far from the player with a client script (room-by-room / block-by-block).
- Sign **emissives don't light the world**; fake spill with SurfaceLights only where the player walks.

### Night composition rules (inferred)
1. **Value structure first**: buildings dark, street level bright, sky slightly lighter than building silhouettes so the skyline reads. Hollow's current night sky is darker than the buildings' tops → silhouettes vanish. Lift the sky/haze slightly.
2. **Pools of light** on the ground under lamps and shop fronts; darkness between pools gives rhythm.
3. **Color temperature contrast**: warm shop interiors vs cool street lamps vs saturated signs.
4. **Wet ground** (MaterialVariant with low roughness) doubles every sign as a reflection — the cheapest "Night City" upgrade there is. Works best with rain weather state.
5. **Light the facade tops** a little (rooftop billboard floodlights, aircraft warning red lights) so tall buildings don't become black voids.

### Seen in the gameplay video
From [[18 Video study - frame log]]: the night sky is **never black** (hazy blue-grey or orange); **fog makes clear depth layers** and hides the distant city; each district has its **own light color** (sodium orange, cyan, pink); buildings are **outlined with lines of light**; shop interiors spill colored light onto the sidewalk. Details and Roblox steps are in patterns 5, 6, 10 and 12 of [[19 Video study - observed building patterns]].

### Day
Daylight shows every flaw in modeling and texture (Hollow 12_textures_daylight). Trims, bevels and real window depth matter most in day; signs matter most at night. Test both.

Related: [[12 Signage, neon and emissives]], [[11 Windows and fake interiors]]
