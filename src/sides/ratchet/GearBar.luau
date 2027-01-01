--!strict
--[[
	Ratchet's bar: the five teeth of the drum in a row over the moves. A tooth that is wound drops in and
	lights up; all five burn white at the edges. Overwind runs them out from right to left. The hairline
	underneath is the time until they slip, or until Redline ends, when everything burns hot.

	Drawn from state every frame (set), so anything may interrupt anything.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Gears = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("Gears"))
local KaguneVoice = require(script.Parent:WaitForChild("KaguneVoice"))
local Ui = script.Parent.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Kit = require(Ui:WaitForChild("Kit"))
local Theme = require(Ui:WaitForChild("Theme"))
local C = Theme.Color

local GAP, SIZE = 46, 19
local WIDTH, HEIGHT = GAP * (Gears.MOST - 1) + 40, 40
local COLD, HOT = Color3.fromRGB(255, 196, 96), Color3.fromRGB(255, 62, 30) -- as the blade's own light
local WHITE = Color3.new(1, 1, 1)
local MIDDLE = Vector2.new(0.5, 0.5)
local STEPS = { 0, 0.4, 0.8, 1.2, 1.6 } -- semitones: the spring tightens a little with every tooth
local WARN = 3 -- seconds before they slip that they start to waver

export type Bar = { holder: Frame, set: (teeth: number, left: number, redline: number) -> (), show: (on: boolean) -> () }
type Tooth = { bed: Frame, edge: UIStroke, fill: Frame, glow: ImageLabel, open: number, at: number, was: boolean }

local GearBar = {}

local function near(at: number, goal: number, rate: number, dt: number): number
	local v = at + (goal - at) * (1 - math.exp(-rate * dt))
	return if math.abs(v - goal) < 0.004 then goal else v
end

function GearBar.new(parent: Instance): Bar
	local holder = Kit.box({ Name = "Gears", AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(WIDTH, HEIGHT), Visible = false }, parent)
	local row = Kit.box({ Name = "Drum", Size = UDim2.fromScale(1, 1) }, holder)
	local shade = Art.sprite("Glow", { Name = "Shade", AnchorPoint = MIDDLE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(WIDTH * 1.35, HEIGHT * 2.6), ImageColor3 = C.Ink, ZIndex = 0 }, row)
	local axle = Kit.make("Frame", { Name = "Axle", AnchorPoint = MIDDLE, Position = UDim2.new(0.5, 0, 0, 16), Size = UDim2.fromOffset(GAP * (Gears.MOST - 1), 1), BackgroundColor3 = C.Paper, BorderSizePixel = 0 }, row) :: Frame
	local teeth: { Tooth } = {}
	for i = 1, Gears.MOST do
		local x = 20 + (i - 1) * GAP
		local glow = Art.sprite("Glow", { Name = "Light", AnchorPoint = MIDDLE, Position = UDim2.fromOffset(x, 16), Size = UDim2.fromOffset(58, 58), ImageColor3 = COLD, ImageTransparency = 1, ZIndex = 1 }, row)
		local bed = Kit.make("Frame", { Name = "Tooth", AnchorPoint = MIDDLE, Position = UDim2.fromOffset(x, 16), Size = UDim2.fromOffset(SIZE, SIZE), Rotation = 45, BackgroundColor3 = C.Ink, BorderSizePixel = 0, ZIndex = 2 }, row) :: Frame
		local edge = Kit.make("UIStroke", { Color = C.Paper, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, bed) :: UIStroke
		local fill = Kit.make("Frame", { Name = "Lit", AnchorPoint = MIDDLE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0, 0), BackgroundColor3 = COLD, BorderSizePixel = 0, ZIndex = 3 }, bed) :: Frame
		teeth[i] = { bed = bed, edge = edge, fill = fill, glow = glow, open = 0, at = -10, was = false }
	end
	local time = Kit.make("Frame", { Name = "Time", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 36), Size = UDim2.fromOffset(0, 2), BackgroundColor3 = COLD, BorderSizePixel = 0, ZIndex = 3 }, row) :: Frame

	local on, shown, heat = false, 0, 0
	local count = 0
	local push, speed = 0, 0
	local last = os.clock()

	local function set(n: number, left: number, redline: number)
		local now = os.clock()
		local dt = math.min(now - last, 0.1)
		last = now
		shown = near(shown, if on then 1 else 0, if on then 14 else 9, dt)
		if shown <= 0 and not on then
			holder.Visible = false
			count = n
			return
		end
		holder.Visible = true
		if n ~= count then
			if n > count then
				speed += 40
				if n >= Gears.MOST then
					speed += 70
					KaguneVoice.bar("Ratchet", "wound")
				else
					KaguneVoice.bar("Ratchet", "tooth", 2 ^ (STEPS[n] / 12))
				end
			elseif left > 0 then
				speed -= 120 -- let go at once
				KaguneVoice.bar("Ratchet", "spent")
			else
				KaguneVoice.bar("Ratchet", "slip")
			end
			for i, t in teeth do
				local lit = i <= n
				if lit ~= t.was then
					t.was = lit
					t.at = now + (if lit then 0.03 * (i - math.min(count, i)) else 0.03 * (Gears.MOST - i))
				end
			end
			count = n
		end
		speed += (-push * 420 - speed * 22) * dt
		push += speed * dt
		row.Position = UDim2.fromOffset(push, 0)

		heat = near(heat, if redline > 0 then 1 else 0, 10, dt)
		local color = COLD:Lerp(HOT, heat)
		local waver = if redline <= 0 and count > 0 and left < WARN then 0.68 + 0.32 * math.cos(now * 10) else 1
		local whole = count >= Gears.MOST
		shade.ImageTransparency = 1 - 0.5 * shown
		axle.BackgroundTransparency = 1 - 0.35 * shown
		for i, t in teeth do
			local lit = if now >= t.at then t.was else not t.was
			t.open = near(t.open, if lit then 1 else 0, if lit then 26 else 12, dt)
			local fresh = if t.was then math.clamp(1 - (now - t.at) / 0.24, 0, 1) ^ 2 else 0
			local breath = if whole then 0.88 + 0.12 * math.sin(now * (if redline > 0 then 14 else 6) - i * 0.8) else 1
			t.bed.BackgroundTransparency = 1 - 0.72 * shown
			t.bed.Size = UDim2.fromOffset(SIZE * (1 + 0.45 * fresh), SIZE * (1 + 0.45 * fresh))
			t.edge.Transparency = 1 - (if whole then 0.95 else 0.4 + 0.4 * t.open) * shown
			t.edge.Color = C.Paper:Lerp(color, 0.5 * t.open)
			local w = 0.66 * t.open
			t.fill.Size = UDim2.fromScale(w, w)
			t.fill.BackgroundColor3 = color:Lerp(WHITE, math.max(fresh, if whole then 0.3 else 0.08))
			t.fill.BackgroundTransparency = 1 - t.open * breath * waver * shown
			t.glow.ImageColor3 = color
			t.glow.ImageTransparency = 1 - math.min((0.42 + 0.5 * fresh) * t.open * breath * waver, 1) * shown
		end
		local share = if redline > 0 then redline / Gears.REDLINE_TIME elseif count > 0 then left / Gears.TIME else 0
		time.Size = UDim2.fromOffset(GAP * (Gears.MOST - 1) * math.clamp(share, 0, 1), 2)
		time.BackgroundColor3 = color
		time.BackgroundTransparency = 1 - (0.5 + 0.5 * heat) * shown
	end

	return {
		holder = holder,
		set = set,
		show = function(want: boolean)
			on = want
		end,
	}
end

return GearBar
