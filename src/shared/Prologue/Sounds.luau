--!strict
-- Audio used by the prologue, trains, hunger and atmosphere. Prefer Roblox-licensed libraries
-- (ProSoundEffects / APM) so the ids stay public. Swap ids here only.
local Sounds = {
	TrainRumble = "rbxassetid://9118773471", -- PSE: commuter train ride, constant whine + hum (loop)
	RainLoop = "rbxassetid://5911952995", -- seamless rain loop
	CityNight = "rbxassetid://9112759541", -- PSE: city night ambience, distant traffic wash (loop)
	Dread = "rbxassetid://1837172508", -- APM: low dread bed
	Heartbeat = "rbxassetid://9043365842", -- APM: heartbeat 96 bpm (loop)
	FluoroBuzz = "rbxassetid://9112823813", -- PSE: light bulb buzz (loop)
	StomachGrowl = "rbxassetid://824923766",
	Retch = "rbxassetid://9120445392", -- PSE: vocal gag, choking
	Distant = {
		"rbxassetid://8678449977", -- dog barking, distant
		"rbxassetid://9116799814", -- PSE: huge steel ronk
		"rbxassetid://9126147789", -- PSE: sheet metal creak
	},
}
return Sounds
