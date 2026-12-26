# Combat: Marrow Lash (ability 1 of 3)

Hollow's first ghoul ability, built as the quality bar for the other two. Original design: two bone-and-sinew tendrils break out of the shoulder blades. No Tokyo Ghoul names, shapes or colours (no kagune types, no rinkaku look-alike), just "marrow".

## Kit
| Input | Move | What it does |
| --- | --- | --- |
| M1 / R2 / touch (tap or hold) | Lash 1, 2 | single tendril sweeps, right then left. 7 dmg, short stun, small push |
| | Lash 3 | both tendrils cross-slash. 9 dmg |
| | Lash 4 | overhead slam finisher. 14 dmg, launches and knocks down, ground shockwave + debris. 0.85 s reset after |
| E / Y / touch | Skewer | both tendrils thrust 20 studs in a line and drag the first body back to 5 studs in front of you. 11 dmg, 1 s stun, 6 s cooldown. Gap closer and combo starter |

A full chain is 37 damage. The test office worker has 120 HP: about two chains plus a Skewer.

## How it works
- **Server-authoritative.** The client only sends `Combat.Attack(kind, aimDir)`. The server checks rate (8/s), type, alive, stun, dodge, busy window, combo order and cooldown, picks Lash 1-4 by its own clock, and at the hit frame runs the box query from its own copy of the attacker's position. Walls block hits (line-of-sight ray). I-frames from the dodge and ForceFields skip the hit.
- **Responsive.** The attacker's client plays the pose, tendrils, whoosh and even the impact on the frame of the press, using the same shared `Hitbox.query` (prediction). The server's `Combat.Hit` is what deals damage; if it finds a hit the client missed, the client plays it late.
- **Feel.** (Newer numbers: [[Combat feel]].) 0.25 s input buffer, hold M1 to chain, soft aim assist (55° cone, 15 studs), step-in lunge, hitstop on both bodies (70-130 ms), camera shake and FOV kick scaled by weight, white-to-crimson hit flash, damage numbers, a slim target health bar.
- **Animation.** Procedural pose layer (`Combat/Poses`) on top of the walk/idle, so no animation uploads are needed and hitstop is exact. Swap to AnimationTracks later in one place.
- **Tendrils.** 13 segments per tendril on a Bezier from the shoulder blade, tip following Catmull-Rom paths in `MarrowLash` data. Anchored, non-colliding, non-queryable, moved with BulkMoveTo. Crimson outline Highlight so it reads at night and by day. Retract after 6 s without attacking.

## Files
- `src/shared/Combat/` -> `ReplicatedStorage.Hollow.Combat`: `MarrowLash` (Marrow tuning), `MyriadMoves` (Myriad tuning), `Kits` (input to move, per form), `Hitbox`, `Poses`, `Deps`
- `src/server/Services/CombatService/` (+ `NpcTarget`)
- `src/client/Controllers/CombatController/` (+ `Tendrils`, `Myriad`, `Fx`, `Hud`)

## Hooks for other systems
- `CombatService.onHit(function(info) end)`: attacker, attackerPlayer, victim, victimPlayer, move, damage, killed. Use for morality, suspicion, hunt goals.
- `CombatService.performMove(model, "Lash" | "Skewer" | "Guard", aimDir)`: drive an NPC (the Butcher) with the same moves.
- `CombatService.stun(model, seconds)`, `CombatService.push(model, velocity, seconds, knockdown)`.
- Character attributes set by the server: `Attacking`, `StunnedUntil`, `MarrowOut`.
- Hunt targets: any Model with Humanoid + HumanoidRootPart can be hit. `NpcTarget` spawns office workers on parts tagged `HollowHuntTargetSpawn` (or named `HuntTargetSpawn` in `Workspace.HollowCombatTest`). They wander, flee from whoever hurt them, stagger, ragdoll on death and respawn.

## Sounds
Creator Store public audio (mostly Pro Sound Effects): whooshes 9120972321 / 9120972444 / 9120972323, body hit 71854224710325, flesh 9114484243 / 9114484128, slam boom 9125484367, emerge crunch 9113660936.

## Next
- Real animation assets once the rig and look are final.
- Blocking / parry and a counter window so PvP has a defensive answer besides the dodge.
- Abilities 2 and 3 reuse `CombatService` and `Hitbox` and only add a data module + renderer.

## Screenshots
Skewer connecting: tendrils at full reach, the office worker flashing crimson with the cut streak, Skewer on its 6 s cooldown in the HUD.
![[combat_marrow_lash_skewer_hit.jpg]]

Right after the Lash 4 slam: road debris from the shockwave, all four combo pips lit, tendrils back at rest rising over the shoulders.
![[combat_marrow_lash_finisher_debris.jpg]]

Slam wind-up (edit-mode probe, both tendrils raised).
![[combat_marrow_lash_slam_windup.jpg]]

## Kagune v3: "Living Tendril" design (Dec 17)

A friend's design pass added a reference model (`Workspace.Scene["HOLLOW Living Tendril v3_Node"]`) and a darker, matte palette. The runtime tendrils now follow that design:

- **Shape:** a wide, flattened, flared root at the shoulder blade splits into three strands that braid around the spine, rejoin at a narrow neck, and end in a broad black crescent hook (separate glossy mesh).
- **Motion:** verlet spring chain (stiff root, loose middle, firm tip on strikes). The braid spins faster the faster the tendril moves, the hook uncurls on the wind-up and snaps shut after the hit, the root breathes, and growing is staged (root, then braid, then hook). Frames are parallel-transported from a torso-locked root frame, so nothing flips or pops.
- **Palette:** dark sinew (93,18,24)→(46,8,13), near-black chitin hook (28,22,21), muted wisps and trail.
- **Needs** the experience's *Allow Mesh / Image APIs* setting (Game Settings → Security). Without it, a dark cylinder approximation of the same shape is used.

Reference model vs in-game (edit-mode preview):

![[kagune_v3_reference_model.jpg]]
![[kagune_v3_ingame_back.jpg]]
![[kagune_v3_ingame_side.jpg]]

## Organic root pass (Dec 17)

Feedback: the big roots read as blocky or cylindrical. Changes in `Tendrils.luau`:

- **Denser tubes:** root 18 rings × 22 sides, strands 22 × 10, neck 8 × 14.
- **Muscle surface:** each ring now carries an asymmetric belly (`lump`, a 2-lobe bulge that drifts along the length and breathes over time) and fine fibre grooves (`fib`, an 11-lobe ripple that twists with the root). This breaks the perfect circle cross-section.
- **Organic taper:** the root swells into a belly just above the back, then tapers smoothly (not linearly) into the braid. It is flatter near the back (1.28 : 1) and rounds out higher up.
- **Fallback renderer** (used while *Allow Mesh / Image APIs* is off): cylinders replaced by overlapping, stretched, matte ellipsoids (12/13/4/12 segments for root/strand/neck/hook). No flat caps or hard edges.

Full mesh look (edit-mode preview), then the fallback seen in play today:

![[kagune_roots_mesh.jpg]]
![[kagune_roots_fallback_back.jpg]]
![[kagune_roots_fallback_side.jpg]]

To get the full mesh look in play, turn on Experience Settings → Security → Allow Mesh / Image APIs.

## Realism pass (Dec 18)

Feedback: "Looking better. Continue working on realism." Changes:

- **Cavity shading:** flesh tubes carry per-vertex colours. Grooves between muscle bellies and fibres go dark, swollen crests stay lit. The root is blood-dark where it leaves the body and the neck darkens into the hook socket.
- **Wet sheen:** TexGen now also builds `muscleR`, a roughness map from the same height field. Raised fibres are glossier than grooves, so highlights break up along the muscle instead of one plastic sheen.
- **Heartbeat pulse:** a swelling travels from the back to the hook about every 2.7 s and flushes the flesh as it passes. It runs about 3× faster while striking. Both renderers get it.
- **Bursting out of the back:** the root now starts just under the skin and swells into a muscle belly after it exits, instead of a wide flange that wrapped around the shoulders. A low flesh swelling and five pulsing veins spread down and outward across the back around each exit (never up past the shoulders).
- Tried and dropped: radial torn-flesh lobes and twitching fibres. On a Roblox torso they read as a crab or bug.

