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

Aaron did not like the rocks and the burnt line the first version left with each M1, so **no M1 touches the road**, on the ground or in the air. Only Puncture (E) still tears it.

### Open cuts

Every M1 that lands leaves an open wound on the target: a slim curved red slash with a hot edge. They stack through the combo at different angles. The finisher (Guillotine, or Headfall in the air) sets all of them off 0.03 s apart, then eight slashes tear round the target in a fifth of a second, then one great vertical slash opens over it.

The first version drew these as straight neon needles. Aaron found it "a bit basic": plain lines beside a painted slash. Now **every piece uses the painted slash art** and tears apart the way the main slash does.

| Piece | What it is |
|---|---|
| Petal | one painted crescent that stands on its own. It swaps Cut_1 to Cut_4 as it tears. A mark is a petal that stays open; `lean` in `STYLE` is its angle |
| Tongue | a torn red splash thrown out of the hit. `spray` throws them one way, `ring` all round |
| Ember | sparks |
| Flare | red light on the street |
| Gash, scatter | torn road, hot iron and rubble. Puncture only |

- The painted pieces are in `ExecutionerFX.luau`; `CombatController/ExecutionerRuin.luau` has the light and Puncture's road. `RUIN` in `ExecutionerFX.luau` says what each move plays as it lands, hit or miss; `Pressure.contact` leaves the cuts. Damage, timing, hitboxes and cooldowns did not change.
- No uploaded assets. Caps for everybody together: 110 painted pieces, 40 ember emitters, 70 loose pieces, 64 slabs, 8 tears, 4 lamps. Nothing past 170 studs.
- `CombatController.crash` takes `noRocks`, set for Executioner: the target of its air finisher used to throw rocks when it hit the road. That edit is in Studio only, because the file holds other threads' unpublished work.
- Backup in Studio: `ServerStorage.Combat_before_ExecutionerRuin`.

Checked in a Studio play test (Dec 31): the ground combo by night and by day, a combo started with a jump, and Puncture. Average 60 fps, worst single frame 34 ms, nothing left on screen afterwards. Not checked: two real players, a phone.

![[executioner_marks_day.jpg]]
![[executioner_storm_day.jpg]]
![[executioner_marks_finisher_day.jpg]]
![[executioner_ruin_puncture_day.jpg]]
