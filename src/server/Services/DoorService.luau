--!strict
-- DoorService: hinged doors. Any Model tagged "HollowDoor" with a PrimaryPart on the hinge line and a
-- ProximityPrompt somewhere inside swings open on the prompt and closes again by itself.
-- Attributes: SwingDegrees (number, + = opens toward the model's local -Z side, default 95),
-- AutoClose (seconds, default 5), Locked (bool).
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")

local DoorService = {}

local SWING_TIME = 0.55

local function setup(door: Instance)
	if not door:IsA("Model") or not door.PrimaryPart then
		return
	end
	local model = door :: Model
	local closed = model:GetPivot()
	local angle = Instance.new("NumberValue")
	angle.Name = "_Swing"
	angle.Parent = model
	angle.Changed:Connect(function(v)
		model:PivotTo(closed * CFrame.Angles(0, math.rad(v), 0))
	end)
	local isOpen = false
	local token = 0
	local function swing(open: boolean)
		isOpen = open
		local target = open and ((model:GetAttribute("SwingDegrees") :: number?) or 95) or 0
		TweenService:Create(angle, TweenInfo.new(SWING_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = target }):Play()
		model:SetAttribute("Open", open)
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			d.Triggered:Connect(function()
				if model:GetAttribute("Locked") then
					return
				end
				swing(not isOpen)
				d.ActionText = isOpen and "Close" or "Open"
				token += 1
				local mine = token
				if isOpen then
					task.delay((model:GetAttribute("AutoClose") :: number?) or 5, function()
						if token == mine and isOpen then
							swing(false)
							d.ActionText = "Open"
						end
					end)
				end
			end)
		end
	end
end

function DoorService.init() end

function DoorService.start()
	for _, d in ipairs(CollectionService:GetTagged("HollowDoor")) do
		setup(d)
	end
	CollectionService:GetInstanceAddedSignal("HollowDoor"):Connect(setup)
end

return DoorService