Also synced the friend's `TendrilV3Preview` experiment from Studio into the repo (press B to cycle stock / mixed / mirrored v3 mesh).

![[kagune_realism_back.jpg]]
![[kagune_realism_side.jpg]]
![[kagune_realism_fallback.jpg]]

## Realism pass 3 (Dec 18)

- **Hook grows out of the flesh:** the hook mesh is vertex-tinted (part colour white). It is red flesh at the socket, dark bone by about a fifth of its length, and near-black at the point.
- **Blood:** 6 pooled droplets per tendril. A slow drip falls from the hook socket every 0.7–2.3 s. A fast swing (tip over 45 studs/s) flings 3 droplets along the swing. They fall with gravity (40 studs/s²), stretch into teardrops along their velocity, and shrink out after about 0.9 s.
- **Anticipation:** the root and neck bunch up to about 14% thicker during the wind-up, then stretch about 7% thinner as the strike releases.

![[kagune_r3_hooks.jpg]]
![[kagune_r3_strike.jpg]]

## Realism pass 4 + smooth M1 VFX (Dec 18)

Feedback: the M1 effects looked choppy, "an image appearing" instead of flowing. What was choppy and what replaced it:

- **Stamped slash image → hook-following smear (`Fx.swoosh`).** The old `slashArc` dropped a flat crescent sprite in front of the player. Now every swinging hook draws its own smear along its real path. The smear:
  - samples the hook tip every frame and smooths the path with Catmull-Rom curves;
  - is drawn as one strip of Beams that share their points, so it is a single surface with no plate seams. Each point is turned to face the camera, and its width is capped on tight bends so the inside edge never folds over;
  - has three layers: a faint wide halo, the crimson body, and a thin white-hot core;
  - is crescent shaped: a sharp point at the hook, fattest just behind it, then a long fading tail;
  - takes its width and opacity from the hook's real speed, so it unrolls out of the fast part of the swing and melts away as the hook slows;
  - stays thin until it is at least four widths long, so it never pops in as a disc.
- **Impact.** Nothing pops in and holds any more; everything eases on its own curve.
  - A short white-hot flash (about 0.13 s), with a point light carrying the afterglow.
  - Thin spark needles shoot out in a cone along the hit. Each one stretches out, then its tail catches up.
  - A broken shock ring of uneven arcs replaces the clean circle, which read as a "no" sign.
  - A small fan of blood droplets arcs under gravity.
  - The ForgeGUI cut sprite and the star burst now ease open, slide with the swing, and fade, with a delayed ghost copy behind them.
- **Retired:**
  - the flesh `Trail` on the hook tip, which bunched into red blobs at swing speed;
  - the stepped wisp-flame billboards, which read as blobs on the hooks. Set `WISP_AURA = true` in `Tendrils` to bring them back.
- **Kagune realism:**
  - a blood burst when the kagune erupts from the back;
  - 12 droplets per tendril (was 6);
  - small idle muscle twitches between strikes;
  - a shudder through the tendril during hit-stop;
  - the fallback hooks now run red → bone → black, like the mesh hooks.

Everything is driven by one `HollowCombatFx` render step that runs after the tendrils move, so the smear always lines up with the hook on the same frame. None of it needs EditableImage, so it all works in play today.

![[kagune_r4_smear.jpg]]
![[kagune_r4_impact.jpg]]
![[kagune_r4_sweep.jpg]]
![[kagune_r4_blood.jpg]]

## Anime pop pass (Dec 18)

Aaron's note: the animation looked too basic and needed the flashy "pop" of Roblox anime games. Everything below is client-side juice, driven from `CombatController/init.luau` → `impactAt` / `playMove`, and lives in `Fx.luau` under the "anime pop" section.

**Combo levels.** Each hit gets a pop level: 1 for Lash1/Lash2, 2 for Lash3 and Skewer, 3 for the Lash4 finisher. Every effect scales with it.

- **Impact frames** (`Fx.impactFrame`). A held ColorCorrection frame that snaps on and eases back.
  - Level 1: one soft hot frame (0.035 s).
  - Level 2: a monochrome frame with the fighters as dark silhouettes, then a red-tinted frame.
  - Level 3: mono frame (0.05 s), then an inverted red frame with white silhouettes (0.045 s), then a pink settle frame.
  - Silhouettes are AlwaysOnTop Highlights on the attacker, the victim and the kagune rig (`Marrow_<name>`), so the kagune shape reads in the frame.
  - `Fx.IMPACT_FRAMES = false` turns them off (photosensitivity option for a future settings menu).
