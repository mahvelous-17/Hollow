# Prologue: smoother cutscenes and Blender small props (Dec 23)

Asked for: "fix the animation for the beginning with all the cutscenes, it's a bit choppy, and a lot of the models are too basic like the clock. Utilise Blender to the max for small items."

## Why it was choppy, and the fixes
| Cause | Fix |
|---|---|
| Trains read `GetServerTimeNow()` and moved on Heartbeat, out of step with the camera | `TrainController` keeps a smoothed clock (offset from `os.clock`, nudged 1%/frame, snaps only past 0.25 s) and moves trains in `BindToRenderStep("HollowTrains", Camera-2)` |
| Rattle used `math.random` every frame (buzzing) | Smooth `math.noise` per part |
| Room shake fired 0.15 s pulses that throbbed | Overlapping 0.5 s pulses |
| Wake-up glances were `task.wait` tween loops | `IntroController` camera rig on `BindToRenderStep("HollowIntroCam", Camera+10)`: critically damped springs for look, FOV and shake amplitude, slow breathing, layered noise shake |
| Assets streamed in during the cutscene (hitches) | `preload()` behind the opening black (max 6 s): Unit302, train model, sounds |
| Hunt shots were one-off tweens to fixed points, then a hard cut back | New `CutsceneCamera` module: over-shoulder two-shot recomputed every frame with springs; `release()` glides back to the gameplay pose |

`HuntController` (built by the first-hunt thread, PR 6) was patched **in Studio only**: `shot()` calls `CutsceneCamera.follow(focus, {low, time})` and `releaseShot()` calls `CutsceneCamera.release(0.6)`, both behind a `pcall(require)` so it still works without the module. Copy that into PR 6 when it merges.

`Settings.AUTO_START` is still **false** (wake-up off for playtesting). Set it to `true` to see the opening.

## Blender small props
Script: `blender/hollow_props302.py` → `blender/out/hollow_props302.glb` (runs with Blender or the `bpy` pip module).
Each prop is one mesh with one material: a 64×64 colour-swatch palette, faces UV'd to their swatch. Sizes 1:1 with the unbuilt apartment (Studio scales it 1.40×). No brands or logos.

| Prop | Tris |
|---|---|
| Wall clock (bezel, 12 real-mesh numerals, 60 minute ticks, hands at 2:45, red seconds hand) | 6,056 |
| Cup noodles, lid peeled (noodles, broth, curled foil lid) / sealed | 1,352 / 856 |
| Disposable chopsticks with paper sleeve | 52 |
| Phone, books stack, mug of cold coffee, ashtray with butts | 176 / 480 / 440 / 352 |
| Trash bags (lumpy, knotted, tie) large / small | 772 each |
| Sneakers pair, closed umbrella, round ceiling light with pull cord | 888 / 576 / 1,420 |

![[props302-blender-all.png]]
![[props302-blender-clock.png]]

### In the place (Dec 23)
Imported with Studio's **File > Import** (one Model, uploaded to Roblox under the owner's account), templates kept in `ReplicatedStorage.HollowProps.Small`. `src/HollowApartmentSmallProps.lua` (ServerStorage) swaps the Unit302 primitives for them: Clock (+ hands), 3 cup noodles (2 eaten, 1 sealed, bands removed), chopsticks, phone, 2 trash bags, sneakers (one pair for the two block shoes), umbrella (keeps its lean), ceiling light (keeps `RoomLight` PointLight; old PullCord removed) and adds a mug and ashtray on the low table and a book stack by the window. Swapped meshes keep the primitive's name, tags (`HollowRattle`) and children. Attribute `SmallPropsUpgraded` on Unit302. `HollowZFight` scan: 0 pairs. Run it after the apartment is built and scaled (it scales the props by 1.40 itself). The importer already turns glTF fronts to Roblox -Z, so `FRONT_YAW = 0`.

![[props302-studio-clock.jpg]]
![[props302-studio-table.jpg]]
![[props302-studio-entry.jpg]]

### Playtest (Dec 23, AUTO_START on for one run, then back to false)
Wake-up ran with the new movement thread's camera: 480 frames in 8 s (median 16.7 ms, p95 17.6 ms), largest camera turn 2.8° per frame during a glance, camera handed back to Custom at the end. No errors from the prologue scripts (the console noise is EditableImage texture warnings from other systems).

