# Player controller and camera

The runtime foundation every other system builds on. Full API: `docs/FOUNDATION.md` in the repo.

![[81_sprint_ingame.jpg]]
*Sprinting down the main street, camera centred behind the character.*

## The run
Back to square one on 23 December 2026. Aaron turned down a generated run, a Roblox-made one ("Beast") and motion capture with human proportions; the last looked worse than the original. Players now have their own body and Roblox animations again, at the original 13 and 25 studs/s.

One small thing sits on top: weight. The body leans into starts, stops and turns, and the chest and arms arrive a moment late. Build from here in small steps, each approved before the next.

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
| Player motion is mostly made by hand from scratch in 3ds Max Biped, sometimes from motion capture | [Staff interview, machine translated](https://www.neogaf.com/threads/from-software-hiring-spree-continues-recruitment-page-interviews-with-18-employees-on-making-of-elden-ring-and-more.1638563/) | Not used now: hand-made and captured runs were both turned down |
| Poses are exaggerated beyond what a real person does, and judged from the back view | Same interview | Not used now |
| Force comes from the waist, not only the upper body | [CGWORLD on the Demon Prince](https://cgworld.jp/regular/from2.html) | Hips lead; chest, then arms, follow a moment later |
| Heavy strides, not quick ones | Our own observation, not sourced | Not used now |
| Committed starts, stops and rolls | Our own observation, not sourced | Slower acceleration and braking, a lean that overshoots and settles |

## Design choices
- Jog is 13 studs/s (about 4.5 m/s) so the city reads at street pace; sprint is 25. Running dry stops the sprint until you recover and press again.
- The server owns stamina, cooldowns and i-frames so PvP can't be cheated by editing the client.