- **Focus lines** (`Fx.focusLines`). A ScreenGui of 64 manga speed lines (22% heavy strokes, every 5th glow-coloured), centred between the screen centre and the hit, redrawn on twos (24 fps) for a hand-drawn feel. Replaces the texture speed lines, which need the Editable APIs.
- **Burst star** (`burstStar`). A frame-built 8-point crimson and white star that opens with easeOutBack, stretches and turns 14°. No textures needed.
- **Smear flare** (`Fx.boostSwoosh`). The ribbon smear widens and goes white-hot on contact, then decays.
- **Bloom kick.** A short BloomEffect pulse (threshold 0.97 so street lights don't blow out).
- **Afterimages** (`Fx.afterimage`). Lash3, Skewer and the finisher leave three ForceField ghosts of the body on the wind-up.
- **Overshoot poses.** Contact keys for lash1, lash3, lash4, skewer and flinch use "back" easing so limbs snap past the pose and settle.
- **Longer hitstop.** Lash1/2 0.09, Lash3 0.11, Lash4 0.2, Skewer 0.13.
- **Camera.** Shake and FOV punch scale with pop level.

**Dev tools.** Set the Workspace attribute `HollowFxTimeScale` (e.g. 0.05) on the client to slow all Fx anims down for review.

**Capture caveat.** BillboardGuis (burst star, cut sprite, damage numbers) don't appear in Studio MCP screen captures but do render for players.

Lash3 in play: mono impact frame, kagune silhouette with red rim, focus lines.
![[kagune_pop_lash3_ingame.jpg]]

Finisher, frame 1 (mono) and frame 2 (inverted red, white kagune silhouette):
![[kagune_pop_finisher_mono.jpg]]
![[kagune_pop_finisher_red.jpg]]

Light hit with ring and focus lines:
![[kagune_pop_light.jpg]]

Edit-mode tests:
![[kagune_pop_impactframe_a.jpg]]
![[kagune_pop_impactframe_b.jpg]]
![[kagune_pop_afterimage.jpg]]

## World-space pop pass (Dec 18, later)

Aaron didn't like the full-screen impact frames (the mono and inverted-red flashes). They are now **off by default** (`Fx.IMPACT_FRAMES = false`, code kept). The pop now happens in the world around the hit, the way Roblox battleground games do it:

- **Cut line** (`Fx.cutLine`). A long blade of light slashed across the victim along the swing as seen on screen, with a white core on a crimson edge. It shoots out both ways, holds for a blink, then pinches in. Longer and thicker each combo level.
- **Air burst** (`Fx.airRing`). A ring of 30 hairline white streaks around the swing axis that flares open like a cone while it is shoved forward. Level 2+ fires a second, tighter ring 45 ms later. First try used wide panels and read as cardboard fins; hairlines read as wind.
- **Crater** (`Fx.crater`, called from `Fx.slam` on the finisher). Road slabs punch up around the slam point with an overshoot, tilted outward, plus 7 jagged crimson cracks that race out tip-first and cool to dark red, a scorch disc and a flat dust ring. Everything sinks and fades after about 2.4 s. Slabs take the colour and material of the ground under them.
- **Bloom kick** replaces the colour wash: a short glow pulse with no colour change to the screen.
- The slam's old textured shock ring (needs the Editable APIs, so it never showed in play) is replaced by a horizontal air ring.
- Focus lines stay, slightly lighter.

Finisher burst in slow motion (effects from all four lashes stack because of the slow-mo):
![[kagune_pop2_finisher_burst.jpg]]
Cut line through the victim with the broken ring:
![[kagune_pop2_cutline.jpg]]
Finisher crater with crimson cracks (here it landed on the edge of the median):
![[kagune_pop2_crater.jpg]]

## Hit art stripped back (Dec 18, evening)

Aaron's verdict on every stylised hit layer so far (impact frames, world-space cut line and air rings, then our own cel flipbooks): it looked worse than nothing. All of it is now behind **`Fx.HIT_ART = false`** in `Fx.luau`, with the code kept for reference.

With it off a hit is only: the hook-following smear, the white-then-crimson flash on the victim, blood droplets, built-in spark and ichor particles, hitstop, overshoot poses, camera shake and FOV punch, sound and damage numbers. The finisher keeps its dust and physical road chunks.

What we learned:
- Screen-wide colour frames read as a filter, not a hit.
- Thin neon parts read as cardboard or glowing slats, never as air.
- Procedurally drawn cel sheets (`assets/vfx/make_marrow_vfx.py`, published as Roblox images 78451027963438 burst, 107960715331185 slash, 85280985160933 smoke, 112294481558731 ring, 107616737019914 cracks) came out flat and clip-art-like. Bloom washed them white.
- Re-adding hit art needs real hand-painted VFX textures (ForgeGUI generation credits, or an artist), judged one layer at a time in normal-speed play, not slow motion.

## Flesh realism pass (Dec 19)
The parts renderer (used while Mesh/Image APIs are off) looked like a dark chain of beads by day and a black silhouette at night. Changes in `Tendrils.luau`:
- **Smooth cords.** Ellipsoid overlap raised from 2.1x to 2.75x, and the braid now gets one segment per ring (21 instead of 13, stretch 2.35) so short pieces follow the twist instead of poking out as leaf-shaped spikes. Hooks keep the tight 2.1x fit so the point stays sharp.
- **Wet raw muscle.** Flesh, wound lobes and veins are SmoothPlastic with reflectance 0.07. New gradient: deep root (62,9,15) → cords (112,17,28) → darker tips, each braid strand a shade darker than the last, plus a faint striation.
- **Bone hooks stay matte** (reflectance 0.015) so they no longer mirror the blue sky.
- **Subsurface tint.** A crimson Highlight (fill 0.89, no outline, Occluded) on a `Flesh` sub-model only, so the red still reads in shadow and at night while the hooks stay black.
- **Wound light.** A small red PointLight per root (range 5.5, brightness 0.35, no shadows), tagged `HollowNightLight` so `HollowDayNight` turns it off by day.

Before (day) / after (day) / after (night):
![[kagune_real_before_day.jpg]]
![[kagune_real_after_day.jpg]]
![[kagune_real_after_night.jpg]]

## Smoothness pass (Dec 20)
Aaron: the realistic animation looked choppy. Measured the hook tip frame by frame in play (60 fps steady, so not frame drops) and found the motion itself had hard breaks. Fixes:
- **Combo hand-off.** A new lash used to restart its path at the rest point, so the tendril teleported up to 8 studs in one frame. Each arm now blends from where it was (0.09 s into a strike, 0.24 s back to idle). The body poses (`Poses.luau`) get the same 0.08 s blend from the previous pose.
- **Flowing strike curves.** Strike paths use a time-based Hermite spline instead of uniform Catmull-Rom, so speed no longer jumps at each waypoint. Tangents are capped at the slower neighbouring chord so nothing overshoots.
- **Whips span ~6 frames.** Tendril waypoints moved so each whip takes ~0.10 s from wind-up peak to contact (was 0.04 s, a 2-frame teleport). Contact times and server hit timing are unchanged.
- **Soft hit-stop.** Instead of a dead freeze, the strike crawls at 12% speed during hit-stop and eases back to full speed over 0.08 s. Tendrils and body use the same curve.
- **Exact sizing.** Sphere parts are sized through `SpecialMesh.Scale` every frame (no 0.02-stud size steps and no physics cost from writing `Part.Size` on ~250 parts).
- **Smooth tremble.** The hit-stop shudder uses smooth noise that fades out instead of per-frame random jitter.
- **No pop from rest.** Attacking from rest grows the tendrils over 0.11 s instead of jumping to 60%.
- **Body ease.** The follow-through key after each contact pose uses a sine ease that starts at rest, so the body has no speed jump after the overshoot.
- **Frame-time safe chain.** The Verlet chain rescales velocity when frame time changes, and the idle twitch kick scales with dt.

Measured: tip speed now ramps 21 → 61 → 96 → 134 → 181 → 199 studs/s through a lash (before: 0 → 105 → 285 → 0 across 3 frames), and resumes after hit-stop as 24 → 54 → 125 → 200.
![[kagune_smooth_idle.jpg]]

## Idle smoothness (Dec 20, later)
Aaron: the idle still looked choppy. I logged all 182 segments every frame for 8 s while standing still. Between twitches the idle was already smooth (median jerk 0.002 studs/frame²). The spikes came from the idle "twitch": every 1.4–4.2 s it shoved a few chain nodes' velocity in a single frame, and the hook tip jumped (jerk up to 0.50).
- The twitch now bends the target curve over 0.38 s, with a fast contraction and a slower release (`sin²` envelope), and the spring chain follows it. It fades out while striking.
- Result: worst idle jerk went from 0.50 to 0.07, about 7× lower. The only remaining peaks are the spasm motion itself at the hook tip.

## Twitch removed, idle made continuous (Dec 20, evening)
Aaron didn't like the twitching, so the idle spasm is gone completely. A code audit (run as a parallel helper) found more idle motions that could read as twitchy. All were smoothed:
- **Travelling pulse.** At rest it is now broad and faint (width 0.26 of the length, +3.5%). The old version was narrow and +11%, and popped one segment at a time. The sharp surge only appears while striking.
- **Braid spin.** It turns at a steady rate at rest, and its rate is eased. It used to follow world-space tip speed, so walking or turning made the cords stutter.
- **Strand segment roll.** It now follows the spine frame instead of world up, so cords no longer flip 180° when passing vertical.
- **Blood.** Flung blood only appears on real swings, not when sprinting. Rest drips come every 2.5–4.5 s (was 0.7–2.3 s) and fade out instead of blinking off.
- **Vein heartbeat.** It is now a smooth ±6% sine instead of a sharp half-wave +30% throb.
- **Chain frame-time correction.** It is clamped to 0.8–1.25 so uneven frames don't shimmer the loose middle of the tendril.

Measured idle (8 s, all 182 segments, torso space): worst jerk 0.012 (was 0.495 before today's idle work, about 40× lower), and p90 0.0037 (was 0.048). The timeline is flat, with no spikes left.

## Myriad form: the segmented kagune (Dec 21)

A second kagune form, **Myriad**: one long armoured, many-legged tail that bursts from the lower back, rears up behind the body in an S and hooks forward over the right shoulder so its head watches the target. It is our own design and name, built from the same crimson sinew and black chitin as the Marrow tendrils. Press **G** (D-pad up on a gamepad) to switch forms. The server validates the switch (rate-limited, only when not attacking) and stores it on the character and the player, so it survives respawn. At first both forms shared the same moves; since Dec 23 Myriad has its own (see "Myriad moveset" at the end).

![[kagune_myriad_day.jpg]]
![[kagune_myriad_night.jpg]]
![[kagune_myriad_rear.jpg]]

**Anatomy** (numbers from real Scolopendra references: Diaz et al. 2023 JEB, CSIRO key, Kenning et al. PeerJ):
- 22 trunk segments plus a head. Each segment is a wet red flesh core under a dark glossy tergite plate. The plates are wider than long, alternate long and short, and stop short of each other so a line of red membrane shows at every joint. Each plate has a darker rear rim and a thin median keel.
- One leg pair per segment (femur, tibia, claw). The legs rake back toward the root and fold along the body during a lunge.
- The head has a cephalic plate, two eye clusters, two pincers and two 3-part antennae that sweep slowly. The pincers open about 50° in the wind-up and snap shut at contact. A red glint inside the mouth grows as they open.
- A glowing spiracle sits on alternate segments (tag `HollowNeon`). The wound has a `HollowNightLight` point light.

**Motion**
- **Chain:** a follow-the-leader Verlet chain of 24 nodes. The head is driven to the move's strike path, shared with the tendrils (`Tendrils.samplePath`). The body is pulled softly toward an S-shaped rest curve and kept at constant segment spacing, and the body carries the whole chain so walking adds no lag.
- **Legs:** a retrograde metachronal wave with one master phase and each leg 0.06 cycle behind the one in front. Left and right legs move in antiphase. The rate eases from 0.55 Hz idle to 3.2 Hz in strikes, and the leg lift is a smooth cos² with no kink.
- **Plate orientation:** a parallel-transported dorsal frame seeded from the outside of the arch (right × tangent), rotated between neighbouring tangents, and eased. It cannot flip. It snaps clean when the tail re-emerges.
- **Strikes:** the body coils about 10% in the wind-up and releases a little long after contact, like a whip. Hit-stop is shared with the tendrils.
- **Measured** (probe at 60 fps, studs per frame²):

  | | max jerk | p90 jerk |
  |---|---|---|
  | Idle head | 0.004 | 0.003 |
  | Idle mid-body | 0.001 | 0.001 |
  | Plate orientation | 0 | 0 |

**Budget:** about 245 anchored sphere-mesh parts per rig, placed with one `BulkMoveTo` per frame. Legs, antennae, rims and keels don't cast shadows.

**Fixes found by the review** (they also apply to the tendrils):
- switching form now hides the old form at once;
- an old character's rig is dropped if the character is unparented on respawn;
- the swoosh keeps the form it started with.

### Myriad v2: armoured, bladed, three tails (Dec 22)

Aaron wanted it heavier and more like an armoured blade-tail than a bug. Same name, same controls (G), our own build and colours.

![[kagune_myriad_v2_day.jpg]]
![[kagune_myriad_v2_night.jpg]]

- **Three tails** instead of one, each its own Verlet chain with a coil curve:
  - the main tail rears behind the back and hangs its spear over the right shoulder, and strikes on the R paths;
  - the second wraps around the left side to the front at waist height, and strikes on the L paths;
  - the third sweeps low around the right leg and never strikes.
  
  `Myriad.tip(model, side)` returns the spear point of the tail for that side, so the swoosh follows both striking tails.
- **Long barrel armour:** each segment is a cylinder-mesh sleeve in dark wine-violet with a darker flared band at its front edge. Glowing red flesh shows in every gap. Every other barrel has a glowing vein crack. Seams and cracks are tagged `HollowNeon`, so they are bright red by day and Neon at night.
- **Broad hooked blades:** one per side per segment. They are flat (thin across the blade plane), rake back toward the root, curl into a hook, and ripple in a slow head-to-root wave. A hooked dorsal spike sits on every other segment.
- **Spearhead tip** with two back-hooked barbs instead of a pincer head.
- **Budget:** about 330 parts per rig (33 segments in total). It uses one `BulkMoveTo` per frame and no Highlight, so it no longer counts toward the 31-Highlight client cap.
- **Measured idle jerk:**

  | Part | p90 | max |
  |---|---|---|
  | Spear tips | 0.001 | 0.007 |
  | Blades | 0.001 | 0.011 |

  The max is a single frame-time hitch.

### Myriad v3: Blender-modelled kit (Dec 22)

Aaron asked for real Blender models instead of Roblox shapes. Before this, Blender was only used for the city prop kits; the kagune was built from sphere and cylinder parts, which is why the plates looked like tubes and the blades looked like stretched balls.

![[kagune_myriad_v3_day.jpg]]
![[kagune_myriad_v3_night.jpg]]
![[kagune_myriad_v3_strike.jpg]]

- **Kit:** `blender/myriad_kit.py` builds four pieces from code and exports one `.glb` each into `blender/out/`. Run it with `blender -b -P blender/myriad_kit.py -- blender/out` (or with the `bpy` Python module). `blender/myriad_preview.py` renders a turntable check.
  - **Plate:** tapering sleeve whose rear edge flares into a crown of swept-back flanges, dorsal keel, panel groove, front lip (9.5k tris).
  - **Blade:** broad sickle with a lens cross-section and a hooked tip (2.4k tris).
  - **Spike:** short round hooked spike (2.4k tris).
  - **Spear:** leaf spearhead with a rounded-diamond section and two hooked barbs (9.4k tris).
- **Textures:** baked in Cycles from procedural materials: mottled violet base, red vein cracks (plate and spear), streak bands (blades), roughness noise, and a normal map with the cracks and grain. 1024 px for plate and spear, 512 px for blade and spike.
- **In Roblox:** the meshes and maps were uploaded through Open Cloud to Aaron's account. Textured MeshPart templates (SurfaceAppearance with colour, normal and roughness) live in `ReplicatedStorage.Hollow.Combat.MyriadKit`. If that folder is missing, `Myriad.luau` falls back to FileMesh parts with only the colour map.
- **Axes:** Roblox imports each piece turned 180° about Y, so the MeshPart frame is X = -right, Y = up, Z = forward. `putKit` takes the Blender origin, right and forward vectors and a per-axis scale, and handles the bounding-box centre offset.
- **Unchanged:** the motion (Verlet chains, transport frames, ripple), the glowing seams and cracks (still `HollowNeon`), the strike paths and the G switch.
- **Measured idle jerk:** spear p90 0.001 / max 0.004, blade p90 0.001 / max 0.016 (one frame hitch).

#### v3b: hooked thorn claws

Aaron wanted the blades hooked, not evenly curved. The blade, dorsal spike and spear barbs are now `build_thorn` pieces: a thick, broad base sticks out of the plate, bends sharply at about 30 % of the length (about 100°), then runs back toward the root as a long needle with a slight outward flick. The base is placed tilted forward so the needle angles away from the body instead of lying flat on it.

![[kagune_myriad_v3b_day.jpg]]
![[kagune_myriad_v3b_claws.jpg]]
![[kagune_myriad_v3b_night.jpg]]

#### v3c: scythe blades

Aaron: the thorn claws still read as legs, not scythes. What changed:

![[myriad_scythe_blade_blender.png]]
![[kagune_myriad_v3c_side.jpg]]
![[kagune_myriad_v3c_rear.jpg]]
![[kagune_myriad_v3c_night.jpg]]

- **Blade shape:** new `build_scythe` in `blender/myriad_kit.py` draws the blade from its outline (two cubic Béziers, root to tip): a broad base sunk into the plate, a full convex outer arc, a tight concave inner hook and a needle tip. The section is a lens with the spine toward the outer edge, so the inner edge is a crisp cutting edge. The dorsal spike and the spear barbs use the same builder.
- **Surface:** blades are smooth and glossy (no streak bands; roughness 0.1-0.24).
- **Layout:** one blade per segment on alternating sides, each with a fixed size (±10 %), lift and rake, so they stand apart instead of forming a row of legs.
- **Body:** tails are about 25 % thicker. The glowing flesh is now a short wide disc in each joint, so it shows as a band through the jagged plate flanges instead of a red ball; same for the spear socket.
- **Idle jerk:** spear p90 0.0007, blade p90 0.0011.

#### v3d: crescent scythes

The v3c blades read as broad fins. `build_crescent` draws the blade from two edge polylines (Chaikin-smoothed, with the heel kept as a sharp corner): a short neck out of the plate, a pointed heel, then a long narrow concave crescent curling back to a needle. The section has a bevel band along each edge so it catches a highlight line. The spike uses the same builder. Blades are baked a lighter, glossier violet (roughness 0.08-0.18) and placed with the neck raked out, up and forward so the crescent stands clear of the plates behind it.

![[myriad_crescent_blade_blender.png]]
![[kagune_myriad_v3d_side.jpg]]
![[kagune_myriad_v3d_rear.jpg]]
![[kagune_myriad_v3d_night.jpg]]

#### v4: closer to the reference silhouette

Pass driven by a side-by-side with Aaron's reference picture (kept out of the repo).

- **Pose:** the main tail arches high over the right shoulder and comes down in front, spearhead pointing at the ground; the second sweeps round the left and curls up past the head; the third loops low round the legs and crosses in front of the shins.
- **Mass:** widths 2.3 / 1.95 / 1.85 (about torso width), seven segments each, near-even thickness (`widthAt` 0.72 at the root to 1.0).
- **Kit (blender/myriad_kit.py):** plates are longer sleeves with eight pointed rear lips that sweep back over the joint and a raised centre ridge; the spearhead is a fat faceted fang (unit width, 2 long) with a pointed-lip collar and no barbs; blades are chunky near-black talons with a thin pale violet edge light, two per segment; a new `MyriadSeam` mesh lays a dark crack network over each glowing joint. Highlights come from a per-vertex `hi` attribute baked into the colour map. Tris: plate 5.6k, blade 2.4k, spike 2.0k, spear 5.2k, seam 0.8k (about 250k for the whole form).
- **Joints:** cores are narrower (0.8 w) and shorter so they sit recessed between the plates; the spearhead follows the last plate halfway so the collar does not gape on a tight bend.
- **Strikes:** when a strike path is shorter than the resting coil the plates telescope (spacing down to 62 %) instead of the chain kinking.

Still different from the reference: our violet is brighter and bluer in daylight, the red seams show mostly at bends rather than as full rings, the tails sit closer to the body, and the tails bunch during the strike wind-up.

![[kagune_myriad_v4_front.jpg]]
![[kagune_myriad_v4_night.jpg]]
![[kagune_myriad_v4_strike.jpg]]
![[myriad_v4_kit_maps.jpg]]

#### v4b: recessed joints, plum armour, clean plates

- **Joints:** the glowing flesh is now a plain tube (`MyriadJoint`, Neon by night via `HollowNeon`) placed with `putKit` and running on into both plates, so a bend never shows a round end. The dark crack mesh is now cylindrical to match. The spearhead's collar joint sits on the chord between the last plate and the head.
- **Colour:** armour baked as dark desaturated plum falling to near-black (tone 0.008..0.05 linear), red veins kept; blades near-black with a muted violet edge.
- **Plates:** one main point over the spine and a small one under the belly; the rest of the rim is a clean flare. The spearhead collar has one dorsal point.
- **Blades:** leave the plate, turn sharply once at a corner, then run long and nearly straight to the tip.
- **Strikes:** strike paths (drawn for the shorter tendrils) are scaled by `STRIKE_SCALE` 1.4 so the wind-up holds the tails clear of the body.

![[kagune_myriad_v4b_front.jpg]]
![[kagune_myriad_v4b_side.jpg]]
![[kagune_myriad_v4b_windup.jpg]]
![[kagune_myriad_v4b_night.jpg]]

#### v4c: dark gaps with one bright line, clean front plates, wider coils

- **Joints:** each gap now holds two parts. A dark flesh spindle (`MyriadJoint` mesh, widest in the middle, never glows) fills the gap so an opened bend reads as shadow. A thin bright ring (`HollowNeon`) sits at the middle of the gap, so the joint reads as a narrow line that is brightest in the middle. The dark crack shell over the joint and the spearhead's ring were removed (seen through the open collar they looked like red eyes).
- **Plates:** front plates are clean glossy plum with only a few faint dark-red cracks. The last two plates of each tail use `PlateCracked` (same mesh, a colour map with denser dark-red cracking).
- **Colour:** armour lifted from near-black towards plum so the near-black blades stand out. The spear collar no longer has a painted pink band.
- **Removed:** the loose red sliver glows on even plates.
- **Coils:** all three tails sit further out from the body; the main tail comes down further in front and to the right.

Still different from the reference: in the strike wind-up the plates pull apart and the bright ring shows as red discs; from the left side the second tail still covers the body; the gap line is thinner and less continuous than in the picture.

![[kagune_myriad_v4c_front.jpg]]
![[kagune_myriad_v4c_side.jpg]]
![[kagune_myriad_v4c_windup.jpg]]
![[kagune_myriad_v4c_night.jpg]]

#### v5: one continuous flesh core

Three passes of separate joint pieces (balls, then bands, then discs) all failed the same way: a hard bend exposes the shape of a rigid piece. v5 replaces them with **one continuous core per tail**.

- **Core:** a Catmull-Rom curve through every tail node, built as cylinders with a ball at every sample (3 per node interval), so it reads as one smooth bending tube. Radius is 0.3 x the plate width, thinner where it leaves the wound. It is red by day and Neon at night (`HollowNeon`). The plates sit over it, so each gap shows a narrow strip of the same tube in every pose, with no ends, discs or balls.
- **Plates:** 0.96 x spacing long (was 0.9), so gaps stay narrow but visible when idle.
- **Spearhead:** the collar cap was wound inward and culled, which made the head read as an empty cup. The spear mesh now recalculates its normals outward. The head sits 0.62 x spacing back so it seats against the last plate, and the core stops inside it.
- **Removed:** the `Joint` and `Seam` kit pieces and the separate gap parts.

Still different from the reference: on the outside of hard bends (seen from behind, and in the strike) the gap opens wider than in the picture; at night the gaps bloom into soft glows rather than crisp lines.

![[kagune_myriad_v5_front.jpg]]
![[kagune_myriad_v5_side.jpg]]
![[kagune_myriad_v5_rear.jpg]]
![[kagune_myriad_v5_windup.jpg]]
![[kagune_myriad_v5_strike.jpg]]
![[kagune_myriad_v5_night.jpg]]

#### v5b: bend limit

- **Bend limit:** after the distance constraints, each link (from the second joint on; the root joint stays free) is turned back toward the one before it so no joint bends more than 36 degrees (`MAX_BEND`). Gaps on the outside of a bend stay narrow, which matters most from the normal gameplay camera behind the player.
- **Core colour:** deeper red (168, 16, 30) so it reads as flesh rather than bright plastic by day.
- The coils are a little more open now, because the tails can no longer fold as tightly.

Still different from the reference: the core has no gradient or fine cracks yet; at night the Neon gaps bloom into soft glows; the plates and spearhead read smoother and plainer than the picture (ridge, gap lips and long highlight streaks).

![[kagune_myriad_v5b_gameplay.jpg]]
![[kagune_myriad_v5b_front.jpg]]
![[kagune_myriad_v5b_side.jpg]]
![[kagune_myriad_v5b_windup.jpg]]
![[kagune_myriad_v5b_night.jpg]]

#### v5c: cracks, crisp night lines, sharper armour

- **Fine cracks in the red:** each core link wears a thin dark crack shell (the `Seam` kit piece, sleeved just outside the link), so every gap shows red flesh broken by black crack lines instead of flat red.
- **Crisp night lines:** the core switches to a darker red (112, 8, 20) at night (ClockTime 18 to 6.3). Neon blooms with brightness, so the darker red keeps each gap a sharp line instead of a soft glow.
- **Plates:** stronger dorsal ridge, a bigger pointed lip on top that overhangs the next plate, and long glossy streaks baked into the colour map (wide wave bands, sharpened, along the plate length).
- **Spearhead:** same stronger ridge and long streaks; still sits snug on its last plate.
- New kit assets: plate mesh 126674256551180 (maps 133139725929355 / 107064692420458 / 119757664600794, cracked colour 102149631988885), spear mesh 80344690266316 (maps 79294393001264 / 76333879104523 / 92195875617378).

Checked from the front, the gameplay camera, the side (spearhead), wind-up and at night: no discs or balls, the spearhead is snug, gaps stay narrow red lines with cracks.

![[kagune_myriad_v5c_front.jpg]]
![[kagune_myriad_v5c_gameplay.jpg]]
![[kagune_myriad_v5c_spear.jpg]]
![[kagune_myriad_v5c_windup.jpg]]
![[kagune_myriad_v5c_night.jpg]]

#### v5d: shake fix

The tails shook all the time, even standing still. Cause: the v5b bend limit ran inside the solver, so each frame it pushed joints back and that push became velocity in the Verlet chain, which the distance constraints then pushed the other way. The limit now runs on a render copy of the solved chain (`rpos`), and turns the rest of the tail rigidly with each corrected link, so it never feeds back into the physics.

Measured jitter (average frame-to-frame wobble of the plates, relative to the player, in studs): idle 0.055 → 0.0006, walking 0.082 → 0.037, turning 0.079 → 0.033, sprinting 0.081 → 0.045.

#### v6: heavy barrel segments

- **Plate rebuilt** as a heavy barrel: a thick rolled rim at the rear that locks over the neck of the segment before it, a crisp groove behind the rim, a bellied body that necks in at the front, a thick wall (0.075), a low dorsal ridge and one short point over the spine.
- **Talon sockets:** two rounded bosses on the flanks where the talons come out, so they grow out of the plate instead of looking stuck on.
- **Cleaner shine:** the wavy streak bands are gone. Darker base, low roughness so the lighting gives a few hard highlights, and a pale rim light baked along the rim crest, ridge, bosses and point.
- **Bigger:** tail widths 2.6 / 2.2 / 2.1 (were 2.3 / 1.95 / 1.85) and a spearhead 1.25x the last plate's width (was 1.05x).
- Plate mesh 97598369638467 (maps 108503049853595 / 123365920760888 / 115138329804020, cracked colour 99717716718812); spear colour 119104138776368.

![[kagune_myriad_v6_front.jpg]]
![[kagune_myriad_v6_gameplay.jpg]]

#### v6b: no bounce after each M1

After a hit the striking tail whipped back along the strike path, overshot its rest pose by about 3 studs and sprang back; the other tails also bristled and relaxed late. Now:

- **Hold, then one ease back:** the tail holds for 0.07 s after contact (`RECOVER_HOLD`), then its target eases straight from the strike path to its own rest pose by the end of the move, instead of whipping back along the path and then travelling again.
- **Heavy recovery:** while it recovers (`RECOVER_TIME` 0.45 s) the chain is near-critically damped (`RECOVER_DAMP` 0.5) and the tip holds its target firmly, so it settles once with no rebound.
- **No whip stretch:** after contact the tail only lengthens a touch (coil -0.15, was -0.6).
- A new hit clears the recovery, so chained hits come out at full speed. Hit timing and damage are unchanged.

Measured on the striking tail: the overshoot past rest went from about 3 studs to about 0.3; all four hits of the combo chain cleanly.

The default Marrow tendrils had the same whip-back along the strike path, so they got the same recovery (`RECOVER_TIME` 0.4 s, `RECOVER_DAMP` 0.5, `RECOVER_HOLD` 0.06 s in `Tendrils.luau`). Checked with a full four-hit combo: no script errors, tendrils settle at rest.

#### v6c: straighter segments, coil back, thicker blades

- **Segments:** near-straight sides (belly 0.012, neck 0.035) so the tail reads as one armoured body, not a string of beads.
- **Coil back:** the render-copy bend limit now turns only the offending link and pulls the following nodes along behind it (follow-the-leader). The v5d version rotated the whole rest of the tail rigidly, which unrolled the coils so the tails stuck out straight.
- **Blades:** wider root and body (outline widened, thickness 0.4, was 0.28), clean surface (grain bump 0.03, even roughness) so the shine is smooth hard lines instead of speckle.
- **Gaps:** plates now span the full node spacing (1.0, was 0.96); the necked front slides under the next rim.
- Checked day, night, the gameplay camera and the combo: no script errors.

![[kagune_myriad_v6c_front.jpg]]
![[kagune_myriad_v6c_gameplay.jpg]]
![[kagune_myriad_v6c_night.jpg]]
![[kagune_myriad_v6c_hit3.jpg]]

#### v7: sharper

Feedback: the kagune looked dull; sharp parts needed to be sharper and more prominent.

- **Talons:** placed 30% bigger (`w * 0.8`, was 0.62) so they stand well clear of the body; needle tips (thickness falls off as `(1-u)^1.25`), a harder bevel (0.12) and a bright, thin pale-violet edge light on near-black.
- **Plates:** one tall, sharp dorsal point per plate that rakes back over the gap (fewer, bigger points instead of many small ones).
- **Spearhead:** flatter sides with real cutting edges, a finer tip and a bright edge light.
- **Gaps:** hotter red by day (214, 20, 36); night stays the darker crisp red.
- Checked from the gameplay camera, the front and at night.

![[kagune_myriad_v7_gameplay.jpg]]
![[kagune_myriad_v7_front.jpg]]
![[kagune_myriad_v7_night.jpg]]

#### v8: faceted segments, glowing gaps

Feedback: the body ("stem") looked too round.

- **Segments:** the cross-section is now a squashed hexagon (wider than tall) with a corner on the spine and flat faces on the flanks where the talons root. Flat angled faces meet at hard edges (auto-smooth 32°), with extra rings on every crease so they stay crisp. The rear rim has a sharp crest and flares and rakes back at each corner, so it reads as a ring of points rather than a rolled band. There is a V groove behind the rim, a crisp spine ridge and faceted diamond bosses. Edge light sits only on the hard edges.
- **Gaps:** the crack sleeves are gone. Each core link now has a see-through dark red hexagonal shell (the plate's shape, `CoreHex`) around a thinner hot core. Each gap is bright down the middle and falls off to dark red at the edges, by day and at night.
- Blades, spearhead and coil are unchanged. Checked front, gameplay camera, night and the four-hit combo (0 Myriad errors).

![[kagune_myriad_v8_gameplay.jpg]]
![[kagune_myriad_v8_front.jpg]]
![[kagune_myriad_v8_night.jpg]]
![[kagune_myriad_v8_combo.jpg]]

### Myriad v9: motion without springs, slimmer body (Dec 23)

![[kagune_myriad_v9_gameplay.jpg]]
![[kagune_myriad_v9_front.jpg]]

The tails used to be a Verlet spring chain. It bounced for four reasons: the tails were longer than the curve they were pulled toward, the 36 degree bend limit was always active and popped, idle damping was loose, and plate roll lagged behind turns. More damping alone left them stuck off their rest pose, so the solver was replaced.

- **Pose, not physics:** each link stores a direction relative to the body. The idle coil is authored as directions (`rest` in `TAIL_DEFS`, at most 32 degrees per joint), so segments keep their length at rest.
- **Turning:** each link trails the body's heading through a critically damped filter, slower toward the spear (`TURN_RATE_ROOT`, `TURN_RATE_TIP`, `TURN_LAG_MAX`). Raise the rates or lower the cap for less drag.
- **Attacks:** the tip follows the strike path exactly to contact, carries through, holds, then eases back once (`RECOVER_HOLD`, `RECOVER_TIME`). Hit timing and damage did not change.
- **Roll:** plate backs face the outside of the coil and are carried with their link, so they don't flip.
- **Size:** body widths went from 2.6 / 2.2 / 2.1 to 2.0 / 1.7 / 1.65. `blade`, `spike` and `spear` are now separate sizes, so slimming the body doesn't shrink them.

Simulated at 30, 60 and 144 fps: no overshoot or rebound after turns, any M1, the combo or Skewer. Turns settle in about 0.35 s.

### Myriad v15: flat centipede body, sculpted textures on every part (Dec 23)

![[kagune_myriad_v15_gameplay.jpg]]
![[kagune_myriad_v15_turn.jpg]]
![[kagune_myriad_v15_combo.jpg]]
![[kagune_myriad_v15_night.jpg]]
![[kagune_myriad_v15_skewer_night.jpg]]

Feedback: the body still looked cylindrical, and every part needed real texture and depth.

- **Shape:** each segment is a flat centipede plate, about twice as wide as it is tall, with squared sides and raked rear corners.
- **Texture:** each part (body plate, blade, spike, spearhead, muscle) is sculpted at high resolution in Blender and baked to colour, normal, roughness and metalness maps. The muscle has a glow mask instead of metalness. See `blender/myriad_surface.py`.
- **Gaps:** one textured muscle sleeve per gap replaces the old glowing cores and links. It glows harder at night (`GLOW_DAY`, `GLOW_NIGHT`).
- **Night light:** each tail carries one soft light, tagged `HollowNightLight`, because the dark armour went black at night without it.
- **Motion:** unchanged from v9.

Learnt on the way: long parallel grooves and round pits read as nailed planks from the gameplay camera, so the detail runs across the body. If black holes appear in a bake, the sculpt is poking through the bake cage: raise that part's value in `CAGE`.

Checked in Studio: fast turns, all four M1 hits and Skewer, by day and at night, with no Myriad script errors. Not checked: more than one player.

### Myriad size for PvP (Dec 23)

![[kagune_myriad_size_before_after.jpg]]
![[kagune_myriad_size_night.jpg]]

The full-size kagune covered the player and whoever they were fighting. `KAGUNE_SIZE` at the top of `Myriad.luau` now scales the whole thing: 1 is the old size, 0.72 is current. It is visual only, and strikes never shrink below the reach of the hitbox. The resting coil also changed: the main tail sweeps out to the right instead of rising behind the head, because the over-the-shoulder camera looks straight through that spot.

### Third tail joins the M1s (Dec 23)

![[kagune_myriad_third_tail.jpg]]

The third tail used to sit in its coil while the other two attacked. It now has its own path for each hit of the chain (then `LOW_PATHS` in `Myriad.luau`, now the `low` path of each move; the paths below were replaced by the moveset), on the same beats as the other two:

1. low sweep at shin height, left to right
2. the same sweep back, right to left
3. swings out to the left, then stabs in through the cross slash
4. swings out low left, then hooks up from below as the other two slam down

It stays low so it does not cover the opponent. Hits 3 and 4 wind up on the left because the right side is hidden behind the main tail from the player's camera. The paths are visual only: damage, timing and hitboxes are unchanged. Skewer still leaves the third tail in its coil.

### Myriad moveset (Dec 23)

![[kagune_myriad_moveset.jpg]]

Myriad no longer borrows the Marrow moves. G switches form, and the HUD and touch buttons change with it.

| Input | Move | What it does | Damage |
|---|---|---|---|
| M1, hit 1 | Shear | The two upper tails close from both sides like scissors | 7 |
| M1, hit 2 | Undertow | The low tail hooks the legs and drags the target up to 4 studs from you | 7 |
| M1, hit 3 | Drumbeat | Three stabs, one tail after another | 3 + 3 + 4 |
| M1, hit 4 | Auger | The three tails twist into one drill over the right shoulder and ram straight ahead; launches and knocks away | 15 |
| E / Y | Burrow (8 s) | The tails dive into the road and come up as a closing jaw under the first target within 32 studs, or 18 studs ahead if there is none | 14, launches |
| R / L2 | Carapace (10 s) | The tails wrap the body for about 1 s. A hit in that time does 20% damage and no stun, and the shell bursts open on everyone within about 10 studs | 10 on the burst |

- **Balance:** the M1 chain totals 39 (Marrow's: 37, but quicker). Side by side: [[Combat feel]]. Burrow fixes its spot 0.38 s before it hits and shows it with lifted slabs and a red glow, so stepping off dodges it. Carapace can be baited out.
- **Where to tune:** `src/shared/Combat/MyriadMoves.luau` holds every number and tail path. `Kits.luau` says which input does what in each form.
- **Server:** still decides every hit. `Combat.Erupt` tells clients where a Burrow comes up. The attribute `GuardUntil` marks a closed shell. Drumbeat deals its later hits through the move's `hits` list.

Checked in Studio with one player against office workers: damage of every move, the drag, Burrow at range, a Carapace block (7 became 2, no stun) and its burst, and that Marrow's M1s and Skewer still work. Stepped frame by frame, the tails ease back after every move with no rebound (under 0.1 stud). See the polish pass below for night, lag and gamepad.

#### Polish pass (Dec 23)

![[kagune_myriad_moveset_night.jpg]]

Moves, controls and damage are unchanged.

- **First use:** the armour showed up plain white until its textures loaded. The kit now loads early, and its base colour is dark plum (`KIT_TINT`), so an unloaded part no longer flashes.
- **Trails:** Drumbeat's trails start with the stab instead of the wind-up.
- **Carapace burst:** a ring of road slabs lifts around the player (`Fx.burst`), so its reach is visible.
- **Burrow at night:** the warning glow is dimmer after dark, because it turned the whole street pink.
- **Cooldowns under lag:** if the server refuses a Burrow, Carapace or Skewer, its button no longer shows a cooldown that isn't running.

Also checked in Studio: every move at night or by day with about 0.25 s round-trip lag, the gamepad buttons, being hit by an NPC using the M1 chain and Burrow, and stepping off a Burrow (it misses). Not checked: a second real player, touch buttons, and forcing a refused move to see the cooldown clear.

#### Auger replaces the spin finisher (Dec 23)

![[kagune_myriad_auger.jpg]]

The fourth M1 was Millstone, a full-body spin (still in the two moveset pictures above). Aaron didn't like it, so Auger took its place.

- **Same:** 14 damage, stun, knockback and the moment it hits.
- **Different:** it only hits in front (9 wide, 16 long). Millstone hit all around, so the chain no longer clears people behind you.
- **Tuning:** `braid` on the move sets when the tails wind up and how many turns. `BRAID_RADIUS` and `BRAID_FROM` in `Myriad.luau` set how thick the drill is and where it starts. It starts over the right shoulder because a drill from the chest was hidden behind the player's own body.
- **Effects:** the road splits along the drill's path (`Fx.wake`).

Checked in Studio with one player: the whole chain hits, someone standing at the side is not hit, and the tails return to rest without a bounce.

#### Pull-out: the arms grow out of the back (Dec 23)

![[kagune_myriad_growth_night.jpg]]
![[kagune_myriad_growth_early.jpg]]

The old pull-out scaled all three arms up at once in 0.5 s. Now each arm grows. Switching to Myriad with G plays the full version:

| Time | What happens |
|---|---|
| 0 s | The body hunches and a lump swells and throbs in the lower back |
| 0.24, 0.38, 0.50 s | The right, left and low arm tear through in turn, spear first, with blood and strands of flesh |
| about 0.95 s per arm | The arm slides out of the wound in three heaves. It starts folded and rolled up like a new wing, raw muscle with short plates, and uncurls |
| from 0.3 s after each tear, for 0.8 s | The armour thickens and closes over the muscle, and the blades swing open from the root to the spear |
| about 1.6 s | Fully grown |

- **Attacking while it is away:** it still comes out in 0.15 s, so hit timing did not change. It uses the same growth at speed, and the armour finishes just after.
- **Putting it away:** the blades fold first, then the arms slide back in, about 0.9 s in all.
- **No bounce:** the heaves slow down but never go backwards.
- **Where to tune:** the block under "The pull-out, in seconds" in `Myriad.luau`, and `bud` on each tail for the direction it first points.
- **Hook for effects and sound:** `Myriad.init` takes a callback with the stage (`swell`, `tear`, `spread`, `drip`, `retract`), the arm, position and whether an attack is rushing it. `Fx.grow` draws the blood.
- **Body pose:** `Poses.luau` only knew Motor6D joints, but the test avatar uses AnimationConstraint joints, so no combat body pose has been showing on it. The pull-out hunch (`Draw`) now works on both. The attack poses stay off on those avatars, because the moves were approved without them. Add them to `NEW_JOINT_POSES` to turn them on.

##### Pull-out polish (Dec 23)

![[kagune_myriad_growth_polish_night.jpg]]
![[kagune_myriad_growth_polish_day.jpg]]

Timing, size and damage are unchanged.

- **Bulge:** it was a smooth ball. Now nine cords of muscle cross over it and strain. As each arm tears through, its cords become the strands of flesh that stretch from the wound and snap.
- **Strands:** their pieces now line up with each other (they used to look like loose pins).
- **Pumping:** each heave sends a swelling along the raw muscle from the wound to the spear, fading as the armour closes.
- **Blood:** drops land on the ground behind you and fade after about 4 s (`Fx.bloodDrops`).
- **Stutter:** the first pull-out after joining froze for about 0.1 to 0.2 s while the engine built the kit's materials. `warmUp` in `Myriad.luau` now draws each piece about a pixel wide for 3 s after joining, so that cost falls in the loading period.

> **Keys changed since:** the kagune is on **1** and Q is a dash. See [[PvP and parry]].

### Q pulls the kagune out, and Marrow grows like wings (Dec 23)

Aaron's ask: no kagune popping out on a click. Q pulls it out, Q puts it away.

- **Q** (D-pad down, touch "Kagune") is the only thing that changes a player's `MarrowOut`. It stays out until Q, death or respawn. NPC attackers still pull theirs out by attacking and put it away after 6 s (`MARROW_LINGER`).
- **Away:** M1, E and R do nothing, checked on the client and the server ("sheathed").
- **Growing:** attacks wait for `MarrowReady`, 1.6 s after Q (`MarrowLash.DRAW_TIME`), so a click can't hurry it out. Q during the growth reverses it; Q during an attack puts it away when the attack ends.
- **G** only changes the form. If the kagune is out, the new form grows with its full animation.
- **Roll** is a tap of Shift (B on a gamepad) only; Q no longer rolls.
- **Marrow's growth** follows Myriad's beats: the back swells, the right tendril tears through at 0.24 s and the left at 0.38 s, rolled up and raw red. Three heaves push each one out while it unrolls, the braid thickens from the root, and the hook hardens to black last. Putting it away takes about 0.8 s. `growSpine()` in `Tendrils.luau` only shows less of the finished curve, so growing never bounces.

![[kagune_marrow_growth_back.jpg]]
![[kagune_marrow_growth_side.jpg]]

Checked in Studio with one player, both forms. Not checked: a second player's view, gamepad and touch buttons, and the EditableMesh version of the tendrils (off in the experience's settings, so the parts version is what shows).

### Block: hold F (Dec 23)

![[kagune_block_marrow.jpg]]
![[kagune_block_myriad.jpg]]

Aaron's ask: a block on F that looks like Carapace. Both forms have it, and only while the kagune is out. Every number is in `src/shared/Combat/Block.luau`.

- **Held:** the kagune closes round the body (0.12 s) and opens on release. Walk speed is 35%, with no attacks, sprint or roll. Q still puts the kagune away.
- **Front 200 degrees:** 25% damage, no stun, knockback or pull. A hit from behind lands in full and drops the block.
- **Guard:** 60 points. A blocked hit costs its unblocked damage, times 1.5 if heavy. It refills 12 a second, 1.5 s after the last blocked hit. At zero it breaks: 1.3 s stun, and no block until half is back.
- **Against Carapace (R, Myriad only):** Carapace is a timed 1 s guard that bursts for 10 when hit and has a 10 s cooldown. Block has neither.
- **For the HUD:** `Hud.setGuard(share, shown, broken)`; live values through `Block.guardOf` and `Block.isBroken`.

Checked in Studio with one player against a scripted attacker: both chains, Skewer and Undertow pulls, a hit from behind, guard break and refill, F held through growth, attacks and rolls, and death. Not checked: a second real player, touch, a real gamepad, and leaving the window with F held.

### Marrow v2: sculpted model with textures (Dec 23)

Aaron's ask: a better Blender model for the normal kagune, with texture on every part.

![[kagune_marrow_kit_day.jpg]]
![[kagune_marrow_kit_front.jpg]]
![[kagune_marrow_kit_growth.jpg]]
![[kagune_marrow_kit_strikes.jpg]]
![[kagune_marrow_kit_block.jpg]]
![[kagune_marrow_kit_night.jpg]]

Before, each tendril was about 90 plain ellipsoids with no texture. Now it is six textured meshes: a root, three braided cords, a neck and hook in one piece, and the torn wound on the back.

- **Build:** `python blender/marrow_kit.py <outdir>` (needs bpy, numpy, scipy, Pillow). Each part is sculpted at 0.5 to 1 million vertices and baked down to a light mesh. `marrow_preview.py` poses the result the way the game does. The looks are in `marrow_surface.py`.
- **Cost:** 11,410 triangles per tendril (root 2178, cord 1260 x3, hook 2860, wound 2592). Maps are 1024 px, the wound 512.
- **Textures:** colour, normal, roughness and glow on every part, and metalness on the hook. The glow map is the light in the clefts: faint by day, stronger at night, brightest while it grows. The hook is raw and glowing when new, black when hard, and keeps a faint ember at night.
- **Motion:** `MarrowKit.luau` puts the bones of each mesh on the same curve as before, so strikes, growth and block kept their timing and paths. The cords no longer spin on the spot, because they now come out of a solid root. They wring against each other instead, harder during a strike.
- **Pulse:** Roblox bones cannot scale. The root has two bones at each station, and pulling them apart widens it there.
- **Fallback:** without the templates in `ReplicatedStorage.Hollow.Combat.MarrowKit`, the old ellipsoid tendrils appear and the console says so.
- **To change a texture:** set every map on a new SurfaceAppearance, then parent it to the template, one part every 28 s. Studio limits texture pack uploads and only warns in the console.

Checked in Studio with one player: idle, growth, Q pressed again halfway through growth, M1, E, block, switching form with G, day and night. No script errors, about 60 fps. Not checked: a second player's view, phones, and several Marrow players at once.

| Part | model | color | normal | rough | glow | metal |
|---|---|---|---|---|---|---|
| Root | 100803360353237 | 125176919098740 | 77443918293244 | 111173195237665 | 124552918937175 | |
| Strand | 124972440453038 | 116522992490322 | 114271065919014 | 99064014808680 | 133319426955606 | |
| Hook | 75120956681451 | 84585273059005 | 106262807150329 | 126402005345435 | 74072415245851 | 93928443963513 |
| Wound | 117107651148394 | 81579698344674 | 87804878897620 | 104387583129662 | 91604358439302 | |

The Wound template needs a `Center` attribute, the middle of the mesh in the part's axes: (-0.0485, 0.1, -0.2245).

### Marrow v3: four arms (Dec 25)

Aaron asked for a four-armed default kagune, with every part detailed and textured. It is Hollow's own design, not a copy of an anime kagune: braided cords, bone spurs, and two kinds of tip.

![[kagune_marrow4_day.jpg]]
![[kagune_marrow4_close.jpg]]
![[kagune_marrow4_claws.jpg]]
![[kagune_marrow4_front.jpg]]

- **Upper pair:** leaves the shoulder blades, rises, ends in a barbed **hook**. **Lower pair:** leaves the small of the back, arches out past the hips, ends in a **fork** of two parting claws.
- **Detail is shape, not paint.** The muscle bundles, the grooves between them, the spurs, the horn's channels and barbs are in the game mesh. Vertex columns run along the bundles and wind with them (`columns`, `winding` in `blender/marrow_kit.py`), so grooves stay clean at few triangles. The baked maps add the fibres, veins, tendon and wear on top.
- Two rows of spurs on the root, because the mesh is not mirrored: one row faces the camera on the right arms, the other on the left arms.

| Part | Triangles | Model | Colour | Normal | Rough | Glow | Metal |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Root | 4512 | 115839834184176 | 87765530795675 | 131750774034976 | 118398025392942 | 119551665020248 | |
| Strand (x3) | 2320 | 119946164193264 | 99221121220031 | 71341029359663 | 73827283954609 | 102575902289474 | |
| Hook | 4720 | 120711402510778 | 101329062766046 | 125831352136094 | 106459297952322 | 71400095684073 | 98555577286044 |
| Fork | 4848 | 115772539780490 | 120443144462544 | 120465503535275 | 80621432907771 | 110950269482199 | 105778021544456 |

About 75k triangles for one player with all four arms and wounds (the two-armed one was about 23k). The wound is unchanged.

**Code** (`Tendrils.luau`): everything that differs between the arms is one row in `ARMS`: where it leaves the back, when it tears out, its curve, its place in the block.

- **Growth:** the arms tear out one after another (0.24 to 0.5 s) and are done within `DRAW_TIME`.
- **Attacks:** `MarrowLash` paths are still written for the upper pair. The lower arm of the same side follows 0.045 s later on a lower, wider line (`lowPath`). Damage, timing and hitboxes did not change.
- **Block:** the two arms of a side run in parallel, one above the other, so the cage now covers head to feet.
- `Tendrils.tip(model, "R" | "L")` still means the upper hooks, so the hit effects did not change.

![[kagune_marrow4_growth.jpg]]
![[kagune_marrow4_strikes.jpg]]
![[kagune_marrow4_block.jpg]]
![[kagune_marrow4_night.jpg]]

**Going back to two arms:** `ServerStorage.MarrowKit_two_arm_backup` in the place holds the old parts and the three old scripts. In git, revert the commit that added this section.

**Checked** in Studio with one player: growth, M1 chain (all four hits, 38 damage), Skewer, block, dash, switching to Myriad and Lantern Moth, day and night. No script errors, 60 fps (median 16.7 ms, p99 18.6 ms, idle). Not checked: phones, several Marrow players at once.

#### Calmer idle (Dec 24)

Aaron asked for subtler movement. Standing still, the hooks now drift about 1 stud instead of 3.5 and move at about a sixth of the speed. While walking they trail and wobble roughly 40% less. Strikes, growth and block are unchanged. To tune it: `IDLE_SWAY`, `IDLE_WRITHE` and `IDLE_PACE` near the top of `Tendrils.luau`.
