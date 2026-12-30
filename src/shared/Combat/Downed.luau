--!strict
--[[
	Going down and being devoured. A hit that would kill a player or an NPC puts them on the ground instead.
	They lie there, cannot act and cannot be hurt, and get up again after a while, unless another
	player devours them with the kagune (B): that is what kills. Every number is here. DownService applies the
	rules; DownController draws them.

	Character attributes, set by DownService:
	  Downed        bool    lying on the ground, until getting up has finished
	  DownUntil     number  server time: on their feet again by then. They start to rise RISE_TIME earlier
	  BeingDevoured bool    on the one who is down
	  Devouring     bool    on the one who eats
	  CanBeDowned   bool    set this to false on an NPC that must not go down (it has its own way to die)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local CharacterState = require(Hollow:WaitForChild("CharacterState"))
local PvP = require(script.Parent:WaitForChild("PvP"))

local Downed = {
	DOWN_TIME = 15, -- seconds on the ground, put there by a player
	DOWN_TIME_NPC = 7, -- or by an NPC
	RISE_TIME = 0.9, -- the last part of it: too late to be devoured
	RISE_HEALTH = 0.3, -- share of full health
	RISE_SAFE = 3, -- seconds of safety after it (SafeUntil, ends at their first attack)

	DEVOUR_TIME = 1.6, -- once the kagune is out. The beats in Devours are timed to it
	REACH = 8, -- studs
	LEASH = 12, -- further apart than this it stops
	SAVED = 4, -- interrupted: at least this long until they are up
	HEAL = 0.35, -- what the devourer gains: share of full health
	FOOD = 40, -- and hunger, from players only
}

function Downed.isDown(char: Model?): boolean
	return char ~= nil and char:GetAttribute("Downed") == true
end

--- Seconds until someone who is down is on their feet.
function Downed.left(char: Model): number
	local t = char:GetAttribute("DownUntil")
	return if type(t) == "number" then math.max(t - CharacterState.now(), 0) else 0
end

function Downed.gap(a: Model, b: Model): number
	local ra, rb = a:FindFirstChild("HumanoidRootPart") :: BasePart?, b:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if ra and rb then (ra.Position - rb.Position).Magnitude else math.huge
end

--- Whether `eater` may start to devour `victim` now.
function Downed.mayDevour(eater: Model, victim: Model): boolean
	return eater ~= victim
		and Downed.isDown(victim)
		and victim:GetAttribute("BeingDevoured") ~= true
		and Downed.left(victim) > Downed.RISE_TIME
		and CharacterState.canAct(eater)
		and eater:GetAttribute("Flight") == nil
		and Players:GetPlayerFromCharacter(eater) ~= nil
		and PvP.mayFight(eater, victim)
		and Downed.gap(eater, victim) <= Downed.REACH + 2 -- a little for lag
end

return Downed
