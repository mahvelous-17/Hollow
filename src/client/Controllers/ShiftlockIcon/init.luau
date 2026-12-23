--!strict
-- Hollow's shiftlock icon: a slit-pupilled eye ringed by four kagune tendrils, in the centre of the screen.
-- It opens when shiftlock comes on and shuts when it goes off or something needs the cursor. The iris leads
-- the camera as you turn and wanders a little when you stand still.
-- Every hit the local player lands makes it react: ShiftlockIcon.hit("light" | "heavy" | "kill" | "guard").
-- The picture is a 4 x 4 sheet rendered in Blender (blender/shiftlock_icon.py). Every cell shows the same
-- window, so the parts line up when stacked and each one can be thrown, turned and faded by itself.
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CameraController = require(script.Parent:WaitForChild("CameraController"))

local SHEET = "rbxassetid://110200670572279"
local CELL = 256 -- pixels in the sheet
local SIZE = 30 -- pixels on screen for one cell; the icon fills about 27 of them

local GAZE = Vector2.new(0.055, 0.018) -- how far the iris may slide, as a share of the box

local OPEN_TIME = 0.16
local BLINK_TIME = 0.16
local COMBO_WINDOW = 1.5 -- seconds between hits that keeps the reaction growing
local COMBO_STEP, COMBO_MAX = 0.08, 1.32

export type Kind = "light" | "heavy" | "kill" | "guard"
type Look = {
	rank: number, -- of several hits at once, the highest shows
	time: number,
	throw: number, -- pixels the tendrils fly out
	turn: number, -- degrees they spin
	grow: number, -- how much the eye swells
	burst: number, -- 0 none, 1 full: torn streaks behind the icon
	ring: Color3?, -- colour of the shock ring; only a kill has one (Aaron disliked the white ring)
}
local BLOOD = Color3.fromRGB(225, 24, 34)
local LOOKS: { [Kind]: Look } = {
	guard = { rank = 1, time = 0.2, throw = -2, turn = 0, grow = -0.08, burst = 0, ring = nil },
	light = { rank = 2, time = 0.34, throw = 4, turn = 20, grow = 0.14, burst = 0.45, ring = nil },
	heavy = { rank = 3, time = 0.5, throw = 7, turn = 50, grow = 0.26, burst = 1, ring = nil },
	kill = { rank = 4, time = 0.62, throw = 10, turn = 90, grow = 0.36, burst = 1, ring = BLOOD },
}

local ShiftlockIcon = {}

local kind: Kind? = nil
local hitAt = -math.huge
local boost, way = 1, 1

--- The local player landed a hit. Of several hits at once, the strongest shows.
function ShiftlockIcon.hit(new: Kind)
	local now = os.clock()
	if kind and now - hitAt < 0.1 and LOOKS[new].rank <= LOOKS[kind].rank then
		return
	end
	boost = if now - hitAt < COMBO_WINDOW then math.min(COMBO_MAX, boost + COMBO_STEP) else 1
	kind, hitAt, way = new, now, -way
end

