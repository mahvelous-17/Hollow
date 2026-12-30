# Player controller and camera

The runtime foundation every other system builds on. Full API: `docs/FOUNDATION.md` in the repo.

![[81_sprint_ingame.jpg]]
*Sprinting down the main street, camera centred behind the character.*

## Walk, jog and sprint
Aaron asked on 30 December 2026 for normal movement to be a walk, not a jog, and for both to look less robotic from the front.

| Pace | Speed | When |
| --- | --- | --- |
| Walk | 7.5 studs/s | Always, while the kagune is away |
| Jog | 13 studs/s | While the kagune is out, so fights keep their speed |
| Sprint | 21 studs/s | Holding Left Shift |

The walk is its own Blender animation: the heel lands first and the feet stay low. In all three the feet now land under the body and swing out around the standing leg, the hips tilt, the trunk leans over the standing leg and the front elbow opens outward. **The feet must match the ground.** The walk was first 7 studs/s, and Aaron saw the animation going faster than the body. Measured in game, the feet held the ground at 7 but skidded back at about 10.5 as they pushed off, because each foot turned about the ankle. A walking foot now turns about its heel or ball, so the sole stays put. After any change to walking speed, check that a planted foot moves back at the speed the body moves forward.

**Calm steps.** Aaron found the walk rushed at 1.7 strides a second and again at 1.3. It now takes 1.1 long strides a second at 7.5 studs/s, with a smaller arm swing, less shoulder turn and bounce, and an almost upright body. To reach that far, both feet leave the ground for a moment between steps, too low to notice. Slowing the steps further needs a lower walking speed.

![[106_calm_walk.jpg]]

The reasons and measurements are in [[Walking and running from the front]].

![[103_walk_and_sprint_front.jpg]]

## The run
The base is the first Elden Ring version (23 December 2026) with a new run. The idle is the swaying one Aaron picked, which shifts weight from foot to foot (`CharacterController/Idle.luau`); leave it untouched. Motion capture, a Roblox-made run ("Beast"), human proportions and the stock Roblox run were all turned down.

Aaron asked for the feel of Project Slayers. We stepped through [gameplay footage](https://www.youtube.com/watch?v=qJeguw_ghow) frame by frame and keyed our own poses from what makes it read as anime; none of its animation files are used.

**Second version, 30 December 2026.** Aaron said the first one reminded him of the Roblox robot animation pack. The causes were elbows folded to about 90°, a deliberate pause at both ends of every arm swing, a head held perfectly still, almost no bounce and two arms that mirrored each other exactly. Don't bring those back. What the jog and sprint do now:

- **Long, loose arms.** Elbows bend 12 to 56°, most when the arm is in front. At sprint the back arm goes up to shoulder height and the front one reaches forward.
- **Never pausing.** Each arm is one continuous swing, with the elbow and hand trailing a little behind the shoulder (`pendulum` in `blender/run_anim.py`).
- **Lean of 34° at sprint, 11° at a jog,** eyes up.
- **Shoulders twist** 23° each way at sprint and 15° at a jog.
- **More bounce,** and the head follows the chest a moment late.
- **No two strides alike:** each arm's swing varies slightly on its own.

![[102_natural_run.jpg]]

The jump and roll were smoothed to match. In a jump the arms open gradually from take-off to landing instead of snapping out at the top, and they stay lower. The roll used to stand up and then duck again, because the back stayed curled after the hips had finished turning; it now uncurls as the turn ends.

Keep hip tilt small, the feet off the midline and the arms from crossing the chest. Aaron said the run looked girly when it did the opposite. Sprint is 21 studs/s, because at 24 the legs blur.

**Always check the front too.** The first pass was only looked at from the side and behind, and from the front it looked odd: both arms stuck out sideways, the body rocked left and right because the lean turned with the shoulders, and the legs were straight posts. Now the arms stay close, the lean always points straight ahead, the knees lift higher and turn out 7°.

![[84_run_front_side_back.jpg]]

**Moving while shiftlocked.** Backward and sideways used to run on the old code-made walk, with the feet close together and the hips rolling, which Aaron called girly. Now going backward plays its own Blender backpedal: low, feet wide, chest square to the camera's view, fists up. Sidesteps first turned only the hips. On 28 December 2026 Aaron asked for the whole body to walk the way the key points with the head still facing straight ahead, so now the body comes round fully (hips 90° for a pure sidestep, chest a little less so the neck isn't at its limit) and plays the normal jog that way. Backward stays a backpedal, because the head can't face ahead on a body turned round; back-left and back-right angle that backpedal 45°. Attacking, blocking, being stunned, rolling and flying square the body up again. It is visual only: the root part still faces the camera, so aim and block direction are unchanged. Kagunes turn with the back they grow from. Code: `turnBody` in `Locomotion`.

