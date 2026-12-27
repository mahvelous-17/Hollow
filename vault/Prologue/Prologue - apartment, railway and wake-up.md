---
tags: [hollow, prologue, milestone-001]
---

# Prologue: apartment 302, the railway and the wake-up

Workstream 2 of Milestone 001. The first minute of the game: the player wakes in a cramped apartment at night, a train shakes the room, their stomach growls, and they head out hungry. The hunt (workstream 4) starts the moment they step outside.

## Where it is
All in the polished `_HeroLab` street (Studio), under `Workspace._HeroLab.Prologue`.

| Thing | World position | Notes |
| --- | --- | --- |
| Apartment "コーポ霧野" (Corpo Kirino) | x 34..68, z -1300..-1269 | Empty north-side lot of the hero street, 25 studs west of the shrine alley |
| Unit 302 | 3F east unit, floor y 21.15 | The only furnished interior. Spawn marker `Markers.SpawnPoint` |
| Street exit | about (65, 1, -1305) | Bottom of the steel stair on the east side |
| Elevated railway | deck x -640..640, z -1256..-1230, top y 23 | Two tracks: S z -1248 (west->east), N z -1238 (east->west) |
| Rail backdrop | z -1250..-1210 north of the tracks | Mid-rise silhouettes so the window view is never empty |
| Train template | `ReplicatedStorage.HollowProps.Train` | 4 cars, stainless with an original deep-teal band |

## Building design (why it looks like this)
- **Typology:** a 1990s 4-storey RC *apaato*: open-air corridor (外廊下) on the street side, steel switchback stair bolted to the side, balconies on the back. This is the cheapest kind of Tokyo rental and right for a nobody who lives alone ([[22 Building typology catalog for Hollow]]).
- **Street side reads as "homes, not shops":** steel doors with number plates, electricity meters, frosted kitchen/bath windows with steel grilles (面格子), bicycles under the corridor, mailboxes under the stair.
- **Back faces the tracks** 12 studs away. Balconies carry AC units and laundry; ~40% of curtains are lit, warm with one TV-blue, never in a regular pattern ([[11 Windows and fake interiors]], [[23 Anti-repetition rules]]).
- **Unit 302 is a real 1K**: genkan step-down, unit bath (closed), kitchen strip, small fridge and washer, sliding glass partition, then a 6-mat room with a pipe bed under the window, low table with empty noodle cups, TV on standby, clothes rack, trash bags waiting for collection day. Ceiling ~2.7 m.
- **Light:** the ceiling lamp is off. The room is lit by a cold spill through the window, a very low warm fill so it never goes pure black, and passing trains: every car side carries a SurfaceLight, so lit train windows sweep across the ceiling.
- Corridor and stair lights are cool fluorescent and kept dim (they overexposed at first). The one outside 302, one on 201 and the 3F stair landing flicker (`HollowFlicker`).

## Railway
- Concrete deck with deep edge girders, parapets, galvanised maintenance walkways (walkable), slab track with sleepers near the lab, catenary gantries every 40 studs, red warning lamps (`HollowBlink`).
- A gap in the south parapet at x 146..152 is reserved for the hunt thread's maintenance stair (escape route in the Butcher chase).
- **Trains cost no network.** The timetable is deterministic (`Hollow.Prologue.Rail`): one train every 80 s, alternating tracks, ~62 studs/s. Server and clients compute the same positions from server time. Scripted trains: `TrainService.dispatch("S", { passX = 150, passIn = 2.5 })`.
- Standing on a track when a train comes = 60 damage and thrown off. Walkways are safe.
- Near a train: rumble (3D sound on the middle car), camera shake, and props tagged `HollowRattle` jitter.

## The wake-up (about 25 s)
1. Black. `02:45` in red. Rain on the glass.
2. Eyes open on the ceiling (two slow blinks), breathing sway.
3. A train approaches on the near track; light sweeps the room, everything rattles, the eyes drift to the window.
4. It passes. Silence. The stomach growls (HUD hunger pulse). "...Hungry." "When did I last eat?"
5. Fade, control returns. Objective **Find something to eat**.
6. The fridge has only human food: it smells of rot, the body rejects it (gag, green-tinted vision). Hunger gets slightly worse. Objective **Go outside**.
7. Leaving the building footprint sets `PrologueStage = "Outside"`; the hunt takes over.

