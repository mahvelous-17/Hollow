--!strict
-- ReplicatedStorage.Hollow.Hunt.HuntConfig
-- Tuning, text and sound ids for the prologue's first hunt and the Butcher chase.
-- Design note: vault/Design/First hunt and the Butcher.md
-- All world positions live as marker parts in Workspace._HeroLab.HuntGround.Markers (built by
-- ServerStorage.HollowHuntGround), so the hunt can move without touching code.

local C = {}

C.GroundPath = { "_HeroLab", "HuntGround" } -- under Workspace

-- Story numbers (PlayerState keys from the foundation contract)
C.Feed = {
	KillHunger = -80, -- feeding on the salaryman: fully fed
	KillMorality = -20,
	KillSuspicion = 12, -- a body is found in the morning
	ScrapsHunger = -40, -- scavenging the Butcher's leftovers: half fed
	SpareMorality = 20,
}

-- The Butcher. Speeds are studs/s. His chase speed follows the player's movement config
-- (ReplicatedStorage.Hollow.Config.Movement, read live): with the chase adrenaline (x1.15) he is
-- a little faster than your jog and about three quarters of your sprint (jog 13 / sprint 25 gives
-- ~16.4 to 21.5), so managing stamina, loops, barriers and line-of-sight breaks is the escape.
-- ChaseSpeedMin/Max/Ratio are the fallback if that config is missing.
C.Butcher = {
	WalkSpeed = 9,
	ChaseSprintRatio = 0.74, -- x your adrenaline sprint: his top chase speed (also x your observed top speed)
	ChaseJogRatio = 1.1, -- x your adrenaline jog: his floor if you only jog for a long time
	ChaseSpeedMin = 21.5,
	ChaseSpeedMax = 21.5,
	ChaseSpeedRatio = 0.85, -- fallback: x the player's observed top speed, clamped to min..max
	LungeRange = 11,
	LungeBoost = 1.3,
	LungeTime = 0.55,
	HitRange = 6.5,
	WindUp = 0.32,
	WipeTime = 2.6, -- after a hit he stops to wipe the blade (gives the player distance)
	HitsToCatch = 2,
	StunTime = 2.6, -- a barrier dropped on him
	BreakTime = 2.2, -- breaking a dropped barrier
	VaultTime = 1.5, -- he vaults slowly
	SightRange = 95,
	TerrorRadius = 64, -- heartbeat starts here (client)
	LoseAfter = 9, -- seconds without line of sight before he starts searching
	SearchTime = 9, -- seconds of searching before he gives up
	Scale = 1.45,
	RepathInterval = 0.35,
	Tick = 0.1,
}

C.Player = {
	ChaseSpeedMult = 1.15, -- adrenaline during the chase (Movement.setSpeed "Chase")
	HitBurstMult = 1.55, -- speed burst after being hit
	HitBurstTime = 2.0,
	VaultTime = 0.55,
	InteractRange = 9,
}

C.Stages = {
	Idle = "Idle",
	Scent = "Scent",
	Encounter = "Encounter",
	Larder = "Larder",
	Reveal = "Reveal",
	Chase = "Chase",
	Done = "Done",
}

C.Objectives = {
	Scent = "You're starving. Follow the scent.",
	Larder = "There's another smell. Older. Follow it behind the shrine.",
	LarderFeed = "Feed on the scraps.",
	Chase = "RUN. Lose him, hide, or climb to the tracks.",
	Hidden = "Stay still. Don't breathe.",
	Escaped = "You got away.",
	Caught = "He let you live. For now.",
}

-- Dialogue. speaker "" = the player's inner voice (shown in italics).
C.Victim = {
	Name = "Mabuchi",
	Title = "a salaryman who missed the last train",
	Encounter = {
		{ speaker = "Mabuchi", text = "Ah... sorry, sorry. I'll get out of your way. Just needed some air." },
		{ speaker = "", text = "His pulse. I can hear it from here." },
		{ speaker = "Mabuchi", text = "You alright, kid? You look pale. Want some of my yakitori? It's cold, but..." },
		{ speaker = "", text = "The smell of it makes me gag. The smell of HIM makes my mouth water." },
		{ speaker = "", text = "One more step and I won't be able to stop." },
	},
	Choices = {
		{ id = "feed", label = "Give in", hint = "Feed on him." },
		{ id = "spare", label = "Hold it back", hint = "Tell him to go home." },
	},
	FedLines = {
		{ speaker = "", text = "..." },
		{ speaker = "", text = "It's quiet now. The hunger is quiet." },
		{ speaker = "", text = "Footsteps. Heavy ones. Behind me." },
	},
	SparedLines = {
		{ speaker = "", text = "Go home. Now. Don't look back." },
		{ speaker = "Mabuchi", text = "...Right. Home. Thanks, kid. Get some sleep, yeah?" },
		{ speaker = "", text = "There's another smell. Older. Dead meat, somewhere behind the shrine." },
	},
}

C.ButcherLines = {
	RevealFed = {
		{ speaker = "???", text = "Small thing. Eating on my street." },
		{ speaker = "???", text = "Let me weigh you." },
	},
	RevealSpared = {
		{ speaker = "???", text = "Thief. That one was mine." },
		{ speaker = "???", text = "Let me weigh you." },
	},
	Escaped = { speaker = "The Butcher", text = "I know your smell now, little thief." },
	Caught = {
		{ speaker = "The Butcher", text = "..." },
		{ speaker = "The Butcher", text = "Light. Far too light." },
		{ speaker = "The Butcher", text = "Eat. Grow heavy. I'll come back for you when you're worth the knife." },
	},
}

-- Sounds: Roblox-licensed library audio (APM Music / Pro Sound Effects), safe for any experience.
C.Sounds = {
	Heartbeat = "rbxassetid://9043365842",
	ChaseMusic = "rbxassetid://9045941696",
	Stinger = "rbxassetid://9047014561",
	Growl = "rbxassetid://9113980319",
	Hit = "rbxassetid://9113525391",
	BarrierDrop = "rbxassetid://9114036511",
	BarrierBreak = "rbxassetid://9120837304",
	Feed = "rbxassetid://9113525391",
}

-- Roblox's own R15 animations (public, usable in any experience)
C.Anims = {
	Idle = "rbxassetid://507766388",
	Walk = "rbxassetid://507777826",
	Run = "rbxassetid://507767714",
	Sit = "rbxassetid://2506281703",
	Slash = "rbxassetid://522635514",
}

return C
