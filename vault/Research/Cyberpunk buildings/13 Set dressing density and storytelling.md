---
tags: [hollow, research, set-dressing, storytelling]
---

# Set dressing density and storytelling

Back to [[00 Index]]

## What CDPR did (confirmed)
- Streets decorated **by hand** from a prop toolbox: sofas, parking spaces, vents, graffiti, grass, puddles.
- **"Who lives here?"** asked for every block. Example: a chair by vending machines and food wrappers on a pallet table → someone made a living space here. Writers later found these spots and added loot and notes.
- **Microstories** justify decoration: broken glass, an unfinished painting, a half-taken-apart vehicle.
- **Gameplay-aware placement**: a badly placed dumpster can block NPC paths.
- **Broad / mid / high frequency** detail, avoid recognizable repetition, leave breathing room.
- **Phantom Liberty**: sand and overgrowth heavier in abandoned areas, lighter where traffic keeps roads clear → dressing density follows the fiction.
- **Everyday props communicate scale** (paper, bottles, benches).
- In-engine tool warned when an area had too many objects.

## Hollow version
### Prop list that sells "Tokyo" (all generic, original models)
Utility poles with transformer cans and drooping cables · vending machine clusters (2–4, lit) · bicycle rows and bike racks · traffic cones / barrier fences · potted plants by doorways · stand signs (A-frame) · plastic crates of bottles behind izakaya · gas meters, pipes, AC condensers · gutter grates · rooftop water tanks · laundry poles on balconies · garbage net + bags at collection points · convenience store bins · manholes with ward emblem (original design).

### Density per zone (inferred)
| Zone | Density | Notes |
|---|---|---|
| Main shopping street / crossing | High, but readable | Players path through; keep a clear walking lane. |
| Yokochō alleys | Very high | Lanterns, stools, crates, cables overhead. Tight. |
| Residential lanes | Medium-low | Plants, bikes, mailboxes, quiet. Contrast with neon streets. |
| Under viaducts / back lots | Medium, grimy | Graffiti, abandoned items, ghoul storytelling. |
| Rooftops | Low-medium | Tanks, AC, antennas: traversal obstacles for ghoul movement. |

### Ghoul storytelling (Hollow-specific ideas)
- Hollow-faction territory marks on back-alley walls (original symbols).
- Notices from Hollow's own ghoul-hunter agency on poles: "curfew", "missing person" posters.
- Ghoul feeding-ground alleys: police tape remnants, scrubbed stains (decal), flickering light.
- Abandoned floors in buildings: boarded windows, no sign, dark — rooftop entrances for ghouls.

### Performance guardrails
- Same prop = same MeshId + SA (instancing). 10 vending machine variants via **TintMask + different front decal card**, not 10 unique meshes.
- `CastShadow` off on props smaller than ~2 studs.
- Turn off `CanCollide`/`CanQuery`/`CanTouch` on decorative props the player can't stand on.

Related: [[07 Decals and grime layering]], [[02 Art direction and city readability]]
