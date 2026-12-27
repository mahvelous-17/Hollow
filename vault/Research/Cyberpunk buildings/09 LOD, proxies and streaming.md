---
tags: [hollow, research, performance, lod, streaming, roblox]
---

# LOD, proxies and streaming

Back to [[00 Index]]

## What CDPR did (modding docs + rendering analysis)
- The world is cut into **streaming sectors** loaded around the player.
- Meshes have several LODs (LOD0 = full detail).
- **Proxy meshes**: very low-poly stand-ins with low-res PBR textures, used for distant buildings and the skyline. Without proxies, the distant skyline "can be very expensive for the GPU".
- **Auto-hide distance** per world node: small objects disappear with distance, and their shadows and occluders go with them.
- **Shadow meshes**: cheap separate meshes that cast shadows instead of the full mesh.
- Lighting/streaming budget: before path tracing, ~10 active shadow-casting lights was the budget (Knapik).

## Roblox equivalents
| CDPR | Roblox |
|---|---|
| Streaming sectors | **StreamingEnabled** (instance streaming). Defaults: `StreamingMinRadius` 64, `StreamingTargetRadius` 1024. |
| Proxy meshes for distance | **`Model.LevelOfDetail = SLIM`** (or Automatic) on building models: renders a lightweight imposter/composite when the model is streamed out. Only for static models. |
| Mesh LODs | `MeshPart.RenderFidelity = Automatic`: highest <250 studs, medium 250–500, lowest 500+. Roblox's newer **mesh streaming / improved LoDs** (opt-in 2026, rollout status changed in Sept 2026) generates LoDs in the cloud — check the current state of `Workspace.MeshStreamingAndImprovedLoDs` in Studio. |
| Auto-hide small objects | Put small dressing in models that stream out; turn **CastShadow off** on small props; optionally a client script that hides props past N studs. |
| Shadow meshes | No direct equivalent. Keep `CastShadow` on the main wall/slab pieces and turn it off on thin trims, small attachments and decal cards. (inferred) |
| Custom skyline proxy | For far-away districts the player can't reach, build **hand-made low-poly skyline blocks** (one mesh per block, one shared night-window trim with emissive mask). Mark them Persistent only if few. |

## Rules for Hollow (Roblox docs, confirmed)
- `ModelStreamingMode`: default/Improved for most; **Atomic** only when a script needs all children at once; **Persistent** sparingly (never streams out, uses memory).
- `StreamOutBehavior = Opportunistic`, `StreamingIntegrityMode = PauseOutsideLoadedArea` for big open worlds.
- **Split each building into a few smaller models** grouped by space (base/shop level, tower body, roof), not one giant model and not one model per block. Flatten deep hierarchies.
- **Test with StreamingTargetRadius = 64** to find scripts that break when things aren't loaded.
- Pre-stream mission destinations with `Player:RequestStreamAroundAsync()`.
- Avoid `Precise` RenderFidelity on many meshes.

## Budget mindset
Roblox perf docs: **draw calls matter more than triangles**. Instanced kit pieces (same MeshId + same SA) batch; unique meshes and decals don't. So: few unique meshes, many copies.

Related: [[15 Roblox budgets cheat sheet]], [[04 Modular kits and prefab buildings]]
