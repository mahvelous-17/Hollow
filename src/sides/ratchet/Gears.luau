--!strict
--[[
	Ratchet's gear: every number, shared by server and client.

	The drum at the root of the blade has five teeth. Each M1 that lands without being blocked winds
	one; a caught parry (Brace) winds two. They slip back TIME after the last one was wound.
	  E  Drive     the motor pulls the Warden through a target, and the chain keeps cutting
	  R  Brace     a short parry from any side. Wound, and free to act at once
	  X  Overwind  lets the whole spring go: one blow that breaks a block and is paid by the tooth
	  V  Redline   the drum cannot empty for a while: Overwind costs nothing and comes back fast

	Character attributes, set by CombatService.Gear:
	  GearTeeth     number  teeth wound, 0 to 5
	  GearUntil     number  server time they slip
	  RedlineUntil  number  server time Redline ends
]]
local G = {
	MOST = 5,
	TIME = 12,
	CAUGHT = 2, -- teeth for a parry

	BRACE_FROM = 0.05,
	BRACE_TO = 0.38,
	BRACE_OPEN = 0.4, -- seconds of nothing after a parry that caught nothing

	DAMAGE = 8, -- Overwind with an empty drum
	EACH = 2.4, -- and for each tooth
	REACH = 11, -- studs
	REACH_EACH = 0.5,

	REDLINE_TIME = 8,
	REDLINE_COOLDOWN = 3.5, -- of Overwind, meanwhile
}

local function number(model: Model, name: string): number
	local v = model:GetAttribute(name)
	return if type(v) == "number" then v else 0
end

--- Seconds of Redline left.
function G.redline(model: Model, now: number): number
	return math.max(number(model, "RedlineUntil") - now, 0)
end

--- Seconds until the teeth slip.
function G.left(model: Model, now: number): number
	return math.max(number(model, "GearUntil") - now, 0)
end

function G.teeth(model: Model, now: number): number
	if G.redline(model, now) > 0 then
		return G.MOST
	end
	return if G.left(model, now) > 0 then math.clamp(number(model, "GearTeeth"), 0, G.MOST) else 0
end

function G.damage(teeth: number): number
	return G.DAMAGE + teeth * G.EACH
end

function G.reach(teeth: number): number
	return G.REACH + teeth * G.REACH_EACH
end

--- The cooldown of a move now. `base`: what it is otherwise.
function G.cooldown(model: Model, moveId: string, base: number, now: number): number
	return if moveId == "Overwind" and G.redline(model, now) > 0 then math.min(base, G.REDLINE_COOLDOWN) else base
end

return G
