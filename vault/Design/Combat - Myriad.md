# Combat: Myriad

The three-tailed centipede. How it was built, and its moves: [[Combat - Marrow Lash]]. Sounds: [[Combat - Myriad sounds]].

Aaron found it dull next to the other kagune once they had their own effects (Dec 27). This pass changes how it looks. Moves, damage, timing and hitboxes are as they were.

![[myriad_light_night.jpg]]
*Shear and Drumbeat from the player's view, then Auger and Burrow.*

![[myriad_light_day.jpg]]
*The M1 chain by day.*

![[myriad_light_air_and_bristle.jpg]]
*Breach, Collapse, and Bristle twice.*

![[myriad_light_idle.jpg]]
*At rest.*

## The idea

Every kagune has its own element: Stormline is lightning, Bellwether is fire. Myriad's is **a liquid that hardens**. It is wet and wine-dark, sets into violet crystal with rose light inside, and shatters. Nothing is borrowed from the other kagune, and solid things grow, shrink or break. They don't fade like a picture.

## The body

- Beetle sheen on the armour, and rose light in the seams, the grooves of the blades and the veins of the spears.
- The light runs from the wound to the spear in slow pulses. A wind-up fills the whole tail with it, a hit makes it flash, then it drains.
- Mist and a small light at each spear, stronger during a wind-up.

## The effects (`MyriadFX`)

| Piece | What it is | Where |
|---|---|---|
| Ghost trail | a centipede of light that runs after each spear, then folds and breaks | every move with a trail, Carapace |
| Cut | a burning edge, a torn sheet of liquid, a hundred legs along the rim | Shear, Undertow, Breach, Collapse, Bristle |
| Thorns | crystal out of the road over roots of light; it stands, then shatters | Undertow, Auger, Breach, Collapse, Burrow, Bristle |
| Drill | three blades wound round a line | Drumbeat, Auger |
| Splash | heavy liquid, eight solid shapes one after another | hits, slams, the tails tearing out |
| Burst | a star of crystal, a splash, shards that bounce, drops that dry on the road | every hit |

## Where things are

- `CombatController/MyriadFX.luau`: the effects. `Myriad.luau`: `perform` says which move plays what; `HEAT_*`, `ARMOUR_DAY` and `ARMOUR_NIGHT` set the brightness.
- `ReplicatedStorage.Hollow.Combat.MyriadFxKit`: the effect meshes. `MyriadKit`: the body, with new surfaces.
- `ServerStorage.Combat_before_MyriadLight`: the kit and scripts from before this pass.
- Build: `blender/myriad_fx_kit.py` (effects), `blender/myriad_kit.py` (body), `tools/ui_art/myriad_mist.py` (mist). Results are in `blender/out/`; the effect textures have `Myriad` put in front of their names there.

Settings made in Studio, not in a script: the kit meshes have no `TextureID` (a leftover one turns neon grey). `EmissiveStrength` is 4 on crystal, 0.8 on `CutSheet` and 0.35 on `Splash1` to `Splash8`, whose surface colour is (0.58, 0.48, 0.56). An `EmissiveMaskContent` can only be set in Edit.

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
