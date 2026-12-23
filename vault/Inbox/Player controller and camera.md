# Player controller and camera

The runtime foundation every other system builds on. Full API: `docs/FOUNDATION.md` in the repo.

![[81_sprint_ingame.jpg]]
*Sprinting down the main street, camera centred behind the character.*

## The run
Walk, run and sprint are recordings of real people from the Carnegie Mellon motion capture database, whole body, legs included (`tools/mocap`). Aaron turned down the generated run and a Roblox-made one ("Beast") before this. Two changes make it read as a person: every player gets human proportions (`Config.Body`), and speeds are ones a person can reach, 12 and 20 studs/s instead of 13 and 24.

![[82_mocap_sprint_frames.jpg]]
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
| Player motion is mostly made by hand from scratch in 3ds Max Biped, sometimes from motion capture | [Staff interview, machine translated](https://www.neogaf.com/threads/from-software-hiring-spree-continues-recruitment-page-interviews-with-18-employees-on-making-of-elden-ring-and-more.1638563/) | Walk, run and sprint are motion capture of real people |
| Poses are exaggerated beyond what a real person does, and judged from the back view | Same interview | Real swing size for now, checked from behind |
| Force comes from the waist, not only the upper body | [CGWORLD on the Demon Prince](https://cgworld.jp/regular/from2.html) | Hips lead; chest, then arms, follow on springs |
| Heavy strides, not quick ones | Our own observation, not sourced | About 2.9 steps a second at a run and 4 at a sprint, with airtime, a footstep sound, dust when sprinting and a slight camera dip on each landing |
| Committed starts, stops and rolls | Our own observation, not sourced | Slower acceleration and braking, a lean that overshoots and settles |

## Design choices
- Jog is 12 studs/s (about 4.2 m/s) so the city reads at street pace; sprint is 20. Running dry stops the sprint until you recover and press again.
- Feet are placed by code, so they never slide and they find kerbs and stairs.
- The server owns stamina, cooldowns and i-frames so PvP can't be cheated by editing the client.
