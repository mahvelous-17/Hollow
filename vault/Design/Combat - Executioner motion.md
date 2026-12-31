# Executioner: motion and effect timing

Goal: feel as smooth as Myriad. Hit times, damage, stun, hitboxes and cooldowns did not change.

## What was wrong (recorded live, frame by frame)

| | Before | Now |
|---|---|---|
| Hit effect after the stinger lands (Flense) | about 75 ms, after the server's answer (longer with real ping) | the same frame |
| Slash during a hit-stop | kept running while the tail stood still | holds with the tail |
| Between two clicks | the tail turned back toward rest, then out again | goes straight from one blow into the next |
| Way home | 0.14 s, all at once | about 0.6 s, root first, over the shoulder |
| Slash still there after a sweep | about 0.5 s after the hit | about 0.3 s |
| Body | own older curve, plain stance | PoseFlow (hangs, snaps, settles) and a living stance |

## How it works now

- `ExecutionerTail`: a strike starts from where the point is, the middle of the tail runs ahead of the stinger (`WHIP`), it carries on to `settleAt`, and `bringHome` returns it root first. The raised tail trails when the body turns.
- `ExecutionerFX`: takes its clock and path from the tail (`src.time`, `src.plan`).
- `ExecutionerTail.hit` is called from `CombatController.impactAt`, so the local player's hit is drawn when predicted.
- `ExecutionerStance` replaces the fixed `Loom` stance in `Poses`.

The old scripts are in Studio under `ServerStorage.Combat_before_ExecutionerSmooth`.

## Not in this commit

`Poses` and `CombatController` also carry other unpublished work, so only their Studio copies have the wiring:

- `Poses`: requires `ExecutionerStance`; `Loom` moves from `STANCES` to `LIVING`; `UNDER[ExecutionerStance] = 0.3`; `Hookrise` and `Headfall` in `ALONE`.
- `CombatController`: in `impactAt`, `formOf(attacker) == "Executioner"` calls `ExecutionerTail.hit(attacker, victim, pos, aim, move.id)`; the `Puncture` / `pierced` branch in `onHit` is gone.

![[executioner_smooth_flense.jpg]]
Flense at 0.10, 0.17, 0.22 and 0.30 s, as stills side by side (taken before the slashes were shortened).

## What its blows do to the world (Dec 31)

Aaron: its effects did not feel as flashy as Myriad's. The difference was not the slash. Myriad breaks the road, throws solid pieces and lights the street; Executioner only had flat streaks that were gone in 0.3 s.

Its own language is **iron out of the forge**: white at the edge, then orange, then red, then black. It is not crystal and not liquid; those stay Myriad's.

| Piece | What it is |
|---|---|
| Ray | a needle of hot light, flung out and burnt up from behind |
| Gash | the road torn open: a molten tear, burnt lips, slabs of that same road heaved up on both sides, which sink back |
| Scatter | hot iron chips and rubble that bounce, lie on the road and cool |
| Flare | red light on the street |

| Move | As it lands, hit or miss |
|---|---|
| Flense, Reave | a tear along the arc of the sweep, needles thrown off the end of it |
| Impale | a tear straight ahead, one ring of barbs round the stinger |
| Puncture | a 22-stud tear, three rings bursting open one after another along the line |
| Guillotine, Headfall | the road splits three ways, with light standing out of the tears; big rubble |
| Hookrise | a short tear, everything goes up |

Every hit also throws needles and hot iron out through the target, the way the blow went.

- `CombatController/ExecutionerRuin.luau` draws the pieces. The table `RUIN` in `ExecutionerFX.luau` says which move plays what. Damage, timing, hitboxes and cooldowns did not change.
- No uploaded assets: needles are stretched spheres, and slabs take the color and material of the road under them (under a painted line, of the asphalt below it).
- Caps for everybody together: 110 rays, 70 loose pieces, 64 slabs, 8 tears, 4 lamps. Nothing past 170 studs.
- Backup in Studio: `ServerStorage.Combat_before_ExecutionerRuin`.

Checked in a Studio play test: the M1 combo by day and night, Puncture by day, the air combo by night, and 8 s of swinging at nothing by night (60 fps, worst frame 18 ms, everything put back afterwards). While test frames were being copied the worst frame was 35 ms. Not checked: two real players, a phone, block and parry.

![[executioner_ruin_guillotine_day.jpg]]
![[executioner_ruin_headfall_night.jpg]]
![[executioner_ruin_puncture_day.jpg]]
