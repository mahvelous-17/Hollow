# Combat: Myriad

The three-tailed centipede. How it was built, and its moves: [[Combat - Marrow Lash]]. Sounds: [[Combat - Myriad sounds]].

Aaron found it dull next to the other kagune once they had their own effects (Dec 27). This pass changes how it looks. Moves, damage, timing and hitboxes are as they were.

![[myriad_light_night.jpg]]
*Shear and Drumbeat from the player's view, then Auger and Burrow (the first version, with a ghost centipede on every swing).*

![[myriad_light_day.jpg]]
*The M1 chain by day.*

![[myriad_light_air_and_bristle.jpg]]
*Breach, Collapse, and Bristle twice.*

![[myriad_light_idle.jpg]]
*At rest.*

## Less centipede, more spikes (Dec 30)

Aaron liked the spikes that come up on a hit, but the ghost centipede was a bit too much.

- Normal swings leave a slim streak of light with crystal splinters along it instead of the ghost.
- The ghost is left on Burrow only, at half its size and gone sooner.
- The hundred legs on the rim of a cut are now six crystal teeth, and Carapace winds streaks round the body.
- Every hit also brings spikes up under the target.

![[myriad_streaks_day.jpg]]
*Shear, Drumbeat, Breach and Collapse now.*

![[myriad_streaks_night.jpg]]
*Burrow, Shear and Drumbeat by night.*

**A bug found on the way:** the first use of an effect came out with parts missing, because the engine lets go of a mesh that is nowhere in the world and needs about a quarter of a second to load it again. `MyriadFX` now keeps one of each shape behind the camera. Bellwether's and Stormline's effect meshes may have the same problem; that has not been checked.

## The idea

Every kagune has its own element: Stormline is lightning, Bellwether is fire. Myriad's is **a liquid that hardens**. It is wet and wine-dark, sets into violet crystal with rose light inside, and shatters. Nothing is borrowed from the other kagune, and solid things grow, shrink or break. They don't fade like a picture.

## The body

- Beetle sheen on the armour, and rose light in the seams, the grooves of the blades and the veins of the spears.
- The light runs from the wound to the spear in slow pulses. A wind-up fills the whole tail with it, a hit makes it flash, then it drains.
- Mist and a small light at each spear, stronger during a wind-up.

## The effects (`MyriadFX`)

| Piece | What it is | Where |
|---|---|---|
| Streak | a thin line of light after the spear, with crystal splinters that stand a moment and fall | every move with a trail, Carapace |
| Ghost trail | a centipede of light that runs after each spear, then folds and breaks | Burrow only |
| Cut | a burning edge, a torn sheet of liquid, crystal teeth along the rim | Shear, Undertow, Breach, Collapse, Bristle |
| Thorns | crystal out of the road over roots of light; it stands, then shatters | every hit; Undertow, Auger, Breach, Collapse, Burrow, Bristle |
| Drill | three blades wound round a line | Drumbeat, Auger |
| Splash | heavy liquid, eight solid shapes one after another | hits, slams, the tails tearing out |
| Burst | a star of crystal, a splash, shards that bounce, drops that dry on the road | every hit |

## Where things are

- `CombatController/MyriadFX.luau`: the effects. `Myriad.luau`: `perform` says which move plays what; `HEAT_*`, `ARMOUR_DAY` and `ARMOUR_NIGHT` set the brightness.
- `ReplicatedStorage.Hollow.Combat.MyriadFxKit`: the effect meshes. `MyriadKit`: the body, with new surfaces.
- `ServerStorage.Combat_before_MyriadLight`: the kit and scripts from before this pass.
- Build: `blender/myriad_fx_kit.py` (effects), `blender/myriad_kit.py` (body), `tools/ui_art/myriad_mist.py` (mist). Results are in `blender/out/`; the effect textures have `Myriad` put in front of their names there.

Settings made in Studio, not in a script: the kit meshes have no `TextureID` (a leftover one turns neon grey). `EmissiveStrength` is 4 on crystal, 0.8 on `CutSheet` and 0.35 on `Splash1` to `Splash8`, whose surface colour is (0.58, 0.48, 0.56). An `EmissiveMaskContent` can only be set in Edit. `CutComb` is in the kit but no longer used.

| Asset | Id |
|---|---|
| Effect meshes | 82888546820294 |
| Mist | 90981995617520 |
| Crystal color, normal, rough, metal, glow | 100759827006195, 129594300872690, 76501980285110, 121563694965766, 88142649222575 |
| Liquid color, normal, rough, glow | 99125884208574, 109978599306358, 103632300294893, 109769499758934 |
| Plate color, glow, metal | 94462533172314, 120261748004737, 104123110559282 |
| Blade color, glow | 121584942760876, 104259108115471 |
| Spike color, glow | 96992855480064, 124247373789530 |
| Spear color, glow | 101127584958018, 105503839005748 |
| Flesh color | 111687281767258 |

## Checked

In a Studio play test, by night and by day: the M1 chain, Burrow, Carapace, and putting the kagune away. Breach, Collapse and Bristle were played on a dummy at night. About 59 fps through six seconds of attacks without a pause, against 60 at rest, and no errors from these scripts. Stormline looks as it did.

Not checked: two real players, a phone, and the air combo done by a player's own jump.

## Five abilities (Dec 30)

Aaron picked these five from a page of options. He likes crystal, the road breaking and the counter; he turned down ghosts, spins, dashes, grabs, cages and spears from the sky.

| Key | Gamepad | Move | What it does | Damage | Cooldown |
| --- | --- | --- | --- | --- | --- |
| E | Y | Burrow | the jaw under the nearest target, now with a crystal flower and broken road | as before | as before |
| R | L2 | Carapace | the counter; the shell is now crystal, and bursts into rays | as before | as before |
| Z | R1 | Splinter | a 44 degree fan of needles, 26 studs, that stay in for 3 s | 4 | 9 s |
| Z again | R1 | Shatter | every needle goes off, stuns 0.8 s | 7 | none |
| X | X | Fracture | breaks a block at once, lifts 40 | 12 | 12 s |
| V | D-pad left | Ten Thousand Thorns | two waves down a lane 14 wide and 44 long | 12 + 24 | a full meter |

- **Meter:** 100 damage dealt fills it. Damage to NPCs and damage taken count half (`PvP.ULTIMATE`). The ultimate does not fill itself.
- **Armour:** for the first 1.25 s of the ultimate, light hits hurt but do not stop it. Heavy hits do.
- **Adding abilities to another kagune:** give its kit `Third`, `Fourth` or `Ultimate` in `Combat/Kits`. Keys, HUD tiles, touch buttons and the server follow the kit. Each move needs an icon of its own name in `Ui/Art`; Myriad's come from `tools/ui_art/myriad_icons.py`.
- **Move fields new for this:** `far`, `fan`, `pins`, `follow`, `pinned`, `breaks`, `armour` (see `Combat/MarrowLash`).
- **Seen while tuning:** tall crystal goes black at night once the flash fades, so a steady light stays with it (`MyriadFX.flare(..., true)`). The tails swing out wide in the ultimate, or they hide the second wave.

![[myriad5_splinter.jpg]]
![[myriad5_shatter.jpg]]
![[myriad5_fracture.jpg]]
![[myriad5_thorns.jpg]]
![[myriad5_thorns_side.jpg]]
![[myriad5_carapace.jpg]]
![[myriad5_burrow.jpg]]
![[myriad5_hud.jpg]]
