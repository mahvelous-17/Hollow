# Player controller and camera

The runtime foundation every other system builds on. Full API: `docs/FOUNDATION.md` in the repo.

![[81_sprint_ingame.jpg]]
*Sprinting down the main street, camera centred behind the character.*

![[80_run_cycle_frames.jpg]]
*The earlier generated run (now only the fallback), one stride, 0.07 s apart, side and back view. Orange is the right side, blue the left.*

## The run
The run and sprint play a whole-body cycle animated by Roblox's own animators, legs included, read by asset id at startup (`CharacterController.Clips`). Aaron picked it, called Beast, over two calmer ones (they are in commit 92d69bf). Planted feet are held still on the ground. Do not add the branded packs.

![[82_beast_sprint_frames.jpg]]
*Sprint, side then back view.*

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
| Player motion is mostly made by hand from scratch in 3ds Max Biped, sometimes from motion capture | [Staff interview, machine translated](https://www.neogaf.com/threads/from-software-hiring-spree-continues-recruitment-page-interviews-with-18-employees-on-making-of-elden-ring-and-more.1638563/) | Walk, run, sprint and idle play human motion clips instead of sine formulas |
| Poses are exaggerated beyond what a real person does, and judged from the back view | Same interview | Swing is 20 to 40% bigger than the source, and checked from behind |
| Force comes from the waist, not only the upper body | [CGWORLD on the Demon Prince](https://cgworld.jp/regular/from2.html) | Hips lead; chest, then arms, follow on springs |
| Heavy strides, not quick ones | Our own observation, not sourced | About 2.9 steps a second at a run and 4 at a sprint, with airtime, a footstep sound, dust when sprinting and a slight camera dip on each landing |
| Committed starts, stops and rolls | Our own observation, not sourced | Slower acceleration and braking, a lean that overshoots and settles |

## Design choices
- Jog is 13 studs/s (about 4.5 m/s) so the city reads at street pace; sprint is 24. Running dry stops the sprint until you recover and press again.
- Feet are placed by code, so they never slide and they find kerbs and stairs.
- The server owns stamina, cooldowns and i-frames so PvP can't be cheated by editing the client.
