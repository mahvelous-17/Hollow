# Player controller and camera

The runtime foundation every other system builds on. Full API: `docs/FOUNDATION.md` in the repo.

![[81_sprint_ingame.jpg]]
*Sprinting down the main street, camera centred behind the character.*

## The run
The base is the first Elden Ring version (23 December 2026) with a new run. The idle is the swaying one Aaron picked, which shifts weight from foot to foot (`CharacterController/Idle.luau`); leave it untouched. Motion capture, a Roblox-made run ("Beast"), human proportions and the stock Roblox run were all turned down.

What changed in the run: the body leans into it, the feet land shoulder-wide under the body and push off far behind, the knee drives forward, and the fists drive straight ahead with the elbows out. Keep the hips square and level, the heel kick low and the arms from crossing the chest: Aaron said the run looked girly when they did the opposite. Sprint is 21 studs/s, because at 24 the legs blur.

Aaron wants animations made in Blender. The jog and sprint now are: 11 foot poses and 10 arm poses a stride, 40 baked frames, on a rig of the classic avatar body (`blender/run_anim.py`, `blender/out/hollow_run.blend`).

![[82_run_frames.jpg]]
*Sprinting, left to right: from behind on top, from the side below.*

## Controls
| Key | Action |
| --- | --- |
| WASD | Run |
| Left Shift (hold) | Sprint, uses stamina |
| Left Shift (tap) or Q | Roll in the direction you move, backstep when standing still |
| Left Ctrl or middle mouse | Lock on to a target; flick the mouse to switch |
| Left Alt | Free the cursor |
| Mouse wheel | Zoom |

## How FromSoftware animates, and what we took
| What they do | Source | In Hollow |
| --- | --- | --- |
| Player motion is mostly made by hand from scratch in 3ds Max Biped, sometimes from motion capture | [Staff interview, machine translated](https://www.neogaf.com/threads/from-software-hiring-spree-continues-recruitment-page-interviews-with-18-employees-on-making-of-elden-ring-and-more.1638563/) | The run is keyframed in Blender; motion capture was turned down |
| Poses are exaggerated beyond what a real person does, and judged from the back view | Same interview | Not used now |
| Force comes from the waist, not only the upper body | [CGWORLD on the Demon Prince](https://cgworld.jp/regular/from2.html) | Hips lead; chest, then arms, follow a moment later |
| Heavy strides, not quick ones | Our own observation, not sourced | Not used now |
| Committed starts, stops and rolls | Our own observation, not sourced | Slower acceleration and braking, a lean that overshoots and settles |

## Design choices
- Jog is 13 studs/s (about 4.5 m/s) so the city reads at street pace; sprint is 21. Running dry stops the sprint until you recover and press again.
- The server owns stamina, cooldowns and i-frames so PvP can't be cheated by editing the client.
