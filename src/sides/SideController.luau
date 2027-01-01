--!strict
--[[
	The choice between the two sides: the screen splits in two, crimson for the ghouls and cold white
	for the Wardens, and the half under the pointer opens. Comes up by itself until the player has
	chosen, and again from the menu (State.askSide). The server has the last word.
]]
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Net = require(Hollow:WaitForChild("Net"))
local Sides = require(Hollow:WaitForChild("Sides"))
local StateKeys = require(Hollow:WaitForChild("StateKeys"))
local Ui = script.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Kit = require(Ui:WaitForChild("Kit"))
local Sound = require(Ui:WaitForChild("Sound"))
local State = require(Ui:WaitForChild("State"))
local Theme = require(Ui:WaitForChild("Theme"))

local player = Players.LocalPlayer
local C = Theme.Color
local COLD = Color3.fromRGB(176, 196, 222)

local SideController = {}

type Info = { side: string, name: string, sign: string, line: string, facts: { string }, color: Color3 }
local HALVES: { Info } = {
	{
		side = "Ghoul", name = "Ghoul", sign = "喰", color = C.Red,
		line = "You were human once. Now you hunt them.",
		facts = { "Fight with a kagune that grows out of your back", "Devour the fallen to heal and feed", "Hunger never stops, and other ghouls are no friends" },
	},
	{
		side = "Warden", name = "Warden", sign = "守", color = COLD,
		line = "The city sleeps because you do not.",
		facts = { "Fight with powered weapons built to kill ghouls", "Other Wardens can't hurt you", if Sides.ARMED then "No hunger and no kagune. Finish the fallen to heal" else "The first weapon is still being built: unarmed for now" },
	},
}

local gui: ScreenGui
local stage: Frame
local fade: Kit.Fade
local note: TextLabel
local cancel: TextButton
local buttons: { TextButton } = {}
local open, asking = false, false
local SINK = "Hollow_SideSink"

local function setOpen(on: boolean)
	if on == open then
		return
	end
	open = on
	if on then
		note.Text = ""
		cancel.Visible = Sides.of(player) ~= "None"
		gui.Enabled = true
		fade(true)
		Sound.play("Banner")
		if Kit.device() == "Gamepad" then
			GuiService.SelectedObject = buttons[1]
		end
		-- no fighting and no menu behind it
		ContextActionService:BindActionAtPriority(SINK, function(_, state, input)
			if state == Enum.UserInputState.Begin and (input.KeyCode == Enum.KeyCode.M or input.KeyCode == Enum.KeyCode.ButtonB) and Sides.of(player) ~= "None" then
				setOpen(false)
			end
			return Enum.ContextActionResult.Sink
		end, false, 3100, Enum.KeyCode.M, Enum.KeyCode.One, Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.R, Enum.KeyCode.F, Enum.KeyCode.G, Enum.KeyCode.Z, Enum.KeyCode.X, Enum.KeyCode.V, Enum.KeyCode.DPadRight, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonL2)
	else
		ContextActionService:UnbindAction(SINK)
		GuiService.SelectedObject = nil
		fade(false, nil, function()
			if not open then
				gui.Enabled = false
			end
		end)
	end
end

local function pick(side: string)
	if asking or not open then
		return
	end
	asking = true
	local sent, ok, reason = pcall(function()
		return Net.func("Side", "Choose"):InvokeServer(side)
	end)
	asking = false
	if sent and ok then
		Sound.play("Wear")
		setOpen(false)
	else
		Sound.play("Fail")
		note.Text = Sides.REASONS[if sent and reason then reason else "busy"] or Sides.REASONS.busy
	end
end

local function build()
	gui = Kit.gui("HollowSide", 40, { IgnoreGuiInset = true, ClipToDeviceSafeArea = false, Enabled = false })
	local root = Kit.root(gui, 0.5, false)
	stage = Kit.make("Frame", { Name = "Stage", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Ink, BackgroundTransparency = 0.04, Active = true, Visible = false }, root)
	fade = Kit.fader(stage, 0.45, 0.3)

	for i, info in HALVES do
		local half = Kit.make("TextButton", { Name = info.side, Position = UDim2.fromScale((i - 1) / 2, 0), Size = UDim2.fromScale(0.5, 1), BackgroundTransparency = 1, Text = "", ClipsDescendants = true }, stage)
		buttons[i] = half
		local glow = Art.sprite("Glow", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(980, 980), ImageColor3 = info.color, ImageTransparency = 0.78 }, half)
		-- the sign, far larger than a letter may be
		local holder = Kit.box({ Name = "Sign", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -96), Size = UDim2.fromOffset(100, 110), ZIndex = 2 }, half)
		local grow = Kit.make("UIScale", { Scale = 2.7 }, holder)
		local sign = Kit.make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, FontFace = Theme.Display, TextSize = 100, Text = info.sign, TextColor3 = info.color, TextTransparency = 0.35 }, holder)
		local words = Kit.box({ Name = "Words", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 70), Size = UDim2.fromOffset(440, 230), ZIndex = 3 }, half)
		Kit.letters(info.name, 50, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0) }, words)
		local function centre(text: string, y: number, size: number, color: Color3)
			Kit.text(text, { Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(440, 24), TextSize = size, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Center }, words)
		end
		centre(info.line, 62, 19, C.Paper)
		Kit.line({ Position = UDim2.fromOffset(90, 98), Size = UDim2.fromOffset(260, 1), BackgroundColor3 = info.color, BackgroundTransparency = 0.3 }, 1, 1, words)
		for k, fact in info.facts do
			centre(fact, 84 + k * 27, 16, C.Bone)
		end
		Kit.button(half, function(on)
			Kit.tween(glow, Theme.Tween.Page, { ImageTransparency = if on then 0.42 else 0.78 })
			Kit.tween(sign, Theme.Tween.Page, { TextTransparency = if on then 0 else 0.35 })
			Kit.tween(grow, Theme.Tween.Page, { Scale = if on then 3 else 2.7 })
		end, function()
			pick(info.side)
		end, { quiet = true })
	end
	Kit.line({ Name = "Cut", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 84), Size = UDim2.new(0, 1, 1, -176), BackgroundTransparency = 0.5, ZIndex = 4 }, 1, 1, stage)
	Kit.letters("Choose your side", 26, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 44), ZIndex = 5 }, stage)
	note = Kit.text("", { Name = "Note", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -58), Size = UDim2.fromOffset(600, 24), TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.RedSoft, ZIndex = 5 }, stage)
	cancel = Kit.make("TextButton", { Name = "Cancel", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.fromOffset(200, 34), BackgroundTransparency = 1, Text = "", ZIndex = 5 }, stage)
	local stay = Kit.letters("Stay as you are", 17, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Color = C.Mute }, Kit.face(cancel))
	Kit.button(cancel, function(on)
		stay.tint(if on then C.Paper else C.Mute, Theme.Tween.Fast)
	end, function()
		setOpen(false)
	end)
end

function SideController.init()
	build()
	State.askSide:Connect(function()
		setOpen(true)
	end)
end

function SideController.start()
	task.wait(0.5) -- the server answers a moment after joining when Studio skips the question
	StateKeys.observe(player, "Side", function(side)
		if side == "None" then
			setOpen(true)
		elseif open then
			setOpen(false)
		end
	end)
end

return SideController
