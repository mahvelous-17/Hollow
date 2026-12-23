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
