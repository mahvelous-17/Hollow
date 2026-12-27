--!strict
-- InteriorCameraController: keeps the third-person camera usable in tight rooms.
-- Any BasePart tagged "HollowTightInterior" is a zone (its box). While the character stands inside one,
-- the max zoom drops to the zone's "MaxZoom" attribute (default 7) so the camera stays in the room
-- instead of pressing into the ceiling or the wall behind. Leaving restores the zoom range exactly.
-- Only touches Player.CameraMaxZoomDistance; CameraController keeps everything else.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local InteriorCameraController = {}

local player = Players.LocalPlayer
local TAG = "HollowTightInterior"
local savedMax: number? = nil

local function inside(zone: BasePart, pos: Vector3): boolean
	local lp = zone.CFrame:PointToObjectSpace(pos)
	local h = zone.Size / 2
	return math.abs(lp.X) <= h.X and math.abs(lp.Y) <= h.Y + 3 and math.abs(lp.Z) <= h.Z
end

local function currentZone(pos: Vector3): BasePart?
	for _, z in ipairs(CollectionService:GetTagged(TAG)) do
		if z:IsA("BasePart") and inside(z, pos) then
			return z
		end
	end
	return nil
end

function InteriorCameraController.init() end

function InteriorCameraController.start()
	task.spawn(function()
		while true do
			task.wait(0.2)
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local zone = root and currentZone(root.Position)
			if zone then
				local cap = (zone:GetAttribute("MaxZoom") :: number?) or 7
				if not savedMax then
					savedMax = player.CameraMaxZoomDistance
				end
				local want = math.max(cap, player.CameraMinZoomDistance)
				if player.CameraMaxZoomDistance ~= want then
					player.CameraMaxZoomDistance = want
				end
			elseif savedMax then
				player.CameraMaxZoomDistance = savedMax
				savedMax = nil
			end
		end
	end)
end

return InteriorCameraController