![[prologue-wakeup-props-playtest.jpg]]

## Hunt scene shots: playtest and fixes (Dec 23)
Played encounter → feed → Butcher reveal → caught with the Studio QA hooks (`HuntDebugStart`, `HuntDebugAction`). Motion was already smooth (60 fps, no judder), but the framing had three problems, now fixed in `CutsceneCamera`:
- **Camera inside bushes and walls** in the narrow shrine alley → the shot position is raycast from the player and pulled in front of anything solid (invisible zones ignored); if that pulls it in, it cranes up over the shoulder instead.
- **Player's own hat, hair or kagune hiding the other character** → if the line from the camera to the focus passes near the player's head, the player's body is ghosted (`LocalTransparencyModifier` 0.6, restored on release). Raycast-hit parts are faded too.
- **Whip-pans** (up to 55° per frame when the Butcher steps out behind the player) → the look now springs by angle (slerp), so it can't swing through the aim point, and a change of more than 100° is a clean cut instead of a pan.
After the fixes: two deliberate cuts in the whole sequence and no other frame turning more than 5°. The wide two-shot sits further back and to the side (5.6 back, 3 right, 1.3 up) and aims 72% of the way to the focus.

![[hunt-encounter-shot.jpg]]
![[hunt-reveal-shot.jpg]]

- **Butcher hidden behind a utility pole** in the reveal → each frame the two-shot checks it can see the focus (head or body); if not, it switches to the other shoulder, then to a higher angle, and stays on the side that works. Retested: the Butcher is in clear view, the turn never goes above 2.4° per frame outside the two deliberate cuts.

## Recheck with the human-proportions body (Dec 23)

The movement work raised HipHeight 2.0 → 2.5, made the head smaller and higher, and set jog 12 / sprint 20 (chase sprint 23). Replayed the wake-up and the hunt with it.

- **Spawn:** the old SpawnPoint put the taller rig on the low table. Moved to (5.57, y3 + 2.6, 18.86), facing the fridge (yaw 25°), in `src/HollowApartment.lua`. Player now stands on the floor.
- **Hand-back camera:** the follow camera kept the pillow-level pitch and looked straight up from the floor. `IntroController` now sets an over-the-shoulder pose (7 studs back, 2.8 up) right before switching to `Custom`.
- **Hunt:** approach, encounter, feed and reveal all ran; shot framing reads head positions live, so nothing needed re-aiming.
- **Chase timing (Studio only, hunt thread's file):** `HuntConfig` ChaseSpeedMin 16, ChaseSpeedMax 19.5, ChaseSpeedRatio 0.82 (was 21.5 / 21.5 / 0.85), so the Butcher stays at about 80% of the new sprint. Committed on this branch with the hunt files (Dec 23).

![[prologue-handback-new-body.jpg]]

**Update (Dec 23, later):** the movement work was rolled back (players keep their own avatar size, jog 13, sprint 25). The Butcher's chase speed is back to 21.5 (ratio 0.85), the value tuned for sprint 25. The floor spawn spot and the hand-back camera pose stay: neither depends on body size (the old spot was already on the table after the 1.4x apartment scale).

**Follow the player's body and speed (Dec 23):** so the opening survives future movement changes:
- `PrologueService.placeInApartment` raycasts to the floor under SpawnPoint and stands the root at floor + HipHeight + half the root (R15; R6 adds the 2-stud legs), so any avatar size lands on the floor.
- The Butcher reads `ReplicatedStorage.Hollow.Config.Movement` (WalkSpeed, SprintSpeed) live. His chase speed is your observed top speed x `ChaseSprintRatio` 0.74, clamped between your adrenaline jog x `ChaseJogRatio` 1.1 and your adrenaline sprint x 0.74 (jog 13 / sprint 25 gives 16.4 to 21.5). Old fixed numbers remain as a fallback.
- The hand-back camera pose was already relative to the player's root.
- Playtest with a classic avatar (HipHeight 2.0): spawn on Room.Floor, camera 10° down behind the player, Butcher chase 21.1 at the start, easing down while the player stood still.
