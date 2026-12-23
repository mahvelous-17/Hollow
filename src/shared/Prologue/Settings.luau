--!strict
-- Tuning for the prologue (wake-up, hunger, atmosphere). Change numbers here, not in the controllers.
-- Set workspace attribute "HollowSkipIntro" = true in Studio to skip the wake-up during other tests.
local Settings = {}

-- OFF while the game is being playtested (Aaron, Dec 18): players spawn straight into the city with no
-- wake-up, no apartment spawn and no prologue fog. Everything is still here; set to true to bring it back.
Settings.AUTO_START = false -- start the wake-up on a player's first spawn
Settings.START_HUNGER = 72 -- the player wakes up already hungry
Settings.NIGHT_CLOCK = 2.75 -- 02:45, local ClockTime while the prologue runs
Settings.INTRO_TIMEOUT = 60 -- server advances to "Apartment" if the client never reports back

-- stages owned by this thread; the hunt thread continues from "Outside" ("Hunt", "Chase", "Done")
Settings.STAGES = { "Intro", "Apartment", "Outside" }

-- hunger (0 = fed, 100 = starving), see HungerService
Settings.HUNGER = {
	DRAIN_PER_MIN = 3.0, -- +3 per minute while awake
	TICK = 5, -- seconds between server ticks
	HUNGRY = 60, -- growls start
	STARVING = 85, -- slowed, heartbeat, vision pulses
	SLOW_MULT = 0.85,
	STARVE_DAMAGE = 2, -- health per tick at 100 ...
	STARVE_FLOOR = 20, -- ... but never below this health
	HUMAN_FOOD = 3, -- eating human food makes it worse
}

return Settings
