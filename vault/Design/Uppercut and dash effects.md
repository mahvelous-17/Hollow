# Uppercut and dash effects

The uppercut was a ring of thirty white lines and the dash was faint dust. Both now use sheets of burning cloth, modelled in Blender and lit in the colour of the kagune.

![[surge_before_after.jpg]]
![[surge_colours.jpg]]

## What you see
- **Uppercut:** tongues flick out of a cracked road, torn sheets wind up round both fighters and climb with them, two rings of squeezed air drop away under the one who struck, and mist, splinters and bits of the road are dragged up after them. About half a second.
- **Dash:** sheets drawn off the shoulders and heels, as long as the way covered so far. They let go of the body and are burnt away. A low fan and dust where the foot pushed off, and one torn ring.
- **Bellwether** keeps its pixel fire: the plume it had for the uppercut, and two small streams off the heels for the dash.
- **Ratchet** is gold, and red in Redline. Omen is black with a pale edge. With no kagune out a dash is only pale air.

No timing, damage or distance was changed.

## Where it lives
| | |
|---|---|
| Code | `src/movement/SurgeFX.luau`, in the place under `CombatController.SurgeFX` |
| Shapes and pictures | `blender/movement/surge_fx.py`, in the place `ReplicatedStorage.Hollow.Combat.SurgeFxKit` |
| Uppercut hook | `CombatController`, `impactAt`, `if move.launch`: `SurgeFX.rise(attacker, victim, move.hitstop)` in place of `Fx.airRing(...)` |
| Dash hook | `CharacterController.Locomotion`, `dashFx`: `SurgeFX.dash(rig.model, dir, rig.grounded, rig.stand)` in place of the first `kickDust` |
| Start | `CombatController.init`, after `WoundFX.init`: `SurgeFX.init(fxFolder, require(script:WaitForChild("BellwetherFX")))` |
| The scripts before this | `ServerStorage.Combat_before_SurgeFX` |

Assets: meshes 78583909118253, strand 126503835831806, burnt strands 133454826026672, 77295600165737, 95198057542089, glow 92620872082611, crack 98841449706262, its glow 107079273609511.

## What we learned
- **A picture made of straight streaks is still a row of lines**, whatever shape it is put on. It needs a whole body, filaments that wander and cross, and a torn back edge.
- **Emission is multiplied by the colour map and the tint.** A dark body does not glow at all, so at night only its bright threads were left: lines again. Keep the darkest part of the cloth near a third of full, and give it some of the glow.
- **The view goes up with an uppercut.** Anything left on the road is out of sight after a tenth of a second, and anything round the victim alone is hidden behind the attacker and the kagune.
- **A sheet does not show for about its first fifth of a second**, and a part that is taken out of the world and put back starts over. Draw one of each at its real size, far too clear to see, when the game starts, and park them far away after that.
- Tuning is at the top of `SurgeFX`: `TONES` for the colours, `HEAT` for the brightness, `CLIMB` for how far the sheets follow the rise. `Workspace.HollowFxTimeScale` slows it down for a look.
