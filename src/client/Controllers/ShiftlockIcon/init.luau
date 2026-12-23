--!strict
-- Hollow's shiftlock icon: a hunter's eye in a broken ring of talons, in the centre of the screen.
-- It opens when shiftlock comes on and shuts when it goes off or something needs the cursor.
-- Every hit the local player lands makes it react: ShiftlockIcon.hit("light" | "heavy" | "kill" | "guard").
-- Drawn with Path2D, so it stays sharp and needs no upload. Colours match Ui.Theme (Paper, Ink, Red).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CameraController = require(script.Parent:WaitForChild("CameraController"))
local Art = require(script:WaitForChild("Art"))

local PAPER = Color3.fromRGB(242, 243, 240)
local INK = Color3.fromRGB(13, 15, 19)
local RED = Color3.fromRGB(214, 32, 48)
local OUTLINE = 1.6 -- pixels of ink around a stroke, both sides together
local BOX = 64 -- pixels: room for the reaction; the icon itself is about 24
local OPEN_TIME = 0.14
local COMBO_WINDOW = 1.5 -- seconds between hits that keeps the reaction growing
local COMBO_STEP, COMBO_MAX = 0.08, 1.32

local RANK = { guard = 1, light = 2, heavy = 3, kill = 4 }

local ShiftlockIcon = {}

type Line = { ink: Path2D, line: Path2D }
local lines: { Line } = {}

local kind: Art.Kind? = nil
local hitAt = -math.huge
local boost, way = 1, 1

--- The local player landed a hit. Of several hits at once, the strongest shows.
function ShiftlockIcon.hit(new: Art.Kind)
	local now = os.clock()
	if kind and now - hitAt < 0.1 and RANK[new] <= RANK[kind] then
		return
	end
	boost = if now - hitAt < COMBO_WINDOW then math.min(COMBO_MAX, boost + COMBO_STEP) else 1
	kind, hitAt, way = new, now, -way
end

local function path(parent: Frame, z: number): Path2D
	local p = Instance.new("Path2D")
	p.ZIndex = z
	p.Parent = parent
	return p
end

local function draw(parent: Frame, open: number, age: number)
	for i, s in Art.strokes(open, kind, age, boost, way) do
		local l = lines[i]
		if not l then
			l = { ink = path(parent, 1), line = path(parent, 2) }
			l.ink.Color3 = INK
			lines[i] = l
		end
		local shown = s.alpha > 0.01
		l.ink.Visible, l.line.Visible = shown, shown
		if not shown then
			continue
		end
		local points = {}
		for k = 1, #s.points, 2 do
			-- scale, not offset: offsets round to whole pixels and the curves turn jagged
			table.insert(points, Path2DControlPoint.new(UDim2.fromScale(0.5 + s.points[k] / BOX, 0.5 + s.points[k + 1] / BOX)))
		end
		l.ink:SetControlPoints(points)
		l.line:SetControlPoints(points)
		-- scripts may not set Path2D.Transparency, so a stroke fades by thinning out
		l.ink.Thickness, l.line.Thickness = (s.thickness + OUTLINE) * s.alpha, s.thickness * s.alpha
		l.line.Color3 = PAPER:Lerp(RED, s.red)
	end
end

function ShiftlockIcon.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "HollowShiftlock"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	local eye = Instance.new("Frame")
	eye.Name = "Eye"
	eye.AnchorPoint = Vector2.new(0.5, 0.5)
	eye.Position = UDim2.fromScale(0.5, 0.5)
	eye.Size = UDim2.fromOffset(BOX, BOX)
	eye.BackgroundTransparency = 1
	eye.Visible = false
	eye.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local open = 0
	RunService.RenderStepped:Connect(function(dt)
		local goal = if CameraController.isReticleShown() then 1 else 0
		local age = os.clock() - hitAt
		if open == goal and not kind then
			return -- nothing moves: keep the last drawing
		end
		open = if goal > open then math.min(1, open + dt / OPEN_TIME) else math.max(0, open - dt / OPEN_TIME)
		eye.Visible = open > 0
		if kind and age > Art.DURATION[kind] then
			kind = nil
		end
		if open > 0 then
			draw(eye, open * (2 - open), age)
		end
	end)
end

return ShiftlockIcon
