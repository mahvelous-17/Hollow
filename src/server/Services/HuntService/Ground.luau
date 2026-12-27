--!strict
-- Runtime side of the chase ground (Workspace._HeroLab.HuntGround, built by ServerStorage.HollowHuntGround).
-- Tags the builder sets:
--   HuntBarrier : Model { Panel (anchored root, visuals welded), Block (invisible collider) } attr DropCF
--   HuntVault   : Model { Wall } low wall the player vaults fast and the Butcher vaults slowly
--   HuntHide    : Model { Inside, Outside } a shed / container / tarp the player can hide in
-- Markers (Markers folder): VictimSeat, ButcherAlley, ButcherDrop, Larder, EscapeZone,
--   CaughtRespawn, GiveUp, Scent1..n
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Hunt"):WaitForChild("HuntConfig"))

local Ground = {}
Ground.__index = Ground

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function within(root: Instance, inst: Instance): boolean
	return inst:IsDescendantOf(root)
end

function Ground.find(): Instance?
	local node: Instance? = workspace
	for _, n in ipairs(Config.GroundPath) do
		node = node and node:FindFirstChild(n)
	end
	return node
end

function Ground.new(root: Instance, session: any)
	local self = setmetatable({}, Ground)
	self.root = root
	self.session = session
	self.markers = root:FindFirstChild("Markers") :: Instance
	self.barriers = {} :: { any }
	self.vaults = {} :: { any }
	self.hides = {} :: { any }
	self.prompts = {} :: { ProximityPrompt }
	self.conns = {} :: { RBXScriptConnection }
	self.hidden = {} :: { [Player]: any }

	for _, m in ipairs(CollectionService:GetTagged("HuntBarrier")) do
		if within(root, m) and m:IsA("Model") then
			local panel = m:FindFirstChild("Panel") :: BasePart
			local block = m:FindFirstChild("Block") :: BasePart
			if panel and block then
				table.insert(self.barriers, {
					model = m,
					panel = panel,
					block = block,
					standCF = panel.CFrame,
					dropCF = m:GetAttribute("DropCF") :: CFrame,
					dropped = false,
					broken = false,
					stash = nil,
				})
			end
		end
	end
	for _, m in ipairs(CollectionService:GetTagged("HuntVault")) do
		if within(root, m) and m:IsA("Model") then
			local wall = m:FindFirstChild("Wall") :: BasePart
			if wall then
				table.insert(self.vaults, { model = m, wall = wall, groundY = wall.Position.Y - wall.Size.Y / 2 })
			end
		end
	end
	for _, m in ipairs(CollectionService:GetTagged("HuntHide")) do
		if within(root, m) and m:IsA("Model") then
			local inside = m:FindFirstChild("Inside") :: BasePart
			local outside = m:FindFirstChild("Outside") :: BasePart
			if inside and outside then
				table.insert(self.hides, { model = m, insidePart = inside, outsidePart = outside, inside = inside.Position, outside = outside.Position, occupant = nil })
			end
		end
	end
	return self
end

function Ground:marker(name: string): BasePart?
	return self.markers and self.markers:FindFirstChild(name) :: BasePart?
end

-- a marker of the apartment thread's prologue building (Apartment.Markers), if it is there
function Ground.apartmentMarker(name: string): BasePart?
	local lab = workspace:FindFirstChild(Config.GroundPath[1])
	if not lab then
		return nil
	end
	for _, d in ipairs(lab:GetDescendants()) do
		if d.Name == "Apartment" and d:FindFirstChild("Markers") then
			local m = (d :: any).Markers:FindFirstChild(name)
			if m and m:IsA("BasePart") then
				return m
			end
		end
	end
	return nil
end

function Ground:scentPath(): { Vector3 }
	local pts = {}
	-- the trail starts at the apartment's front step, wherever that building ends up
	local step = Ground.apartmentMarker("FrontStep")
	if step then
		table.insert(pts, step.Position)
	end
	local i = 1
	while true do
		local m = self:marker("Scent" .. i)
		if not m then
			break
		end
		table.insert(pts, m.Position)
		i += 1
	end
	return pts
end

local function prompt(parent: Instance, action: string, object: string, hold: number?, key: Enum.KeyCode?): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = hold or 0
	p.MaxActivationDistance = Config.Player.InteractRange
	p.RequiresLineOfSight = false
	p.KeyboardKeyCode = key or Enum.KeyCode.E
	p.Style = Enum.ProximityPromptStyle.Custom -- drawn by the HuntController
	p:SetAttribute("HuntPrompt", true)
	p.Parent = parent
	return p
end

function Ground:_connect(sig: RBXScriptSignal, fn: (...any) -> ())
	table.insert(self.conns, sig:Connect(fn))
end

function Ground:_owner(player: Player): boolean
	return player == self.session.player
end

function Ground:_near(player: Player, part: BasePart, range: number): boolean
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	return hrp ~= nil and (hrp.Position - part.Position).Magnitude <= range
end

