--!strict
-- Read helpers for the shared character attributes (see docs/FOUNDATION.md).
-- All timestamps are workspace:GetServerTimeNow(). Attributes are written by the server only.
local CharacterState = {}

local function now(): number
	return workspace:GetServerTimeNow()
end
CharacterState.now = now

local function later(character: Model, name: string): boolean
	local t = character:GetAttribute(name)
	return type(t) == "number" and t > now()
end

-- Nothing hurts it: in the safe part of a dodge, or just spawned (SafeUntil, see PvPService).
function CharacterState.hasIFrames(character: Model?): boolean
	return character ~= nil and (later(character, "IFrameUntil") or later(character, "SafeUntil"))
end

function CharacterState.isStunned(character: Model?): boolean
	if not character then
		return false
	end
	local t = character:GetAttribute("StunnedUntil")
	return type(t) == "number" and t > now()
end

function CharacterState.isAttacking(character: Model?): boolean
	return character ~= nil and character:GetAttribute("Attacking") == true
end

function CharacterState.isDodging(character: Model?): boolean
	return character ~= nil and character:GetAttribute("Dodging") == true
end

-- Beaten and lying on the ground, or busy devouring someone (DownService). Neither can act.
function CharacterState.isHelpless(character: Model?): boolean
	return character ~= nil and (character:GetAttribute("Downed") == true or character:GetAttribute("Devouring") == true)
end

-- True if the character may dodge or dash. Like canAct, but it also cuts short the recovery of an
-- attack, from the moment its next attack could start (RecoverAt). `leeway` allows for network jitter.
function CharacterState.canDodge(character: Model?, leeway: number?): boolean
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not hum or hum.Health <= 0 or CharacterState.isStunned(character) or CharacterState.isHelpless(character) then
		return false
	end
	if CharacterState.isAttacking(character) then
		local at = character:GetAttribute("RecoverAt")
		return type(at) == "number" and at <= now() + (leeway or 0)
	end
	return true
end

-- True if the character may start a sprint or a new action.
function CharacterState.canAct(character: Model?): boolean
	if not character then
		return false
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return false
	end
	return not CharacterState.isStunned(character) and not CharacterState.isAttacking(character) and not CharacterState.isHelpless(character)
end

return CharacterState
