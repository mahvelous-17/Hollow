--!strict
--[[
	Who may fly. Flight belongs to the Lantern Moth: its wings carry you while they are out.
	The server decides with this (Services.FlightService); the client asks the same question
	first, so that take-off is instant. Speeds and costs are in Config.Flight.

	The character attribute Flight is "Fly" (the wings beat), "Glide" (they only hold you, sinking
	until you land) or nil.
]]

local CharacterState = require(script.Parent.Parent:WaitForChild("CharacterState"))
local Kits = require(script.Parent:WaitForChild("Kits"))
local PvP = require(script.Parent:WaitForChild("PvP"))

local FlightRules = {}

export type Mode = "Fly" | "Glide"

--- Whether the wings can hold this character in the air right now. A hit, a block (they close
--- round the body) or putting them away drops you. `player` adds the locks of cutscenes and talks.
function FlightRules.mayFly(char: Model?, player: Player?): boolean
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.Health <= 0 or hum.Sit then
		return false
	end
	return Kits.of(char) == Kits.Lantern
		and Kits.readyIn(char, CharacterState.now()) == 0
		and char:GetAttribute("Blocking") ~= true
		and not CharacterState.isStunned(char)
		and not (player and player:GetAttribute("LockMove") == true)
end

--- Whether the wings may beat. In combat with another player they may not: no take-off, and a
--- flight already under way becomes a glide down.
function FlightRules.mayBeat(player: Player): boolean
	return not PvP.inCombat(player)
end

function FlightRules.modeOf(char: Model): Mode?
	local mode = char:GetAttribute("Flight")
	return if mode == "Fly" or mode == "Glide" then mode :: Mode else nil
end

return FlightRules
