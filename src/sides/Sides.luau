--!strict
--[[
	The two sides of the city. Every player is one or the other: a ghoul, or a Warden who hunts them.
	The server owns the choice (SideService); it is PlayerState "Side", mirrored to the Player attribute.
	"None" means that the player has not chosen yet: they can hurt nobody and nobody can hurt them.

	Studio: set the workspace attribute HollowSkipSide to "Ghoul" or "Warden" to start as that
	without being asked.
]]

local Players = game:GetService("Players")

export type Side = "None" | "Ghoul" | "Warden"

local Sides = {
	ALL = { "Ghoul", "Warden" },
	CHANGE_WAIT = 60, -- seconds between two changes
	ARMED = true, -- the Wardens have a weapon: Ratchet (Combat/Kits)
	WEAPON = "Ratchet", -- their form, in place of a kagune
}

--- Why a change was refused, for the player.
Sides.REASONS = {
	fight = "You can't change sides in a fight.",
	busy = "Not right now. Try again in a moment.",
	wait = "You changed sides a moment ago.",
} :: { [string]: string }

function Sides.isSide(v: any): boolean
	return v == "Ghoul" or v == "Warden"
end

function Sides.of(player: Player?): Side
	local v = player and player:GetAttribute("Side")
	return if Sides.isSide(v) then v :: any else "None"
end

function Sides.isWarden(model: Model?): boolean
	return model ~= nil and Sides.of(Players:GetPlayerFromCharacter(model)) == "Warden"
end

--- Whether two players may hurt each other. Wardens stand together; ghouls trust nobody.
function Sides.mayFight(a: Player, b: Player): boolean
	local x, y = Sides.of(a), Sides.of(b)
	return x ~= "None" and y ~= "None" and not (x == "Warden" and y == "Warden")
end

return Sides
