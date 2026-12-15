# Player controller and camera

The runtime foundation every other system builds on. Full API: `docs/FOUNDATION.md` in the repo.

![[56_player_camera_sprint.jpg]]
*Sprinting down the main street: over-the-shoulder camera, FOV opens up, slim stamina bar bottom centre, hunger meter bottom left.*

## Controls
| Key | Action |
| --- | --- |
| WASD | Walk |
| Left Shift (hold) | Sprint, uses stamina |
| Q | Dodge in the direction you move, or backstep. Costs stamina, short i-frames, red afterimages |
| Left Ctrl | Combat lock: mouse centred, character faces the camera |
| Mouse wheel | Zoom |

## Design choices
- Walk is a calm 13 studs/s (about 4.5 m/s) so the city reads at walking pace; sprint is 25. Running dry stops the sprint until you recover and press again, so a chase has real tension.
- The camera keeps Roblox's own input and wall handling and adds a cinematic layer: shoulder offset, sprint FOV, bob, lean into turns, shake and FOV punches that combat can call.
- The server owns stamina, cooldowns and dodge i-frames so PvP can't be cheated by editing the client.
- Shift lock is off because Shift is sprint; Ctrl gives the same aiming feel.