-- chase interactables on/off ---------------------------------------------------------------
function Ground:enableChase()
	local Net = self.session.net
	for _, b in ipairs(self.barriers) do
		local p = prompt(b.panel, "Topple", "", 0)
		b.prompt = p
		table.insert(self.prompts, p)
		self:_connect(p.Triggered, function(player: Player)
			if not self:_owner(player) or b.dropped or self.session.stage ~= Config.Stages.Chase then
				return
			end
			if not self:_near(player, b.panel, Config.Player.InteractRange + 2) then
				return
			end
			self:dropBarrier(b)
		end)
	end
	for _, v in ipairs(self.vaults) do
		local p = prompt(v.wall, "Vault", "", 0)
		table.insert(self.prompts, p)
		self:_connect(p.Triggered, function(player: Player)
			if not self:_owner(player) or self.session.stage ~= Config.Stages.Chase then
				return
			end
			if player:GetAttribute("HuntHidden") or not self:_near(player, v.wall, Config.Player.InteractRange) then
				return
			end
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not hrp then
				return
			end
			local land = self:vaultLanding(v, hrp.Position)
			local to = land + Vector3.new(0, hrp.Position.Y - v.groundY, 0)
			Net.fire(player, "Vault", { from = hrp.CFrame, to = CFrame.lookAt(to, to + flat(to - hrp.Position)), time = Config.Player.VaultTime })
		end)
	end
	for _, h in ipairs(self.hides) do
		local p = prompt(h.outsidePart, "Hide", h.model:GetAttribute("Label") or "", 0.25)
		h.prompt = p
		table.insert(self.prompts, p)
		self:_connect(p.Triggered, function(player: Player)
			if not self:_owner(player) or self.session.stage ~= Config.Stages.Chase then
				return
			end
			if self.hidden[player] == h then
				self:leaveHide(player)
			elseif not self.hidden[player] and not h.occupant and self:_near(player, h.outsidePart, Config.Player.InteractRange) then
				self:enterHide(player, h)
			end
		end)
	end
end

function Ground:disableChase()
	for _, p in ipairs(self.prompts) do
		p:Destroy()
	end
	self.prompts = {}
	for _, c in ipairs(self.conns) do
		c:Disconnect()
	end
	self.conns = {}
	for player in pairs(self.hidden) do
		self:leaveHide(player)
	end
end

-- barriers ---------------------------------------------------------------------------------
function Ground:dropBarrier(b: any)
	b.dropped = true
	if b.prompt then
		b.prompt.Enabled = false
	end
	local tw = TweenService:Create(b.panel, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = b.dropCF })
	tw:Play()
	local s = Instance.new("Sound")
	s.SoundId = Config.Sounds.BarrierDrop
	s.Volume = 1.3
	s.RollOffMaxDistance = 120
	s.Parent = b.block
	task.delay(0.2, function()
		s:Play()
		Debris:AddItem(s, 4)
		b.block.CanCollide = true
		-- stun him if he was under it
		local bu = self.session.butcher
		if bu and bu.alive then
			local rel = b.block.CFrame:PointToObjectSpace(bu.root.Position)
			local half = b.block.Size / 2
			if math.abs(rel.X) < half.X + 1.8 and math.abs(rel.Z) < half.Z + 1.8 then
				bu:stun()
				self.session:fire("BarrierStun")
			end
		end
	end)
	self.session:fire("BarrierDropped")
end

function Ground:barrierAhead(pos: Vector3, dir: Vector3, range: number): any
	for _, b in ipairs(self.barriers) do
		if b.dropped and not b.broken then
			local to = flat(b.block.Position) - flat(pos)
			local d = to.Magnitude
			if d < range then
				local rel = b.block.CFrame:PointToObjectSpace(pos)
				local half = b.block.Size / 2
				local alongOk = math.abs(rel.X) < half.X + 1 -- in front of the barrier's span
				if alongOk and (d < 3.5 or to.Unit:Dot(dir) > 0.35) then
					return b
				end
			end
		end
	end
	return nil
end

