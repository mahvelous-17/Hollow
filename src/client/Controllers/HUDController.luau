--!strict
-- Minimal HUD: slim stamina bar (bottom centre, fades out when full) and a hunger meter.
-- Bars read Player attributes, so they always show the server's values.
-- API: HUDController.flash("Hunger" | "Stamina")   -- pulse a bar to draw attention
--      HUDController.setVisible(on)                 -- hide for cutscenes
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local StateKeys = require(Hollow:WaitForChild("StateKeys"))

local player = Players.LocalPlayer

local HUDController = {}

local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)
local INK = Color3.fromRGB(236, 232, 226)
local DIM = Color3.fromRGB(14, 14, 16)
local STAMINA = Color3.fromRGB(236, 232, 226)
local STAMINA_LOW = Color3.fromRGB(214, 58, 64)
local HUNGER = Color3.fromRGB(176, 28, 44)

type Bar = { frame: Frame, fill: Frame, trail: Frame, label: TextLabel?, shown: number, trailV: number, alpha: number }

local gui: ScreenGui
local bars: { [string]: Bar } = {}

local function corner(p: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = p
end

local function makeBar(name: string, pos: UDim2, size: UDim2, color: Color3, label: string?): Bar
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = pos
	frame.Size = size
	frame.BackgroundColor3 = DIM
	frame.BackgroundTransparency = 0.45
	frame.BorderSizePixel = 0
	corner(frame, 2)
	local trail = Instance.new("Frame")
	trail.Name = "Trail"
	trail.Size = UDim2.fromScale(1, 1)
	trail.BackgroundColor3 = Color3.new(1, 1, 1)
	trail.BackgroundTransparency = 0.7
	trail.BorderSizePixel = 0
	corner(trail, 2)
	trail.Parent = frame
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	corner(fill, 2)
	fill.Parent = frame
	local lbl: TextLabel? = nil
	if label then
		local l = Instance.new("TextLabel")
		l.Name = "Label"
		l.BackgroundTransparency = 1
		l.AnchorPoint = Vector2.new(1, 0.5)
		l.Position = UDim2.new(0, -8, 0.5, 0)
		l.Size = UDim2.fromOffset(80, 12)
		l.FontFace = FONT
		l.TextSize = 11
		l.TextColor3 = INK
		l.TextTransparency = 0.25
		l.TextXAlignment = Enum.TextXAlignment.Right
		l.Text = label
		l.Parent = frame
		lbl = l
	end
	frame.Parent = gui
	local b = { frame = frame, fill = fill, trail = trail, label = lbl, shown = 1, trailV = 1, alpha = 1 }
	bars[name] = b
	return b
end

local function setAlpha(b: Bar, a: number)
	b.alpha = a
	b.frame.BackgroundTransparency = 1 - (1 - 0.45) * a
	b.fill.BackgroundTransparency = 1 - a
	b.trail.BackgroundTransparency = 1 - 0.3 * a
	if b.label then
		b.label.TextTransparency = 1 - 0.75 * a
	end
end

function HUDController.flash(name: string)
	local b = bars[name]
	if not b then
		return
	end
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Thickness = 2
	stroke.Transparency = 0
	stroke.Parent = b.frame
	local tw = TweenService:Create(stroke, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { Transparency = 1, Thickness = 6 })
	tw.Completed:Once(function()
		stroke:Destroy()
	end)
	tw:Play()
end

function HUDController.setVisible(on: boolean)
	if gui then
		gui.Enabled = on
	end
end

function HUDController.init()
	gui = Instance.new("ScreenGui")
	gui.Name = "HollowHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	makeBar("Stamina", UDim2.new(0.5, 0, 1, -54), UDim2.fromOffset(220, 4), STAMINA, nil)
	makeBar("Hunger", UDim2.new(0, 168, 1, -34), UDim2.fromOffset(120, 3), HUNGER, "HUNGER")
end

function HUDController.start()
	local staminaIdle = 0
	RunService.RenderStepped:Connect(function(dt)
		local k = 1 - math.exp(-14 * dt)

		-- stamina
		local s = bars.Stamina
		local maxS = StateKeys.get(player, "MaxStamina")
		local v = math.clamp(StateKeys.get(player, "Stamina") / maxS, 0, 1)
		s.shown += (v - s.shown) * k
		if s.trailV < s.shown then
			s.trailV = s.shown
		else
			s.trailV += (s.shown - s.trailV) * (1 - math.exp(-3 * dt))
		end
		s.fill.Size = UDim2.fromScale(s.shown, 1)
		s.trail.Size = UDim2.fromScale(s.trailV, 1)
		local exhausted = player:GetAttribute("Exhausted") == true
		s.fill.BackgroundColor3 = if exhausted or v < 0.22 then STAMINA_LOW else STAMINA
		if v >= 0.999 then
			staminaIdle += dt
		else
			staminaIdle = 0
		end
		local targetA = if staminaIdle > 1.2 then 0 else 1
		setAlpha(s, s.alpha + (targetA - s.alpha) * (1 - math.exp(-8 * dt)))

		-- hunger (fills up as you starve)
		local h = bars.Hunger
		local hv = math.clamp(StateKeys.get(player, "Hunger") / 100, 0, 1)
		h.shown += (hv - h.shown) * k
		h.trailV = h.shown
		h.fill.Size = UDim2.fromScale(h.shown, 1)
		h.trail.Size = UDim2.fromScale(0, 1)
		-- starving: slow heartbeat pulse
		local pulse = if hv > 0.75 then 0.65 + 0.35 * math.abs(math.sin(os.clock() * 2.4)) else 1
		setAlpha(h, pulse)
	end)
end

return HUDController