## Hunger (basic)
- `Hunger` lives in PlayerState (0 fed .. 100 starving). Wake-up sets 72.
- +3 per minute while awake. >= 60: growls every 35-70 s. >= 85: 0.85x speed, heartbeat, desaturated vision with a pulsing red edge. 100: health drains slowly to a floor of 20, never kills.
- Human food never helps. Feeding is `PlayerState.add(player, "Hunger", -n)` from the hunt.

## Atmosphere
- Fog thickens (Atmosphere density 0.46, blue-grey haze) only during the prologue night, then eases back to the place's own settings. Exposure is untouched so the city keeps its brighter look.
- Sound: rain (muffled indoors by a roof raycast), distant city bed, a low dread drone during the prologue, fluorescent buzz on the nearest flickering lamp, and rare far-off sounds (dog, metal) at night.

## Hooks for other threads
- `Player:GetAttribute("PrologueStage")`: "Intro" -> "Apartment" -> "Outside" (this thread), then "Hunt" / "Chase" / "Done" (hunt thread).
- `PrologueService.stageChanged:Connect(function(player, stage) end)` on the server.
- Set `workspace:SetAttribute("HollowSkipIntro", true)` in Studio to skip the wake-up while testing other systems.

## Files
- Builders (Studio command bar): `src/HollowApartment.lua`, `src/HollowRailway.lua` (ServerStorage).
- Runtime: `src/server/Services/{PrologueService,HungerService,TrainService,DoorService}.luau`, `src/client/Controllers/{IntroController,TrainController,HungerController,AtmosphereController,InteriorCameraController}.luau`, `src/shared/Prologue/{Rail,Settings,Sounds}.luau`.

## Screenshots (Studio, Dec 2026)
![[prologue-apartment-street.jpg]]
*Corpo Kirino from the hero street: open corridors, unit plates, steel stair.*

![[prologue-rear-railway.jpg]]
*Rear balconies facing the elevated line.*

![[prologue-room-302.jpg]]
*Unit 302: futon bed, low table with cup noodles, TV, curtains.*

![[prologue-wakeup-ceiling.jpg]]
*Wake-up camera on the bed, looking at the ceiling while the train comes.*

![[prologue-fridge-beat.jpg]]
*Fridge beat: human food smells of rot.*

![[prologue-outside-night.jpg]]
*Stepping outside at 02:45: the hunt starts here.*

## Playtest notes (Dec 15)
- Verified: wake-up plays and hands control back, fridge opens and the beat runs, hunger 72 -> 78 (fridge +3, drain), stage reaches "Outside", prologue fog on (density 0.46), all 11 sound ids load.
- Growl clip is a 24 s take of several growls; HungerController plays 3.2 s of it.
- Fixed: the wake-up hides every other ScreenGui (HUD, combat bar, hunger FX) through `HUDController.setVisible` plus a generic hide/restore, and brings back only what it hid.
- Fixed: tight interiors. Any part tagged `HollowTightInterior` caps the camera zoom (attribute `MaxZoom`, default 7) while the player stands in it; unit 302 has one (`Markers.Interior302`). Leaving restores the zoom range. `InteriorCameraController` only touches `CameraMaxZoomDistance`.

![[prologue-room-302-camera.jpg]]
*Third-person camera inside unit 302 with the interior zoom cap.*

## Scale-up and mesh furniture (Dec 15, evening)
- Aaron found the 1:1 building far too small and the furniture too basic.
- The building is now built at 1:1 and then scaled by **1.40** about its front-bottom-centre, moved to x 38.7 (`HollowApartment.SCALE / PLACE / finish`). Storeys are now ~12.6 studs, unit 302 is ~18.5 x 30 studs with a ~11-stud ceiling, and the roof is at ~66 studs, closer to the 80-stud towers.
- 1.40 is the limit of the lot: railway parapet at z -1256.6 behind, the zakkyo's rear stair at x 18.5 to the west, the hunt area at x 68 to the east. **The bar tower that stood on x 16..28 is parked in `ServerStorage._Parked`** (Aaron approved). Light ranges scale with the building. Z-fight 0, no overlaps with railway, hunt area or neighbours.
- Unit 302 furniture is now AI-generated meshes (original, no logos) kept in `ReplicatedStorage.HollowProps.Interior`: Bed, LowTable, TVSet, Kitchen, Washer, Rack, Fridge (body/door/microwave), Cushion, WallAC. `src/HollowApartmentProps.lua` swaps them in before scaling; templates are stored axis-aligned with their front on -Z. The fridge keeps its block parts as invisible hit boxes so the prompt and the swing still work; `DoorMesh` swings with them.
- Interior camera cap for unit 302 is now 10 studs.
