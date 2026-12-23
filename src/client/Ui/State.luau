--!strict
--[[
	What the screens share with each other on this client: whether the menu is open, the player's
	interface settings, and the ability state the touch buttons mirror.
	Settings last for the session; saving them needs the DataStore layer.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Signal"))

local State = {}

State.settings = {
	HudScale = 1, -- 0.8 .. 1.3
	CameraShake = 1, -- 0 .. 1, multiplies CameraController.shake
	MouseSpeed = 1, -- 0.4 .. 2, UserInputService.MouseDeltaSensitivity
	QuietHud = false, -- fade health and hunger while nothing happens
} :: { [string]: any }
State.settingChanged = Signal.new() :: Signal.Signal<string, any>

function State.set(name: string, value: any)
	if State.settings[name] ~= value then
		State.settings[name] = value
		State.settingChanged:Fire(name, value)
	end
end

State.menuOpen = false
State.menuChanged = Signal.new() :: Signal.Signal<boolean>

function State.setMenuOpen(open: boolean)
	if State.menuOpen ~= open then
		State.menuOpen = open
		State.menuChanged:Fire(open)
	end
end

-- written by CombatController.Hud, read by TouchController
State.drawn = false
State.cooldowns = {} :: { [string]: { remaining: number, total: number } }

return State
