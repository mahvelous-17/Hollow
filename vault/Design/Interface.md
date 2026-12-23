# Interface

The look: **black ink on the glass, bone lettering, glossy crimson**. Bars, tabs and washes are brush strokes; abilities are small paintings of the kagune itself. Red means health, the selected thing or danger, and nothing else.

![[ui_hud_fight.jpg]]

## Where things are
| Part | File |
| --- | --- |
| Colours, fonts, tween times | `src/client/Ui/Theme.luau` |
| Texture ids and cells | `src/client/Ui/Art.luau` |
| Bars, ability tiles, key caps, scaling | `src/client/Ui/Kit.luau` |
| The player's own character in a frame | `src/client/Ui/Portrait.luau` |
| Settings and shared state | `src/client/Ui/State.luau` |
| Health, food, money, suspicion, stamina | `Controllers/HUDController.luau` |
| Abilities, combo marks, guard bar | `Controllers/CombatController/Hud.luau` |
| Menu and its pages | `Controllers/MenuController/` |
| Touch buttons | `Controllers/TouchController.luau` |
| "Press E" prompts | `Controllers/PromptController.luau` |

## HUD
- Portrait of the live character in a ring of kagune, rank on the diamond.
- **Food empties.** The server still counts hunger up to 100; the bar shows what is left. The two ticks are where Hungry (60) and Starving (85) begin.
- Low health and starving pulse. Stamina and guard only show while in use.
- Ability tiles are dim while the kagune is away. A shade drains with the cooldown, and a splash marks it ready.

## Menu (M, D-pad right, or the touch button)
![[ui_menu_status.jpg]]
![[ui_menu_kagune_first_pass.jpg]]
*Kagune page, before the character on the right was framed smaller.*

Q/E or L1/R1 change page. The game keeps running behind it. To add a page: a line in `PAGES`, a builder in `Pages.luau`, and a word in `Art`.

Settings last for the session; saving them needs the DataStore layer.

## Phones
![[ui_phone_hud.jpg]]
![[ui_phone_menu.jpg]]
*844 x 390 simulated inside Studio, so still to be checked on a real phone. The pale square is where Roblox puts Jump.*

## Prompts
![[ui_prompt.jpg]]
Every `ProximityPrompt` gets this look by itself. Hunt prompts keep their own (attribute `HuntPrompt`).

## Rules worth keeping
- Sizes are points on a 1280 x 720 screen inside `Kit.root`, which scales them.
- **No visible button on the desktop HUD**: any visible `GuiButton` frees the mouse during shiftlock.
- `Path2D.Transparency` cannot be written by scripts; `Icons` fades by colour.
- Studio's capture tool leaves out `BillboardGui`s with `AlwaysOnTop`, so prompts look missing in its pictures.

## Making the art
`tools/ui_art`: `render.py` (Blender Cycles) renders the kagune, `compose.py` paints and packs the sheets, `kanji.py` letters the page words. Results are in `assets/ui`. The lettering font is Yuji Boku (SIL Open Font License).