![[100_strafe_whole_body.jpg]]

**The relaxed jog.** On 28 December 2026 Aaron asked for a more relaxed, human walk with less bent arms. The arms now hang long and swing loosely (elbows 13 to 33°, they were 54 to 104°), the body stands more upright, the shoulders twist less and the feet lift lower. The backpedal's hands dropped from a fists-up guard too. This is now the pace with the kagune out.

![[101_relaxed_walk.jpg]]

Aaron wants animations made in Blender. The walk, jog, sprint and backpedal now are: 11 foot poses and 10 arm poses a stride, 40 baked frames, on a rig of the classic avatar body (`blender/run_anim.py`, `blender/out/hollow_run.blend`).

## Shiftlock
Aaron had the automatic target lock-on removed on 23 December 2026 and asked for a normal shiftlock with our own icon. The character faces wherever the camera looks and the view sits over the right shoulder. Sprint only works forward; sideways and backward stay at a walk, or a jog with the kagune out. It survives a respawn. It is on Left Ctrl because Shift is sprint and roll. The mouse is locked only while shiftlock is on: Aaron didn't like it being locked all the time.

The icon is a wet, slit-pupilled eye with bone lids, ringed by four braided kagune tendrils that end in bone hooks, so it matches the Marrow Lash and the HUD. It is about 27 pixels wide, sculpted and rendered in Blender (`blender/shiftlock_icon.py`), uploaded as one picture sheet and moved by `ShiftlockIcon`. Aaron turned down two line drawings as too basic and wanted it realistic, and found a first render with plain bone talons better but not there yet. The iris leads the camera as you turn, wanders a little when you stand still, and snaps dead ahead on a hit. It blinks every few seconds, and hides while a menu is open or Left Alt frees the cursor.

![[88_shiftlock_icon_render.jpg]]

It reacts to every hit you land, on the same frame as the hit effect: the tendrils fly out in a spin and light up blood red, then snap shut a touch too far and settle, the pupil goes wide, and red streaks tear out behind it. A finisher throws them further with fuller streaks, and a kill adds a red shock ring. The finisher had a white ring too, but Aaron didn't like it. Quick hits in a row make it grow a little. A blocked hit only makes the eye flinch, with no red. A miss does nothing.

![[87_shiftlock_icon_hits.jpg]]

To change the art, edit and run the script, upload `assets/ui/shiftlock_atlas.png` as an Image, and put the new id in `SHEET` in `ShiftlockIcon`.

## Controls
| Key | Action |
| --- | --- |
| WASD | Walk, or jog with the kagune out |
| Left Shift (hold) | Sprint, uses stamina |
| Left Shift (tap) or Q | Roll in the direction you move, backstep when standing still |
| Left Ctrl | Shiftlock on or off |
| Right mouse (hold) | Turn the camera when shiftlock is off |
| Left Alt | Let the cursor out during shiftlock |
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
- Walk is 7.5 studs/s, jog 13 (about 4.5 m/s) and sprint 21. Running dry stops the sprint until you recover and press again.
- The server owns stamina, cooldowns and i-frames so PvP can't be cheated by editing the client.
