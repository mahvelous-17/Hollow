--!strict
--[[
	The player's own character inside a ViewportFrame: a copy without joints or scripts that is
	posed from the real one. "Head" is posed once per spawn, "Body" follows it while it is shown.
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Portrait = {}

type Pair = { from: BasePart, to: BasePart }

local function copy(char: Model): (Model?, { Pair })
	local pairsOut: { Pair } = {}
	local was = char.Archivable
	char.Archivable = true
	local clone = char:Clone()
	char.Archivable = was
	if not clone then
		return nil, pairsOut
	end
	-- the body and what it wears; kagune, effects and tools stay out
	local function pose(a: Instance, b: Instance)
		if a:IsA("BasePart") and b:IsA("BasePart") then
			b.Anchored = true
			b.LocalTransparencyModifier = 0
			table.insert(pairsOut, { from = a, to = b })
		end
	end
	for _, child in clone:GetChildren() do
		local real = char:FindFirstChild(child.Name)
		if child:IsA("BasePart") and real and real:IsA("BasePart") then
			pose(real, child)
		elseif not (child:IsA("Accessory") or child:IsA("Humanoid") or child:IsA("Clothing") or child:IsA("BodyColors") or child:IsA("ShirtGraphic") or child:IsA("CharacterMesh")) then
			child:Destroy()
		end
	end
	-- accessories can share a name, so match them in order
	local realOnes: { Instance }, copies: { Instance } = {}, {}
	for _, c in char:GetChildren() do
		if c:IsA("Accessory") then
			table.insert(realOnes, c)
		end
	end
	for _, c in clone:GetChildren() do
		if c:IsA("Accessory") then
			table.insert(copies, c)
		end
	end
	for i, c in copies do
		local real = realOnes[i]
		local a = if real then real:FindFirstChild("Handle") else nil
		local b = c:FindFirstChild("Handle")
		if a and b then
			pose(a, b)
		end
	end
	for _, d in clone:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("JointInstance") or d:IsA("Constraint") or d:IsA("ParticleEmitter") or d:IsA("Sound") or d:IsA("Light") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Animator") then
			d:Destroy()
		end
	end
	return clone, pairsOut
end

export type Shot = "Head" | "Body"

function Portrait.new(view: ViewportFrame, shot: Shot)
	local player = Players.LocalPlayer
	local world = Instance.new("WorldModel")
	world.Parent = view
	local cam = Instance.new("Camera")
	cam.FieldOfView = if shot == "Head" then 24 else 26
	cam.Parent = view
	view.CurrentCamera = cam
	view.BackgroundTransparency = 1
	-- a cold key from the upper left and a low, warm fill
	view.LightDirection = Vector3.new(0.7, -0.6, 0.9)
	view.LightColor = Color3.fromRGB(255, 244, 236)
	view.Ambient = Color3.fromRGB(148, 130, 140)

	local links: { Pair } = {}
	local root: BasePart? = nil

	local function pose()
		local r = root
		if not r or not r.Parent then
			return
		end
		-- stand the copy at the origin, facing the camera whatever the real one does
		local _, yaw = r.CFrame:ToOrientation()
		local inv = (CFrame.new(r.Position) * CFrame.Angles(0, yaw, 0)):Inverse()
		for _, l in links do
			l.to.CFrame = inv * l.from.CFrame
		end
	end

	local function build()
		local char = player.Character
		if not char then
			return
		end
		root = char:WaitForChild("HumanoidRootPart", 10) :: BasePart?
		local head = char:WaitForChild("Head", 10) :: BasePart?
		if not root or not head or player.Character ~= char then
			return
		end
		world:ClearAllChildren()
		local clone, found = copy(char)
		if not clone then
			return
		end
		links = found
		pose()
		clone.Parent = world
		if shot == "Head" then
			-- framed on the head's own place, so a character spawning mid-step still faces us
			local at = (clone:FindFirstChild("Head") :: BasePart).CFrame
			local look = at.Position + Vector3.new(0, head.Size.Y * 0.02, 0)
			cam.CFrame = CFrame.lookAt(look + at:VectorToWorldSpace(Vector3.new(0.32, 0.06, -1)).Unit * head.Size.Y * 5.4, look)
		else
			-- far enough back for hats and horns, with some air round them
			local box, size = clone:GetBoundingBox()
			local far = math.clamp(size.Y * 2.7, 15, 24)
			local mid = Vector3.new(0, box.Y, 0)
			cam.CFrame = CFrame.lookAt(mid + Vector3.new(-0.22, 0.05, -1).Unit * far, mid)
		end
	end

	if player.Character then
		task.spawn(build)
	end
	-- once at spawn, and again when the clothes and hair have arrived
	player.CharacterAdded:Connect(function()
		task.wait(0.5)
		build()
	end)
	player.CharacterAppearanceLoaded:Connect(function()
		task.wait(0.2)
		build()
	end)

	if shot == "Body" then
		RunService.RenderStepped:Connect(function()
			local gui = view:FindFirstAncestorOfClass("ScreenGui")
			if gui and gui.Enabled and view.Visible then
				pose()
			end
		end)
	end
end

return Portrait
