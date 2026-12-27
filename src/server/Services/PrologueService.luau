--!strict
-- PrologueService: the wake-up in apartment 302 and the walk out into the street.
-- Stage lives on the Player attribute "PrologueStage" (server-set only):
--   nil -> "Intro"      first spawn: placed in unit 302, movement locked, client plays the wake-up
--       -> "Apartment"  client reports the wake-up finished (or INTRO_TIMEOUT passes); free to move
--       -> "Outside"    the character leaves the apartment building's footprint
-- From "Outside" the hunt thread takes over ("Hunt", "Chase", "Done"); this service never touches it again.
-- PrologueService.stageChanged:Connect(function(player, stage) end) for code that prefers a signal.
-- Studio: set workspace attribute HollowSkipIntro = true to skip all of this while testing other systems.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Hollow.Net)
local Settings = require(ReplicatedStorage.Hollow.Prologue.Settings)
local PlayerState = require(script.Parent.PlayerState)
local Movement = require(script.Parent.Movement)

local PrologueService = {}

-- tiny signal so other services can listen without depending on a shared Signal module
type Listener = (Player, string) -> ()
local listeners: { Listener } = {}
PrologueService.stageChanged = {
	Connect = function(_self, fn: Listener)
		table.insert(listeners, fn)
		return {
			Disconnect = function()
				local i = table.find(listeners, fn)
				if i then
					table.remove(listeners, i)
				end
			end,
		}
	end,
}

local beatEvent: RemoteEvent
local introDoneEvent: RemoteEvent
local apartment: Model? = nil

local function marker(name: string): BasePart?
	local m = apartment and apartment:FindFirstChild("Markers")
	return m and m:FindFirstChild(name) :: BasePart?
end

function PrologueService.getStage(player: Player): string?
	return player:GetAttribute("PrologueStage") :: string?
end

function PrologueService.setStage(player: Player, stage: string)
	if player:GetAttribute("PrologueStage") == stage then
		return
	end
	player:SetAttribute("PrologueStage", stage)
	for _, fn in ipairs(listeners) do
		task.spawn(fn, player, stage)
	end
end

local function skipping(): boolean
	return workspace:GetAttribute("HollowSkipIntro") == true or not Settings.AUTO_START
end

local function placeInApartment(character: Model)
	local spawn = marker("SpawnPoint")
	if not spawn then
		warn("[Prologue] apartment SpawnPoint marker missing; run HollowApartment.build()")
		return
	end
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not root then
		return
	end
	-- stand this avatar's feet on the floor under the marker, whatever its size: root height is
	-- floor + HipHeight + half the root (R15), so short and tall bodies all land on the floor
	-- instead of dropping from (or clipping into) a fixed height
	local hum = character:FindFirstChildOfClass("Humanoid")
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(spawn.Position + Vector3.new(0, 1, 0), Vector3.new(0, -12, 0), params)
	local cf = spawn.CFrame
	if hit and hum then
		local lift = hum.RigType == Enum.HumanoidRigType.R15 and (hum.HipHeight + root.Size.Y / 2) or (root.Size.Y / 2 + 2 + hum.HipHeight)
		cf = CFrame.new(spawn.Position.X, hit.Position.Y + lift + 0.05, spawn.Position.Z) * spawn.CFrame.Rotation
	end
	root.CFrame = cf
end

local function advanceFromIntro(player: Player)
	if PrologueService.getStage(player) ~= "Intro" then
		return
	end
	PrologueService.setStage(player, "Apartment")
	Movement.unlock(player, "Intro")
end

local function onCharacter(player: Player, character: Model)
	if skipping() then
		return
	end
	local stage = PrologueService.getStage(player)
	if stage == nil or stage == "Intro" then
		PrologueService.setStage(player, "Intro")
		PlayerState.set(player, "Hunger", Settings.START_HUNGER)
		Movement.lock(player, "Intro")
		placeInApartment(character)
		task.delay(Settings.INTRO_TIMEOUT, function()
			advanceFromIntro(player)
		end)
	elseif stage == "Apartment" then
		-- died or reset before leaving: wake up at home again, no cutscene
		placeInApartment(character)
	end
