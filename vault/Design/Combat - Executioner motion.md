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
