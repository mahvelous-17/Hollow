--!strict
--[[
	Which moves each kagune form has, and the one place to look a move up by id.
	Inputs are the same for every form ("Lash" = M1, "Skewer" = E, "Guard" = R); the
	form a character wears decides what they do.
]]

local Players = game:GetService("Players")

local BellwetherMoves = require(script.Parent:WaitForChild("BellwetherMoves"))
local LanternMoves = require(script.Parent:WaitForChild("LanternMoves"))
local MarrowLash = require(script.Parent:WaitForChild("MarrowLash"))
local MyriadMoves = require(script.Parent:WaitForChild("MyriadMoves"))
local StormlineMoves = require(script.Parent:WaitForChild("StormlineMoves"))

-- Rise and Drop: the air combo (MarrowLash.AIR_TIME). Feast: how it devours (Devours)
export type Kit = { name: string, chain: { string }, Rise: string, Drop: string, Feast: string, Skewer: string, Guard: string?, flies: boolean?, lash: string? }

local Kits = {}

Kits.Marrow = { name = MarrowLash.ABILITY_NAME, chain = MarrowLash.LASH_CHAIN, Rise = "Uproot", Drop = "Hammerfall", Feast = "FeastMarrow", Skewer = "Skewer" } :: Kit
Kits.Myriad = { name = "Myriad", chain = MyriadMoves.CHAIN, Rise = "Breach", Drop = "Collapse", Feast = "FeastMyriad", Skewer = "Burrow", Guard = "Carapace" } :: Kit
-- burning wings
Kits.Lantern = { name = "Lantern Moth", chain = LanternMoves.CHAIN, Rise = "Updraft", Drop = "Cinderfall", Feast = "FeastLantern", Skewer = "Nightdive", flies = true } :: Kit

-- the chimera: two ram-headed arms and a biting serpent. Slow to start, heavy to take
Kits.Bellwether = { name = "Bellwether", chain = BellwetherMoves.CHAIN, Rise = "Upheave", Drop = "Felling", Feast = "FeastBellwether", Skewer = "Stampede", Guard = "Devour", lash = "Toll" } :: Kit

-- blades on the arms and legs, and lightning in them. The fastest, up close
Kits.Stormline = { name = "Stormline", chain = StormlineMoves.CHAIN, Rise = "Skyhook", Drop = "Groundstrike", Feast = "FeastStormline", Skewer = "Surge", Guard = "Tempest", lash = "Jolt" } :: Kit

function Kits.find(moveId: string): MarrowLash.Move?
	return MarrowLash.Moves[moveId] or MyriadMoves.Moves[moveId] or LanternMoves.Moves[moveId] or BellwetherMoves.Moves[moveId] or StormlineMoves.Moves[moveId]
end

--- The kit of a character, from the KaguneForm attribute the server sets. A fresh
--- character after a respawn has none yet: its player keeps the chosen form.
function Kits.of(model: Model): Kit
	local form = model:GetAttribute("KaguneForm")
	if form == nil then
		local owner = Players:GetPlayerFromCharacter(model)
		form = owner and owner:GetAttribute("KaguneForm")
	end
	return if form == "Myriad" then Kits.Myriad elseif form == "Lantern" then Kits.Lantern elseif form == "Bellwether" then Kits.Bellwether elseif form == "Stormline" then Kits.Stormline else Kits.Marrow
end

function Kits.cooldown(move: MarrowLash.Move): number
	return move.cooldown or (if move.id == "Skewer" then MarrowLash.SKEWER_COOLDOWN else 0)
end

--- Seconds until a player's kagune can attack: 0 when it is ready, nil while it is
--- put away. The server sets both attributes when the player pulls it out (1).
function Kits.readyIn(model: Model, now: number): number?
	if model:GetAttribute("MarrowOut") ~= true then
		return nil
	end
	local at = model:GetAttribute("MarrowReady")
	return if type(at) == "number" then math.max(at - now, 0) else 0
end

--- True while the shell of a guard move is closed.
function Kits.isGuarding(model: Model, now: number): boolean
	local untilT = model:GetAttribute("GuardUntil")
	return type(untilT) == "number" and untilT > now
end

return Kits
