# Hollow runtime foundation


## Layout (repo -> Studio, Rojo rules)
| Repo | Studio |
| --- | --- |
| src/shared/ | ReplicatedStorage.Hollow (Folder) |
| src/server/ | ServerScriptService.Hollow (Folder) |
| src/server/Main.server.luau | ServerScriptService.Hollow.Main (the ONLY server Script) |
| src/server/Services/*.luau | ServerScriptService.Hollow.Services.* (ModuleScripts) |
| src/client/ | StarterPlayer.StarterPlayerScripts.Hollow (Folder) |
| src/client/Main.client.luau | ...Hollow.Main (the ONLY LocalScript) |
| src/client/Controllers/*.luau | ...Hollow.Controllers.* (ModuleScripts) |

- Main requires every ModuleScript directly inside Services (or Controllers), calls `.init()` on all of them, then `task.spawn(.start)` on all. Module order is not guaranteed, so only rely on other modules after init.
- A system with several files: `Services/HuntService/init.luau` (= the ModuleScript) + children. Shared helpers in `src/shared/<System>/`.
- The old city build scripts stay in `src/*.lua` (ServerStorage, run by hand). Not part of runtime.
- `.luau`, `--!strict`, tabs.

## Remotes: ReplicatedStorage.Hollow.Net
```lua
local Net = require(ReplicatedStorage.Hollow.Net)
local ev = Net.event("Combat", "Attack")   -- RemoteEvent at ReplicatedStorage.Hollow.Remotes.Combat.Attack
local fn = Net.func("Shop", "Buy")         -- RemoteFunction
Net.allow(player, "Combat.Attack", 8)      -- true if under 8 calls/second (server rate limit)
```
Server creates on first call; client waits for it. Validate every argument on the server.

## Player state (server-authoritative, mirrored to Player attributes)
Server: `local PlayerState = require(ServerScriptService.Hollow.Services.PlayerState)`
- `PlayerState.get(player, key)`, `.set(player, key, value)`, `.add(player, key, delta)` (clamped to range)
- `PlayerState.changed:Connect(function(player, key, new, old) end)`
Client/any side: `player:GetAttribute(key)` or `require(ReplicatedStorage.Hollow.StateKeys).observe(player, key, fn)`.

| Key | Range | Default | Meaning |
| --- | --- | --- | --- |
| Hunger | 0..100 | 20 | 0 = fed, 100 = starving |
| Morality | -100..100 | 0 | -100 ruthless, +100 compassionate |
| Suspicion | 0..100 | 0 | how much the authorities know |
| Stamina | 0..MaxStamina | 100 | sprint/dodge resource (Movement owns drain/regen) |
| MaxStamina | 50..300 | 100 | |
| Money | 0.. | 0 | yen |
| Rating | "E".."SSS" | "E" | public threat rating |
Adding a key = one line in `src/shared/StateKeys.luau`. Not persisted yet (DataStore comes later behind the same API).

## Movement (server API) : ServerScriptService.Hollow.Services.Movement
- `Movement.lock(player, reason, {move=true, jump=true, sprint=true, dodge=true})` (omit table = lock everything), `Movement.unlock(player, reason)`. Locks stack by reason.
- `Movement.setSpeed(player, reason, multiplier)` / `Movement.setSpeed(player, reason, nil)` to clear. Multipliers multiply (e.g. hunger slow, chase adrenaline).
- `Movement.spend(player, amount)`: takes stamina for something that lasts (flying). Returns false when it runs out.
- Replicated as Player attributes LockMove/LockJump/LockSprint/LockDodge (bool) and SpeedMult (number). The client controller obeys them.

## Character attributes (set on the SERVER only: client attribute writes never replicate)
| Attribute | Set by | Type |
| --- | --- | --- |
| Sprinting | Movement | bool |
| Dodging | Movement | bool, true for exactly the i-frames |
| DodgeKind, DodgeDir, DodgeStart | Movement | "Dash", "Roll" or "Backstep", world direction, server time |
| IFrameUntil | Movement | number, server time |
| Attacking | Combat | bool. Blocks sprint. A dodge or a block is allowed from RecoverAt on, and ends the attack |
| RecoverAt | Combat | number, server time: the attack can be cut short by a dash, roll or block from here. Ask `CharacterState.canDodge` |
| MarrowOut | Combat | bool. The kagune is out; for players only the 1 key changes it |
| MarrowReady | Combat | number, server time. Attacks work from here (it has finished growing) |
| Blocking | Combat | bool, true while F is held and the kagune is closed round the body. Hits from the front 200 degrees do a quarter |
| BlockGuard, BlockHitAt | Combat | guard strength left after the last blocked hit, and its server time. Read them through `Combat/Block.guardOf` (maximum `Block.STRENGTH`) |
| BlockBroken | Combat | bool, the guard was broken. Ask `Combat/Block.isBroken`: it can be raised again at half strength |
| Flight | FlightService | "Fly", "Glide" or nil. Lantern Moth only; ask `Combat/FlightRules` |
| Breakout | Combat | number 0..1, players only: fills with attacks taken. Full: the dash key while stunned by hits breaks out (`Combat.Breakout` remote) |
| StunnedUntil | Combat | number, server time. Blocks move, sprint, dodge |
| SafeUntil | PvPService | number, server time. Just spawned, or broke out of a long stun string: nothing hurts it. Counts as i-frames in `CharacterState.hasIFrames`. Ends at its first attack |
| Downed | DownService | bool. Beaten and lying on the ground: cannot act, cannot be hit. `CharacterState.isHelpless` is true for this and Devouring |
| DownUntil | DownService | number, server time: on their feet again by then |
| BeingDevoured / Devouring | DownService | bool, on the one who is down / on the one who devours them |
| CanBeDowned | NPC services | bool. Set it on an NPC so that a killing hit puts it down too |

Air combo: `performMove(model, "Rise", dir)` counts only as the fourth of a chain; if it lands, the next `"Lash"` is the form's Drop. A move with `launch` carries both up, one with `slam` throws the target down (`Combat/Push.hover`, `slam`, `fall`).

A move with `rush` travels (Nightdive): the client glides between `from` and `to`, and the server checks the lane up to `reach` from where it began. `Combat.Hit` carries `"slipped"` when someone dashed through the hit and the attacker was stunned.

NPC fighters: tag the model `HollowCombatant`, attack with `CombatService.performMove(model, kind, dir)`, block or parry with `CombatService.guard(model, on, tryParry)`. With the attribute `KaguneStays` the NPC sets `MarrowOut` itself. `Services.SparringService` is the example.

Player attributes from PvPService: `PvPSafe` (bool, in a story part: no PvP either way), `InFightUntil` (server time: in combat with a real player until then. Ask `Combat/PvP.inCombat(player)`, server or client; leaving before then is a loss), `Streak`. `Kills` and `Deaths` are PlayerState keys.
Time base everywhere: `workspace:GetServerTimeNow()`, never os.clock.
Helpers: `ReplicatedStorage.Hollow.CharacterState` -> `hasIFrames(char)`, `isStunned(char)`, `canAct(char)`.

### Going down and devouring
A hit from CombatService that would kill a player or an NPC puts them down instead (`CombatService.onLethal`, set by DownService). An NPC that must keep its own way of dying sets `CanBeDowned = false`; one that is down carries the tag `HollowDowned` and is anchored until it gets up. They get up by themselves (15 s after a player, 7 s after an NPC) with 30% health, unless another player devours them: B, 1.6 s once the kagune is out, stopped by any hit on the devourer. That kills, heals the devourer and gives them the win. Falls, trains, hunger, resetting and story parts (`PvPSafe`) still kill. Numbers and rules: shared `Combat/Downed`. Listen with `DownService.devoured:Connect(function(eater, victimModel, victimPlayer) end)`.
Remotes: `Down.Devour` (server to all: "start", "stop" or "done", eater, victim, seconds until the kagune is out) and `Down.Cancel` (the eater presses B again).
DownController poses the body through `Poses.after`, which runs after every other animation. Every kagune devours in its own way. A new form needs: `Feast = "Feast<Form>"` in its Kit, a move of that name in its Moves (`MarrowLash.feast(id, tendrils, low)`), the body in `DevourPoses`, and an entry in `Devours.Feasts` with the distance it stands at, the color of the light, and the beats with their sounds (`DevourAudio` plays them). Keep it free of blood and biting.

## Input (ContextActionService, names prefixed "Hollow_")
Taken by the controller: LeftShift / ButtonB (hold = sprint, tap = roll), L3 sprint, LeftControl / R3 shiftlock (press on, press off), LeftAlt lets the cursor out during shiftlock. The mouse is locked only while shiftlock is on; otherwise the cursor is free and holding the right button turns the camera. Mouse wheel = zoom.
Taken by combat: 1 / D-pad down pulls the kagune out and puts it away; attacks do nothing while it is away. Hold F / L1 / touch: block, only while it is out. F pressed just before a hit lands is a parry.

Taken by flight, only with the Lantern Moth: T / D-pad left / touch, and C (hold) to sink.
Taken by movement: Q / B / touch is the dash. Shift is sprint (hold) and roll (tap); on a gamepad sprint is L3 and there is no roll.
Taken by devouring: B (gamepad X), only while next to someone who is down. The tendril preview toggle is on K.

## Camera (client) : StarterPlayerScripts.Hollow.Controllers.CameraController
- `shake(intensity, duration)`, `punchFov(deltaDegrees, duration)`
- `setShiftLock(on)`, `isShiftLocked()`, `shiftLockChanged`, `getShiftLockYaw()` : shiftlock; the character faces where the camera looks. There is no target lock-on.
- `isReticleShown()` : true while the shiftlock icon is on screen (`ShiftlockIcon` draws it)
- `ShiftlockIcon.hit("light" | "heavy" | "kill" | "guard")` : the icon reacts to a hit the local player landed; CombatController calls it
- `setScripted(on)` : hands workspace.CurrentCamera to you (cutscenes, the train intro). Call setScripted(false) to give it back.
- `CameraController.ShoulderOffset` is tunable in Config.

## Config : ReplicatedStorage.Hollow.Config
All movement/camera numbers. Change tuning there, not in controllers.

## Studio etiquette
Only edit inside your own named modules. The foundation thread owns Main, Net, Config, StateKeys, CharacterState, Signal, Services.PlayerState, Services.Movement, Controllers.Character/Camera/HUD/Input.

## Getting code into Studio
There is no Rojo server running on the shared machine yet, so Studio is updated by hand or by Claude through the Studio MCP:
- Write the code in this repo first, then copy it into the matching Studio instance (same name, same place in the tree).
- Keep them identical. When Claude syncs, it compares byte length and a checksum of each Source against the repo file.
- If you install Rojo later: `rojo serve` with the `default.project.json` at the repo root. It only maps the three Hollow folders and ignores everything else (`$ignoreUnknownInstances`), so the city, props and other people's work are never touched.

## Movement feel (current numbers, see Config)
- `Controllers.CharacterController` owns speed and heading: Walk 7.5 (`StrollSpeed`), jog 13 with the kagune out (`WalkSpeed`), sprint 21 studs/s, with acceleration, braking and turn rates, so runs curve and turning back plants first. API: `dodged`, `isSprinting()`, `isDodging()`, `face(direction, seconds)`.
- Attacks move the player through `strike(aim, move, target)` and `endStrike()`: a slower walk plus one smooth glide into the hit. Do not set the root's velocity for an attack. Pushes on anyone go through `Combat/Push.apply(root, velocity, duration)`. Numbers and reasons: `vault/Design/Combat feel.md`.
- Sprint drains 14/s, regen 28/s after 0.9 s (1.6 s if you ran dry). Running dry stops the sprint until stamina reaches 35 and you press sprint again.
- Dash (Q): 18 stamina, 18 studs in 0.36 s, i-frames 0.2 s, cooldown 0.85 s. Any direction, forward if none is held, once per jump in the air (gravity still applies). It cuts an attack short from its cancel point, and an attack cuts the dash short after the i-frames. Numbers in `Config.Dodges`.
- Roll: 22 stamina, 12.5 studs in 0.72 s, i-frames 0.43 s. With no direction held it is a backstep (14 stamina, 6.5 studs, i-frames 0.24 s). No air dodge.
- Camera: centred behind the character, mouse always turns the view, drifts behind you slowly, FOV 66 -> 71 while sprinting. The cursor frees itself when a menu or button shows.
- StarterPlayer.EnableMouseLockOption is off because Shift is sprint.

## Body animation (client) : CharacterController.Locomotion
- Every client animates all nearby R15 players from replicated velocity and the Dodge attributes, through `Combat.Poses.before`, so attack poses stack on top.
- Everything is made by code: feet are placed first, then hips, chest, head and arms. Players keep their own avatar's body.
- Standing still plays the swaying clip in `CharacterController.Idle`. Aaron picked it: leave it exactly as it is.
- The walk, jog, sprint and backpedal are keyframed in Blender by `blender/run_anim.py`, which saves `blender/out/hollow_run.blend` and bakes 40 frames a stride into `CharacterController.Strides`. Change the keys there and run it again, or edit the .blend by hand and run it with `-- --bake`. `Locomotion` mixes jog and sprint by speed, uses the backpedal when moving away from where the character faces and its upper body for sidesteps, keeps the feet on the ground and adds lean. The chest hangs on a spring, so it follows starts, stops and turns a moment late.
- Each landing calls `footfall`: a step sound, dust when sprinting, and `Locomotion.onStep(weight, side)`, which drives `CameraController.footfall`. The stock `Running` loop is muted.

## Not done yet (next steps)
- Rolls, jumps, strafing and backpedalling are still formula driven, not human motion clips.
- DataStore persistence behind `PlayerState` (same API).
- Server-side speed sanity check (anti-cheat) once combat is in.
