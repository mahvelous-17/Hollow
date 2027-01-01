--!strict
--[[
	The server's side of Ratchet's gear (rules and numbers: shared Combat/Gears). The teeth and Redline
	are attributes of the character, so everyone sees them without a remote of their own.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local Deps = require(Shared:WaitForChild("Deps"))
local Gears = require(Shared:WaitForChild("Gears"))
local Kits = require(Shared:WaitForChild("Kits"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))
local RatchetMoves = require(Shared:WaitForChild("RatchetMoves"))

local Gear = {}
local api: any
local woundBy: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any -- the swing that wound last

local function wind(model: Model, teeth: number, now: number)
	local has = if Gears.left(model, now) > 0 then model:GetAttribute("GearTeeth") or 0 else 0
	model:SetAttribute("GearUntil", now + Gears.TIME)
	model:SetAttribute("GearTeeth", math.min(has + teeth, Gears.MOST))
end

function Gear.variant(attacker: Model, move: MarrowLash.Move): MarrowLash.Move
	return if move.id == "Overwind" then RatchetMoves.overwind(Gears.teeth(attacker, Deps.now())) else move
end

--- Brace caught something: wound, and free to act.
function Gear.caught(model: Model)
	local now = Deps.now()
	wind(model, Gears.CAUGHT, now)
	api.state(model).busyUntil = now
	model:SetAttribute("RecoverAt", now)
end

--- A hit landed. One swing winds one tooth, however many it meets.
function Gear.struck(attacker: Model, moveId: string, shielded: boolean, token: number)
	if shielded or woundBy[attacker] == token or not Kits.isBasic(moveId) or Kits.of(attacker) ~= Kits.Ratchet then
		return
	end
	woundBy[attacker] = token
	wind(attacker, 1, Deps.now())
end

--- Overwind or Redline starts. `live`: nothing has stopped it. `comp`: how long ago its player saw it start.
function Gear.begin(attacker: Model, move: MarrowLash.Move, live: () -> boolean, comp: number)
	task.delay(math.max(move.hitAt - comp, 0.03), function()
		if not live() or not api.alive(attacker) then
			return
		end
		local now = Deps.now()
		if move.id == "Redline" then
			attacker:SetAttribute("RedlineUntil", now + Gears.REDLINE_TIME)
			api.state(attacker).readyAt.Overwind = nil
		elseif move.id == "Overwind" and Gears.redline(attacker, now) <= 0 then
			attacker:SetAttribute("GearTeeth", 0)
		end
	end)
end

--- The weapon is given up (SideService).
function Gear.clear(model: Model)
	model:SetAttribute("GearTeeth", nil)
	model:SetAttribute("GearUntil", nil)
	model:SetAttribute("RedlineUntil", nil)
end

function Gear.init(theApi: any)
	api = theApi
end

return Gear
