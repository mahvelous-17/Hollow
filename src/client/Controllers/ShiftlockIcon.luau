--!strict
-- Hollow's shiftlock icon: a hunter's eye with hooked lids and a red slit, in the centre of the screen.
-- It opens when shiftlock comes on and shuts when it goes off or something needs the cursor.
-- Drawn with Path2D, so it stays sharp and needs no upload. Colours match Ui.Theme (Paper, Ink, Red).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CameraController = require(script.Parent:WaitForChild("CameraController"))

local PAPER = Color3.fromRGB(242, 243, 240)
local INK = Color3.fromRGB(13, 15, 19)
local RED = Color3.fromRGB(214, 32, 48)
local SIZE = 38 -- pixels
local OPEN_TIME = 0.14

local ShiftlockIcon = {}

type Stroke = { ink: Path2D, line: Path2D, shape: (number) -> { Vector2 } }
local strokes: { Stroke } = {}
local frame: Frame

-- One edge of a lid on a 24 x 24 grid: a low arc that runs on past the corner and hooks inward.
-- Two edges with a different `rise` meet at both ends, which makes the lid thick in the middle.
local function lid(rise: number, flip: number): (number) -> { Vector2 }
	return function(open)
		local out = {}
		for i = 0, 12 do
			local u = i / 12
			local x = 3 + 18 * u
			local y = 12.6 - rise * open * math.sin(math.pi * u ^ 0.85)
			table.insert(out, Vector2.new(x, y))
		end
		-- the hook
		table.insert(out, Vector2.new(22.3, 12.6 + 1.3 * open))
		table.insert(out, Vector2.new(23, 12.6 + 3 * open))
		table.insert(out, Vector2.new(22.8, 12.6 + 4.8 * open))
		table.insert(out, Vector2.new(22, 12.6 + 6.2 * open))
		if flip < 0 then -- the lower lid is the upper one turned half round
			for i, p in out do
				out[i] = Vector2.new(24 - p.X, 24 - p.Y)
			end
		end
		return out
	end
end

local function slit(bulge: number): (number) -> { Vector2 }
	return function(open)
		local out = {}
		for i = 0, 6 do
			local u = i / 6
			table.insert(out, Vector2.new(12 + bulge * open * math.sin(math.pi * u), 12 + (u - 0.5) * 9.5 * open))
		end
		return out
	end
end

local function path(color: Color3, thickness: number, z: number): Path2D
	local p = Instance.new("Path2D")
	p.Color3 = color
	p.Thickness = thickness
	p.ZIndex = z
	p.Parent = frame
	return p
end

local function draw(open: number)
	for _, s in strokes do
		local points = {}
		for _, p in s.shape(open) do
			table.insert(points, Path2DControlPoint.new(UDim2.fromScale(p.X / 24, p.Y / 24)))
		end
		s.ink:SetControlPoints(points)
		s.line:SetControlPoints(points)
	end
end

function ShiftlockIcon.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "HollowShiftlock"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	frame = Instance.new("Frame")
	frame.Name = "Eye"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(SIZE, SIZE)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	frame.Parent = gui
	for _, side in { 1, -1 } do
		for _, rise in { 6.4, 7.3 } do
			table.insert(strokes, { ink = path(INK, 4, 1), line = path(PAPER, 1.6, 2), shape = lid(rise, side) })
		end
	end
	for _, bulge in { -1.1, 0, 1.1 } do
		table.insert(strokes, { ink = path(INK, 4, 1), line = path(RED, 1.8, 3), shape = slit(bulge) })
	end
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local open = 0
	RunService.RenderStepped:Connect(function(dt)
		local goal = if CameraController.isReticleShown() then 1 else 0
		if open == goal then
			return
		end
		open = if goal > open then math.min(1, open + dt / OPEN_TIME) else math.max(0, open - dt / OPEN_TIME)
		frame.Visible = open > 0
		draw(open * (2 - open))
	end)
end

return ShiftlockIcon
