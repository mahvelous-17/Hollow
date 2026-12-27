---
tags: [hollow, architecture, variation, kit, rules]
created: 2026-12-08
---

# Anti-repetition rules

Back to [[00 Index]] · types in [[22 Building typology catalog for Hollow]] · street layouts in [[24 Hollow - street and path design brief]]

The goal is not "make everything different", which reads as noise. It's **rhythm with breaks**: similar things grouped, then interrupted on purpose. CDPR's art direction calls this the rule of contrast ([[02 Art direction and city readability]]), and the frames show it at every scale ([[20 Video study - pass 3 urban frame log]]).

Repetition is noticed at **three scales**, and each needs its own rules.

## Scale 1: the skyline (seen from roofs and far away)
Players notice repeated silhouettes first. This is where Hollow fails most today (`01-aerial-night`, `24_rooftops_night`).

1. **Height variation.** Neighbouring buildings differ by **at least 2 floors (24 studs)** or are the same type and deliberately matched as a pair. Avoid three neighbours in a row within one floor of each other.
2. **Height distribution per block.** Roughly 30% low (1–3 floors), 45% mid (4–8), 20% tall (9–15), 5% tower. Tall ones go on **corners and at street ends**, low ones mid-block.
3. **Roof shape mix.** In any view, at least three roof types: flat with parapet, stepped setback, pitched or tile, plus a crown on any tower. No more than 2 flat-topped buildings in a row without a roof object (tank, billboard, plant room, antenna).
4. **Crown uniqueness.** Every building of 9+ floors gets a crown no other building within 300 studs shares.
5. **One landmark silhouette per ward**, visible from most streets in the ward, and different from other wards' landmarks.

## Scale 2: the street wall (seen walking down a street)
6. **Build line.** Not every building sits on the sidewalk line. Per block: about 70% on the line, 20% set back 4–8 studs (with a forecourt, steps or parking), 10% a gap (lot, shrine, car park).
7. **Frontage width.** Mix narrow (1–2 bays), medium (3–4) and wide (5–8) frontages. Never 4 equal widths in a row.
8. **Same-type spacing.** The same type + same body module may not appear twice within **3 buildings** on the same side of a street, or directly opposite.
9. **Corner treatment.** Every corner building gets one of: chamfer with entrance, rounded balcony stack, cantilevered upper floors, a corner sign tower, or a plaza cut. Never a plain box corner on a main street.
10. **Side walls are facades.** When a neighbour is 2+ floors lower, the exposed side wall gets an ad, mural, fire escape, pipes or windows. Blank side walls with nothing on them are the most common "toy town" tell.
11. **Material families.** A street uses 3–5 materials from the ward palette; neighbours never share both material and colour. Repeated material is fine if the colour, age or grime level changes.
12. **Age mix.** Each block includes at least one old (T2/T7) and one newer (T3/T5) building. Old against new reads as a real city that grew over time (1:14:02, 10:26:00).

## Scale 3: details (seen up close)
13. **Window states.** Use the window atlas with weighted random states (see [[11 Windows and fake interiors]]); no identical state in neighbouring windows; leave 2–4 windows per facade "personalised" (plants, a flag, a boarded window).
14. **Signs.** At least 4 sign formats in any street view: blade, fascia box, rooftop frame, lightbox, neon on board, hanging lantern, A-frame, banner. The current test street uses one format (blade) on both sides.
15. **Attachments.** AC units, pipes, laundry, satellite dishes and plants are separate instances with random offset, rotation (in 90° steps) and presence (about 60%).
16. **Plinth uniqueness.** No two ground floors in a row share a shop type. Shop types alternate open, shuttered and lit-interior states ([[19 Video study - observed building patterns]] pattern 6).
17. **Grime is local.** Stains under specific sources (AC, sills, pipes), not an even overlay; vary amount per building age.

## Rhythm: how to repeat well
Repetition isn't bad by itself. Architects use it on purpose:
- **A-B-A-B with a C break:** groups of 3–5 similar elements, then a break (gap, tall building, plaza, overhead).
- **Repetition along the path, not across it:** a row of lanterns or gantries leading somewhere (6:47:20) is good; a row of identical buildings beside you is bad.
- **Danchi exception:** T4 slabs are meant to repeat, so make them a deliberate set with a contrast element (a tree, a playground, a lit stairwell).

## A placement helper (Luau sketch)
For streets placed by script, a seeded picker that refuses repeats within a window. *(inferred: sketch only, test in Studio)*

```lua
-- Picks a variant id for each slot, never repeating one used in the last `window` slots.
local function pickVariants(variantIds: {string}, slotCount: number, window: number, seed: number): {string}
	local rng = Random.new(seed)
	local result: {string} = {}
	for i = 1, slotCount do
		local choice: string
		local tries = 0
		repeat
			choice = variantIds[rng:NextInteger(1, #variantIds)]
			local clash = false
			for j = math.max(1, i - window), i - 1 do
				if result[j] == choice then clash = true break end
			end
			tries += 1
		until not clash or tries > 20
		result[i] = choice
	end
	return result
end
```
Use it for plinths, crowns and attachments separately, with window 3 for bodies and 2 for plinths. Hand-place corners and landmarks.

## Review checklist (screenshot test)
Take four screenshots per street: both ends at eye level, one mid-street, one from a roof.
- [ ] Do I see sky or fog at the end of the street at eye level? (should be no)
- [ ] Are three neighbouring rooflines within one floor of each other? (should be no)
- [ ] Is the same building module visible twice in one shot at a similar size? (should be no)
- [ ] Are there at least 3 roof types, 4 sign formats and 1 overhead element in view?
- [ ] Does each corner in view have a special treatment?
- [ ] Is there a gap, setback or plaza in every block?