function Ground:breakBarrier(b: any, t: number)
	b.broken = true
	task.delay(t * 0.8, function()
		local s = Instance.new("Sound")
		s.SoundId = Config.Sounds.BarrierBreak
		s.Volume = 1.2
		s.RollOffMaxDistance = 110
		s.Parent = b.block
		s:Play()
		Debris:AddItem(s, 3)
		-- the panel splinters: stash it away and throw some short-lived chunks
		local stash = {}
		for _, d in ipairs(b.model:GetDescendants()) do
			if d:IsA("BasePart") and d ~= b.block then
				table.insert(stash, { part = d, transparency = d.Transparency, collide = d.CanCollide })
				d.Transparency = 1
				d.CanCollide = false
			end
		end
		b.stash = stash
		for k = 1, 7 do
			local c = Instance.new("Part")
			c.Size = Vector3.new(math.random(4, 12) / 10, 0.2, math.random(8, 22) / 10)
			c.CFrame = b.block.CFrame * CFrame.new(math.random(-20, 20) / 10, 1.5, math.random(-10, 10) / 10)
			c.Color = b.panel.Color
			c.Material = b.panel.Material
			c.CanQuery = false
			c.CanTouch = false
			c.CollisionGroup = "Default"
			c.Parent = self.root
			c.AssemblyLinearVelocity = Vector3.new(math.random(-14, 14), math.random(8, 18), math.random(-14, 14))
			c.AssemblyAngularVelocity = Vector3.new(math.random(-10, 10), math.random(-10, 10), math.random(-10, 10))
			Debris:AddItem(c, 3 + k * 0.1)
		end
		b.block.CanCollide = false
		self.session:fire("BarrierBroken")
	end)
end

-- vaults -----------------------------------------------------------------------------------
function Ground:vaultAhead(pos: Vector3, ahead: Vector3, range: number): any
	for _, v in ipairs(self.vaults) do
		local w = v.wall
		local rel = w.CFrame:PointToObjectSpace(pos)
		local relA = w.CFrame:PointToObjectSpace(ahead)
		local half = w.Size / 2
		if math.abs(rel.X) < half.X + 0.5 and math.abs(rel.Z) < range and (rel.Z * relA.Z < 0) then
			return v
		end
	end
	return nil
end

function Ground:vaultLanding(v: any, fromPos: Vector3): Vector3
	local w = v.wall
	local rel = w.CFrame:PointToObjectSpace(fromPos)
	local side = rel.Z >= 0 and -1 or 1
	local x = math.clamp(rel.X, -w.Size.X / 2 + 1.5, w.Size.X / 2 - 1.5)
	local p = w.CFrame:PointToWorldSpace(Vector3.new(x, 0, side * (w.Size.Z / 2 + 2.6)))
	return Vector3.new(p.X, v.groundY, p.Z)
end

-- hiding -----------------------------------------------------------------------------------
function Ground:enterHide(player: Player, h: any)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return
	end
	local bu = self.session.butcher
	h.seenEnter = false
	if bu and bu.alive and bu.state ~= "Search" then
		local ok, seen = pcall(function()
			return bu:_canSee(char, hrp)
		end)
		h.seenEnter = ok and seen and (bu.root.Position - hrp.Position).Magnitude < 45
	end
	h.occupant = player
	self.hidden[player] = h
	self.session.move.lock(player, "HuntHide", { move = true, jump = true, sprint = true, dodge = true })
	hrp.Anchored = true
	hrp.CFrame = h.insidePart.CFrame
	player:SetAttribute("HuntHidden", h.model.Name)
	if h.prompt then
		h.prompt.ActionText = "Leave"
	end
	self.session:fire("Hidden", { hide = h.model })
end

function Ground:leaveHide(player: Player)
	local h = self.hidden[player]
	if not h then
		return
	end
	self.hidden[player] = nil
	h.occupant = nil
	h.seenEnter = false
	if h.prompt then
		h.prompt.ActionText = "Hide"
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		hrp.CFrame = h.outsidePart.CFrame + Vector3.new(0, 0.5, 0)
		hrp.Anchored = false
	end
	player:SetAttribute("HuntHidden", nil)
	self.session.move.unlock(player, "HuntHide")
	self.session:fire("Unhidden")
end

function Ground:hideOf(player: Player): any
	return self.hidden[player]
end

-- helpers ----------------------------------------------------------------------------------
function Ground:clampToGround(p: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ex = {}
	for _, pl in ipairs(game:GetService("Players"):GetPlayers()) do
		if pl.Character then
			table.insert(ex, pl.Character)
		end
	end
	if self.session.butcher then
		table.insert(ex, self.session.butcher.model)
	end
	params.FilterDescendantsInstances = ex
	local hit = workspace:Raycast(p + Vector3.new(0, 8, 0), Vector3.new(0, -30, 0), params)
	return hit and hit.Position or p
end

function Ground:inEscape(player: Player): boolean
	local z = self:marker("EscapeZone")
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not z or not hrp then
		return false
	end
	local rel = z.CFrame:PointToObjectSpace(hrp.Position)
	local h = z.Size / 2
	return math.abs(rel.X) <= h.X and math.abs(rel.Y) <= h.Y + 3 and math.abs(rel.Z) <= h.Z
end

-- put every barrier back standing (after a run)
function Ground:reset()
	for _, b in ipairs(self.barriers) do
		if b.stash then
			for _, s in ipairs(b.stash) do
				s.part.Transparency = s.transparency
				s.part.CanCollide = s.collide
			end
			b.stash = nil
		end
		b.panel.CFrame = b.standCF
		b.block.CanCollide = false
		b.dropped = false
		b.broken = false
	end
end

return Ground
