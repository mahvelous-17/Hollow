--!strict
-- Read helpers for the shared character attributes (see docs/FOUNDATION.md).
-- All timestamps are workspace:GetServerTimeNow(). Attributes are written by the server only.
local CharacterState = {}

local function now(): number
	return workspace:GetServerTimeNow()
end
CharacterState.now = now

function CharacterState.hasIFrames(character: Model?): boolean
	if not character then
		return false
	end
	local t = character:GetAttribute("IFrameUntil")
	return type(t) == "number" and t > now()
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

-- True if the character may start a sprint, dodge or new action.
function CharacterState.canAct(character: Model?): boolean
	if not character then
		return false
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return false
	end
	return not CharacterState.isStunned(character) and not CharacterState.isAttacking(character)
end

return CharacterState
