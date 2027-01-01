# Aristocrat: five courses

Aristocrat is a duelist. Its moves work on one idea: **land different attacks and you are rewarded, repeat one and you start again.** Aaron picked this kit on Jan 1.

![[aristocrat_five_courses.jpg]]

## The rules

There are five plates, one for each kind of attack: M1 cuts, the M1 finisher, an air combo hit, Piercing Elegance, and a Palate that catches something. Landing a kind you have not served yet fills its plate. The same kind twice in a row clears them and starts again with that one. Blocked hits fill nothing. The plates go 12 s after the last one.

| Key | Move | What it does | Cooldown |
|---|---|---|---|
| M1 | the string | 6, 6, 8, then 12 (was 7, 7, 9, 14; lowered because the plates now add damage) | |
| E | Piercing Elegance | one long thrust, 12 | 6 s |
| R | Palate | a 0.35 s parry, from any side. Catch a hit and you cut back for 10 at once. Miss, and you can do nothing for 0.45 s | 7 s |
| Z | Sleight | drops your own swing before it lands, so that you can bait a block or parry and start another. Keeps your place in the M1 string, and keeps your plates if you drop a Carve | 5 s |
| X | Carve | the sword grows for one wide cut that breaks a block. Spends every plate: 8 damage and 11 studs with none, 18 damage and 19 studs with five | 9 s |
| V | Grand Banquet | for 8 s, each hit that differs from the one before lands a second cut for half its damage | full meter |

## The bar

![[aristocrat_course_bar.jpg]]

The bar is Aristocrat's own sword. The blade has five parts that never change place, each with its mark etched in: two cuts, a ring, an arrow up, two points, a cross. A part lights up when that kind has landed, so the ones still missing are plain to see. They waver in the last 3 s. Carve knocks the light out as slivers. The thin line under the blade is how long Grand Banquet still runs. The Carve button glows from three plates.

Each plate is heard a little higher than the one before, with its own sounds for all five, for clearing them and for spending them.

## Checked in Studio (Jan 1, one player against the sparring partner)

- The M1 string, air combo, Elegance and Palate each filled the right plate. Carve did 14 with three plates and 16 with four, and emptied them.
- Palate caught a lash with no damage taken, and the answer hit for 10.
- Sleight dropped Elegance and Carve with no hit. After a dropped M1 the string went on where it was.
- Grand Banquet: every different hit was followed by a second one for half.
- Myriad's Carapace still counters, Executioner's cuts and Reopen still work, and the F parry still works.

Not checked: two real players, a slow connection, phone buttons, Carve with all five plates in a real fight, Carve breaking a block. Claude cannot hear, so the mix needs Aaron's ear.

One to watch: during Grand Banquet a full M1 string, Elegance and a three-plate Carve add up to 87. `BANQUET_SHARE` is the number to lower.

## Where it is

Studio only for now; the code is not in this repository.

- Numbers: `ReplicatedStorage.Hollow.Combat.Courses` (plates, Palate, Carve, Banquet) and `AristocratMoves` (damage, cooldowns).
- Server: `CombatService.Course`. Poses: `AristocratPoses`. Cuts and glow: `CombatController.Aristocrat` and `AristocratFX`. Bar: `CombatController.CourseBar`. Sounds: `KaguneVoices`.
- Pictures: `tools/ui_art/aristocrat_courses.py` makes `assets/ui/HollowUiMoves6.png` (icons) and `assets/ui/HollowUiCourses.png` (bar).
- The scripts as they were before: `ServerStorage.Combat_before_AristocratCourses`.