end

local function insideZone(pos: Vector3): boolean
	local zone = marker("ApartmentZone")
	if not zone then
		return true
	end
	local lp = zone.CFrame:PointToObjectSpace(pos)
	local h = zone.Size / 2
	return math.abs(lp.X) <= h.X and math.abs(lp.Y) <= h.Y and math.abs(lp.Z) <= h.Z
end

local function setupFridge()
	local fridge = apartment and apartment:FindFirstChild("Fridge", true) :: Model?
	if not fridge then
		return
	end
	local prompt = fridge:FindFirstChildWhichIsA("ProximityPrompt", true)
	local body = fridge:FindFirstChild("Body") :: BasePart?
	local door = fridge:FindFirstChild("Door") :: BasePart?
	local fridgeLight = body and body:FindFirstChild("FridgeLight") :: PointLight?
	if not (prompt and door) then
		return
	end
	-- the door, its handle and the note swing together about the hinge edge (opposite the handle)
	local swingParts: { BasePart } = {}
	for _, n in ipairs({ "Door", "Handle", "Note", "DoorMesh" }) do
		local p = fridge:FindFirstChild(n)
		if p and p:IsA("BasePart") then
			table.insert(swingParts, p)
		end
	end
	local closed: { [BasePart]: CFrame } = {}
	for _, p in ipairs(swingParts) do
		closed[p] = p.CFrame
	end
	local hinge = door.CFrame * CFrame.new(door.Size.X / 2, 0, door.Size.Z / 2)
	local swing = hinge * CFrame.Angles(0, math.rad(-80), 0) * hinge:Inverse()
	local busy = false
	prompt.Triggered:Connect(function(player)
		if busy then
			return
		end
		busy = true
		for _, p in ipairs(swingParts) do
			p.CFrame = swing * closed[p]
		end
		if fridgeLight then
			fridgeLight.Brightness = 1.6
		end
		beatEvent:FireClient(player, "Fridge")
		if player:GetAttribute("TriedHumanFood") ~= true then
			player:SetAttribute("TriedHumanFood", true)
			task.delay(2.5, function()
				PlayerState.add(player, "Hunger", Settings.HUNGER.HUMAN_FOOD)
			end)
		end
		task.delay(4, function()
			for _, p in ipairs(swingParts) do
				p.CFrame = closed[p]
			end
			if fridgeLight then
				fridgeLight.Brightness = 0
			end
			busy = false
		end)
	end)
end

function PrologueService.init()
	beatEvent = Net.event("Prologue", "Beat")
	introDoneEvent = Net.event("Prologue", "IntroDone")
end

function PrologueService.start()
	local lab = workspace:WaitForChild("_HeroLab", 30)
	local root = lab and lab:WaitForChild("Prologue", 30)
	apartment = root and root:WaitForChild("Apartment", 30) :: Model?
	if not apartment then
		warn("[Prologue] workspace._HeroLab.Prologue.Apartment not found; prologue disabled")
		return
	end
	setupFridge()

	introDoneEvent.OnServerEvent:Connect(function(player)
		if not Net.allow(player, "Prologue.IntroDone", 2) then
			return
		end
		advanceFromIntro(player)
	end)

	local function hook(player: Player)
		player.CharacterAdded:Connect(function(c)
			onCharacter(player, c)
		end)
		if player.Character then
			onCharacter(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in ipairs(Players:GetPlayers()) do
		hook(p)
	end

	-- leaving the building = "Outside"
	while true do
		task.wait(0.25)
		for _, player in ipairs(Players:GetPlayers()) do
			if PrologueService.getStage(player) == "Apartment" then
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and not insideZone(root.Position) then
					PrologueService.setStage(player, "Outside")
				end
			end
		end
	end
end

return PrologueService