local function part(parent: Frame, name: string, cell: number, z: number): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.Image = SHEET
	image.ImageRectSize = Vector2.new(CELL, CELL)
	image.ImageRectOffset = Vector2.new(cell % 4, cell // 4) * CELL
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = UDim2.fromScale(1, 1)
	image.ZIndex = z
	image.Parent = parent
	return image
end

--- size 1 fills the box; clear 0 is solid, 1 gone.
local function pose(image: ImageLabel, width: number, height: number, clear: number)
	image.Size = UDim2.fromScale(width, height)
	image.ImageTransparency = clear
	image.Visible = clear < 0.99
end

function ShiftlockIcon.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "HollowShiftlock"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	local box = Instance.new("Frame")
	box.Name = "Eye"
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.5)
	box.Size = UDim2.fromOffset(SIZE, SIZE)
	box.BackgroundTransparency = 1
	box.Visible = false
	box.Parent = gui

	local glow = part(box, "Glow", 12, 1)
	local burst = part(box, "Burst", 14, 2)
	local ring = part(box, "Ring", 13, 2)
	local calm, lit = {}, {}
	for i = 0, 3 do
		calm[i] = part(box, "Tendril", i, 3)
		lit[i] = part(box, "TendrilHit", 4 + i, 4)
	end
	local ball = part(box, "Ball", 8, 5)
	local iris, irisHit = part(box, "Iris", 9, 6), part(box, "IrisHit", 10, 7)
	local lidsImage = part(box, "Lids", 11, 8)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	task.spawn(function()
		ContentProvider:PreloadAsync({ ball })
	end)

	local open = 0
	local blinkAt = os.clock() + 5
	local lastLook = workspace.CurrentCamera.CFrame.LookVector
	local gazeX, gazeY = 0, 0 -- where the iris sits, as a share of the box
	RunService.RenderStepped:Connect(function(dt)
		local goal = if CameraController.isReticleShown() then 1 else 0
		local now = os.clock()
		if open == 0 and goal == 0 then
			box.Visible = false
			return
		end
		open = if goal > open then math.min(1, open + dt / OPEN_TIME) else math.max(0, open - dt / OPEN_TIME)
		box.Visible = open > 0

		local throw, turn, grow, flash, streaks, spread = 0, 0, 0, 0, 0, 1
		local look = if kind then LOOKS[kind] else nil
		if look then
			local t = (now - hitAt) / look.time
			if t >= 1 then
				kind, look = nil, nil
			else
				-- full on the very first frame, so it lands with the hit, then snaps shut a touch too far and settles
				local left = (1 - t) ^ 2 * math.cos(5 * t)
				throw = look.throw * left * boost
				turn = look.turn * left * way
				grow = look.grow * left * boost
				spread = 1 - (1 - t) ^ 3
				if kind ~= "guard" then
					flash = math.min(1, 1.5 * (1 - t))
					streaks = look.burst * (1 - t) ^ 1.5
				end
			end
		end

		-- the lids: opening, a blink now and then, a flinch when the hit was blocked
		local lids = open * (2 - open)
		if now > blinkAt then
			local b = (now - blinkAt) / BLINK_TIME
			if b >= 1 then
				blinkAt = now + 4 + 5 * math.random()
			elseif not kind then
				lids *= 1 - 0.92 * math.sin(math.pi * b)
			end
		end
		if kind == "guard" then
			lids *= 1 - 0.6 * math.min(1, -grow / 0.08)
		end

		local size = 1 + grow
		-- the iris looks the way the camera turns; standing still it wanders; a hit snaps it dead ahead
		local cam = workspace.CurrentCamera.CFrame
		local moved = cam:VectorToObjectSpace(cam.LookVector - lastLook) / math.max(dt, 1 / 240)
		lastLook = cam.LookVector
		local idleX = 0.35 * math.noise(now * 0.5, 3.7)
		local idleY = 0.3 * math.noise(now * 0.4, 9.2)
		local wantX = math.clamp(moved.X * 0.45 + idleX, -1, 1) * GAZE.X * (1 - flash)
		local wantY = math.clamp(-moved.Y * 0.45 + idleY, -1, 1) * GAZE.Y * (1 - flash)
		local ease = 1 - math.exp(-(if flash > 0 then 40 else 12) * dt)
		gazeX += (wantX - gazeX) * ease
		gazeY += (wantY - gazeY) * ease

		pose(ball, size, size * lids, 0)
		pose(lidsImage, size, size * lids, 0)
		pose(iris, size, size * lids, 0)
		pose(irisHit, size, size * lids, 1 - flash)
		local gaze = UDim2.fromScale(0.5 + gazeX * size, 0.5 + gazeY * size * lids)
		iris.Position, irisHit.Position = gaze, gaze
		pose(glow, 1.5 * size, 1.5 * size, 1 - 0.9 * flash * open)

		local out = throw + 5 * (1 - open)
		for i = 0, 3 do
			local a = math.rad(-111 + 90 * i + turn) -- the way this tendril faces from the centre
			local at = UDim2.new(0.5, 0, 0.5, 0) + UDim2.fromScale(math.cos(a) * out / SIZE, math.sin(a) * out / SIZE)
			local image, imageLit = calm[i], lit[i]
			image.Position, imageLit.Position = at, at
			image.Rotation, imageLit.Rotation = turn, turn
			pose(image, 1, 1, 1 - open)
			pose(imageLit, 1, 1, 1 - flash * open)
		end

		local wide = 1.1 + 0.75 * spread
		pose(burst, wide * boost, wide * boost, 1 - streaks * open)
		burst.ImageColor3 = BLOOD
		burst.Rotation = turn * 0.5
		pose(ring, 0.9 + 1.2 * spread, 0.9 + 1.2 * spread, if look and look.ring then 1 - (1 - spread) ^ 0.6 * open else 1)
		if look and look.ring then
			ring.ImageColor3 = look.ring
		end
	end)
end

return ShiftlockIcon
