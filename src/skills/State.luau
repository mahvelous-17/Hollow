--!strict
--[[
	What the screens share with each other on this client: whether the menu is open, the player's
	interface settings, and the ability state the touch buttons mirror.
	Settings last for the session; saving them needs the DataStore layer.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Signal"))

local Theme = require(script.Parent:WaitForChild("Theme"))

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

State.askSide = Signal.new() :: Signal.Signal<> -- the menu asks for the choice of sides (SideController)

State.menuOpen = false
State.menuChanged = Signal.new() :: Signal.Signal<boolean>

-- which full screen is up: "Menu" (MenuController), "Skills" (SkillController), or "" for the game.
-- `menuOpen` says that there is one, whichever it is; only one can be up.
State.screen = ""
State.screenChanged = Signal.new() :: Signal.Signal<string, string> -- the new one, the old one

function State.setScreen(screen: string)
	local old = State.screen
	if old == screen then
		return
	end
	State.screen = screen
	local open = screen ~= ""
	if State.menuOpen ~= open then
		State.menuOpen = open
		State.menuChanged:Fire(open)
	end
	State.screenChanged:Fire(screen, old)
end

-- what is chosen or lit is crimson on every screen, whatever the player wears
State.accent = Theme.Color.Red
State.soft = Theme.Color.Paper
-- the kagune the player wears and its own light (Theme.Kagune), for its sign alone
State.form = "Marrow"
State.tone = Theme.Kagune.Marrow.accent
State.formChanged = Signal.new() :: Signal.Signal<string>

function State.setForm(form: string)
	if State.form ~= form then
		State.form, State.tone = form, Theme.lightOf(form).accent
		State.formChanged:Fire(form)
	end
end

--- Calls fn now and whenever the player changes kagune.
function State.onForm(fn: (string) -> ())
	fn(State.form)
	State.formChanged:Connect(fn)
end

-- written by CombatController.Hud, read by TouchController
State.moveArt = {} :: { [string]: string } -- by input, the painting of the move
State.drawn = false
State.charged = false -- the ultimate's meter is full
State.cooldowns = {} :: { [string]: { remaining: number, total: number } }

return State
