# First hunt and the Butcher

The prologue's second half. The player leaves the apartment starving, takes their first prey (or refuses to), and meets the Butcher. They are far too weak to fight him, so they run. Dead by Daylight is the model for the chase: tension from distance, sight lines and a few tools, not from health bars.

All characters, names, places and art are original.

## Flow
| Stage | What happens | Ends when |
| --- | --- | --- |
| **Scent** | Objective "You're starving. Follow the scent." A red particle trail leads from the apartment door into the shrine alley. Mabuchi glows faintly through walls. | The player uses "Approach" on Mabuchi. |
| **Encounter** | Mabuchi, a salaryman who missed the last train, sits on a beer crate with a konbini bag. He is kind to the player. The inner voice (italics) says what the hunger wants. Camera: over the shoulder, letterbox bars. | The player picks a card (keys 1 or 2). |
| **Choice: Give in** | Feed. Hunger -80, Morality -20, Suspicion +12 (a body is found in the morning). He stays in the alley. | -> Reveal (Fed) |
| **Choice: Hold it back** | Spare. Morality +20. He walks home. The player is still starving, so the inner voice picks up an older smell: the Butcher's larder behind the shrine. | -> Larder |
| **Larder** | Scent trail to a hanging gantry of wrapped bundles, flies, scraps. Hold E to feed: Hunger -40. | -> Reveal (Spared) |
| **Reveal** | Fed: he walks in from the alley mouth, backlit. "Small thing. Eating on my street." Spared: he drops off the railway deck next to the larder. "Thief. That one was mine." Low camera, stinger, roar. | -> Chase |
| **Chase** | Objective "RUN. Lose him, hide, or climb to the tracks." | Escape, lose him, or caught. |
| **Done** | `PrologueStage = "Done"`; `HuntOutcome` = Fed or Spared; `ButcherEncounter` = Escaped or Caught. | |

Striking Mabuchi with combat (Marrow Lash) before choosing counts as **Give in**. Once spared he holds an invisible ForceField, so the choice can't be undone by accident.

## The Butcher
An original antagonist. A hunched giant (1.45x scale, about 10 studs) whose face is a **meat scale**: a round dial with 0 to 90 ticks and 精肉 kg, the needle pinned past the maximum, the glass cracked, and one red eye glowing behind it. A rubber apron with old stains, a belt of meat hooks, and a bone cleaver that grows out of his right forearm with a faint red edge. He talks about weight. When he catches you he weighs you and lets you go: "Light. Far too light." That sets him up as a recurring threat who wants you fatter (stronger) first.

He can't be hurt in the prologue (invisible ForceField, which CombatService skips).

## Chase rules
- **Speed.** He runs at 21.5 studs/s. The player walks about 15 and sprints about 29 with the chase adrenaline (x1.15), so sprinting gains ground until stamina runs out. Running in a straight line loses. Loops win.
- **Hits.** Two hits and you're caught. A hit gives the player a 2 s speed burst (x1.55), and he stops for 2.6 s to wipe the blade, the classic DbD distance gift.
- **Lunge.** Inside 11 studs he lunges (x1.3 speed, 0.32 s wind-up). Dodge i-frames (`IFrameUntil`) beat the swing.
- **Barriers** (4, "Topple"). Drop one in his path: if he is under it he is stunned for 2.6 s. Otherwise he has to stop and break it (2.2 s). One use each.
- **Vaults** (3 low walls, "Vault"). The player vaults in 0.55 s. He vaults in 1.5 s.
- **Hides** (steel shed, open container, tarp tent). If he saw you go in, he pulls you out and that counts as caught. If he didn't, he walks past.
- **Sight.** Line of sight is a head-to-head raycast, 95 studs. Out of sight for 9 s, he searches the last known spot for 9 s, then gives up and leaves.
- **Terror radius.** A heartbeat starts at 64 studs and gets louder and faster as he closes. Chase music plays while he can see you.
- **Escape.** Climb the maintenance stair at the north fence to the platform by the tracks. The platform's bridge plate opens through the gap in the railway parapet (x 146..152) onto the south walkway. When you reach it he stops, says "I know your smell now, little thief.", and a southbound train is dispatched past the platform (`TrainService.dispatch("S", { passX = 150, passIn = 2.5 })`).

## Ground
`ServerStorage.HollowHuntGround` builds `Workspace._HeroLab.HuntGround`: the yard behind the shrine alley, between the apartment lot (west), the railway (north) and a warehouse (east). Every structure on it serves the chase loop:
- Two shipping containers make a figure-eight loop with barriers in both gaps. Container B is open at the east end (hide).
- A jungle-gym L of block walls with a vault window.
- A coin lot with two kei cars and a pay machine, separated from the yard by a short wall and a vault.
- The larder gantry by the fence, the steel shed hide, a tarp tent hide.
- A flickering flood pole and a caged warehouse lamp (tagged for HollowDayNight / HollowFlicker) for pools of light and dark.
- The escape stair along the north fence, signal lamp at the top.

Build: `require(game.ServerStorage.HollowHuntGround:Clone()).build(true)`, then `HollowZFight` until 0 pairs. It is idempotent (VERSION attribute).

## Files
- `src/shared/Hunt/HuntConfig.luau`: all tuning, text, sound and animation ids.
- `src/server/Services/HuntService/`: `init` (session state machine), `Ground` (barriers, vaults, hides, markers), `Victim` (Mabuchi), `Butcher` (rig and AI), `Deps` (foundation modules with fallbacks).
- `src/client/Controllers/HuntController.luau`: objective line, typewriter dialogue, choice cards, scent trail, custom prompts, heartbeat, chase music, camera shots, vault tween, vignette and red wash.
- `src/HollowHuntGround.lua`: the ground builder.

## Testing
On the server during Play, `local p = game.Players:GetPlayers()[1]`, then:
- `p:SetAttribute("HuntDebugStart", true)` starts a hunt (clear `HuntOutcome` first to run it again).
- In Studio only, `p:SetAttribute("HuntDebugAction", x)` steps it without input. `x` is `approach`, `feed`, `spare`, `scraps`, `strike` (hurts Mabuchi like a combat hit) or `barrier` (drops the next barrier).

Playtest on 15 Dec 2026, in short runs:
- Strike before choosing: feed branch, Hunger to 0, Morality -20, Suspicion +12, Butcher walks in from the alley, chase starts.
- Spare: Morality +20, Mabuchi walks home, scent to the larder, scraps Hunger -40, Butcher drops from the deck and lands in the yard.
- Chase: he closes 30 studs in about 2 s on open ground, hits, wipes, hits again, caught scene, respawn by the apartment, `ButcherEncounter = Caught`.
- Escape: reaching the platform ends the chase in under a second, `ButcherEncounter = Escaped`, the train is dispatched with no errors.
- No console warnings. 0 Z-fighting pairs involving the yard.

Screenshots: still to add. Studio's viewport wasn't rendering during this session, so captures timed out.

## Next
- Real animations for the Butcher (swing, wipe, weigh) once the rig is final.
- A second Butcher encounter in Chapter 1 that reads `ButcherEncounter` and `HuntOutcome`.
- A morning news beat that reads Suspicion from the body in the alley.
