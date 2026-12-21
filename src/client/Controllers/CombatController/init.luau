--!strict
--[[
	CombatController — client side of Marrow Lash.

	Inputs (ContextActionService, "Hollow_" names):
	  Hollow_CombatLash    M1 / R2 / touch   tap or hold for the 4-hit chain
	  Hollow_CombatSkewer  E  / Y  / touch   thrust + drag, 6 s cooldown

	Responsiveness: the attacker's client plays the pose, tendrils, sound and even
	the impact (predicted with the shared Hitbox query) the frame the button is
	pressed. The server re-runs the hit from its own state and is the only one
	that deals damage; a Combat.Reject rolls back the local combo state.

	Feel: 0.25 s input buffer, soft aim assist toward the nearest target in a
	55 degree cone, a short step-in lunge on each lash, hitstop on both bodies,
	camera shake + FOV kick scaled by move weight, white-to-crimson hit flash,
	damage numbers and a target health bar.
]]

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local Deps = require(Shared:WaitForChild("Deps"))
local Hitbox = require(Shared:WaitForChild("Hitbox"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))
local Poses = require(Shared:WaitForChild("Poses"))

local Fx = require(script:WaitForChild("Fx"))
local Hud = require(script:WaitForChild("Hud"))
local Tendrils = require(script:WaitForChild("Tendrils"))
local Myriad = require(script:WaitForChild("Myriad"))

local CombatController = {}

local player = Players.LocalPlayer
local fxFolder: Folder

local AttackRemote: RemoteEvent
local CastRemote: RemoteEvent
local HitRemote: RemoteEvent
local RejectRemote: RemoteEvent
local FormRemote: RemoteEvent

-- local timeline (os.clock)
local cancelAt = 0
local comboIdx = 0
local lastLashCancel = -math.huge
local finisherLock = 0
local skewerReadyAt = 0
local buffered: { kind: string, at: number }? = nil
local lashHeld = false
local rotateToken = 0
local predictedHits: { [Model]: number } = {}

--- Which kagune renderer a character uses: the segmented Myriad form or the
--- default Marrow tendrils (character attribute KaguneForm, set by the server).
local function isMyriad(model: Model): boolean
	local form = model:GetAttribute("KaguneForm")
	if form == nil then
		-- a fresh character after respawn: the player keeps the chosen form
		local owner = Players:GetPlayerFromCharacter(model)
		form = owner and owner:GetAttribute("KaguneForm")
	end
	return form == "Myriad"
end
local function kagune(model: Model): any
	return if isMyriad(model) then Myriad else Tendrils
end

local AIM_RADIUS = 15
local AIM_CONE = math.cos(math.rad(55))

-- --------------------------------------------------------------- helpers
local function myChar(): (Model?, Humanoid?, BasePart?)
	local c = player.Character
	if not c then
		return nil, nil, nil
	end
	local hum = c:FindFirstChildOfClass("Humanoid")
	local root = c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or hum.Health <= 0 or not root then
		return nil, nil, nil
	end
	return c, hum, root
end

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-3 then f.Unit else Vector3.new(0, 0, -1)
end

--- Camera-forward with soft aim assist toward the best target in a cone.
local function computeAim(char: Model, root: BasePart): Vector3
	local cam = Workspace.CurrentCamera
	local aim = flat(if cam then cam.CFrame.LookVector else root.CFrame.LookVector)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char, fxFolder }
	local best: Vector3? = nil
	local bestScore = -math.huge
	local seen: { [Model]: boolean } = {}
	for _, p in Workspace:GetPartBoundsInRadius(root.Position, AIM_RADIUS, params) do
		local m = p:FindFirstAncestorOfClass("Model")
		if m and not seen[m] then
			seen[m] = true
			local hum = m:FindFirstChildOfClass("Humanoid")
			local r = m:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hum and hum.Health > 0 and r then
				local d = r.Position - root.Position
				local dir = flat(d)
				local dot = dir:Dot(aim)
				if dot >= AIM_CONE then
					local score = dot * 2 - d.Magnitude / AIM_RADIUS
					if score > bestScore then
						bestScore = score
						best = dir
					end
				end
			end
		end
	end
	return best or aim
end

local function pushBody(root: BasePart, velocity: Vector3, duration: number, horizontalOnly: boolean)
	local att = root:FindFirstChild("RootAttachment") :: Attachment?
	if not att then
		return
	end
	local lv = Instance.new("LinearVelocity")
	lv.Name = "CombatPush"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VectorVelocity = velocity
	if horizontalOnly then
		lv.ForceLimitMode = Enum.ForceLimitMode.PerAxis
		lv.MaxAxesForce = Vector3.new(1, 0, 1) * root.AssemblyMass * 3000
	else
		lv.MaxForce = root.AssemblyMass * 3000
	end
	lv.Parent = root
	task.delay(duration, function()
		lv:Destroy()
	end)
end

local function faceAim(hum: Humanoid, root: BasePart, aim: Vector3, holdFor: number)
	rotateToken += 1
	local token = rotateToken
	hum.AutoRotate = false
	root.CFrame = CFrame.lookAt(root.Position, root.Position + aim)
	task.delay(holdFor, function()
		if rotateToken == token and hum.Parent then
			hum.AutoRotate = true
		end
	end)
end

-- --------------------------------------------------------------- impact
local function victimReact(victim: Model, move: MarrowLash.Move)
	local name = if move.heavy then "Knockdown" elseif math.random() < 0.5 then "Flinch" else "FlinchL"
	Poses.play(victim, name)
	Poses.freeze(victim, move.hitstop)
	Fx.hitFlash(victim, move.heavy)
end

local function impactAt(attacker: Model, victim: Model, move: MarrowLash.Move, aim: Vector3, mine: boolean)
	local vroot = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not vroot then
		return
	end
	local pos = vroot.Position + Vector3.new(0, 0.8, 0) - aim * 0.6
	Fx.impact(pos, aim, move.heavy)
	Fx.sound(move.sound.hit, pos)
	Fx.sound("hitWet", pos, if move.heavy then 1.3 else 1)
	victimReact(victim, move)
	Poses.freeze(attacker, move.hitstop)
	kagune(attacker).freeze(attacker, move.hitstop)
	if mine then
		-- combo escalation: level 1 for the light lashes, 2 for the third lash
		-- and the skewer, 3 for the finisher (bigger cut, double air ring)
		local level = if move.heavy then 3 elseif move.id == "Lash3" or move.id == "Skewer" then 2 else 1
		Fx.pop(pos, aim, level, { attacker, victim })
		if move.heavy then
			Fx.speedLines(0.28)
		end
		Fx.shake(move.shake * (1 + 0.25 * level), 0.18 + move.hitstop)
		Fx.punchFov(if move.heavy then 8 else 2.2 + level, 0.2)
	end
end

-- --------------------------------------------------------------- playback
-- Anime slash arc per move: roll tilts the swing plane, mirror flips the sweep.
-- (Kept for Fx.slashArc; Lash moves now use the hook-following Fx.swoosh.)
local ARCS: { [string]: { roll: number, radius: number, mirror: boolean } } = {
	Lash1 = { roll = 0.28, radius = 8.5, mirror = false },
	Lash2 = { roll = -0.55, radius = 8.5, mirror = true },
	Lash3 = { roll = 0.95, radius = 9, mirror = false },
	Lash4 = { roll = math.pi / 2, radius = 10, mirror = true },
}

--- Visual timeline for any attacker. predicted=true for the local player's own moves.
local function playMove(attacker: Model, moveId: string, aim: Vector3, predicted: boolean)
	local move = MarrowLash.Moves[moveId]
	if not move then
		return
	end
	Poses.play(attacker, moveId)
	kagune(attacker).strike(attacker, moveId)
	local root = attacker:FindFirstChild("HumanoidRootPart") :: BasePart?

	-- smooth smear that follows each swinging hook through the fast part of the swing
	local swooshFrom = math.max(move.hitAt - 0.2, 0)
	-- the form is fixed for the whole move, so a switch can't jump the smear
	local myriad = isMyriad(attacker)
	local getTip = if myriad then Myriad.tip else Tendrils.tip
	task.delay(swooshFrom, function()
		if attacker.Parent then
			for side in move.tendrils do
				Fx.swoosh(attacker, side, getTip :: any, move.hitAt - swooshFrom + 0.14, move.heavy)
				if myriad then
					break -- one head, one smear
				end
			end
		end
	end)

	task.delay(move.sound.swingAt, function()
		if root and root.Parent then
			Fx.sound(move.sound.swing, root)
		end
	end)

	if predicted and root and move.lunge > 0 then
		task.delay(math.max(move.hitAt - 0.1, 0), function()
			if root.Parent then
				pushBody(root, aim * move.lunge, 0.12, true)
			end
		end)
	end

	task.delay(math.max(move.hitAt - 0.06, 0), function()
		if not root or not root.Parent then
			return
		end
		local origin = CFrame.lookAt(root.Position, root.Position + Vector3.new(aim.X, 0, aim.Z))
		-- Lash moves draw their slash with the hook-following swoosh above, so the
		-- static arc sprite is no longer stamped on top of it
		if moveId == "Skewer" then
			local at = origin * CFrame.new(0.6, 0.8, -4)
			Fx.shockRing(at.Position, origin.LookVector, 1, 6, 0.16)
			task.delay(0.04, function()
				Fx.shockRing((at * CFrame.new(0, 0, -6)).Position, origin.LookVector, 0.8, 4.5, 0.14)
			end)
			if predicted then
				Fx.speedLines(0.32)
			end
		end
	end)

	-- afterimages trail the dash on the big swings
	if move.heavy or moveId == "Lash3" or moveId == "Skewer" then
		for k = 0, 2 do
			task.delay(math.max(move.hitAt - 0.16, 0) + k * 0.06, function()
				if attacker.Parent then
					Fx.afterimage(attacker, 0.22 + 0.04 * k)
				end
			end)
		end
	end

	task.delay(move.hitAt, function()
		if not attacker.Parent or not root then
			return
		end
		-- the smear flares at the contact frame, hit or miss
		Fx.boostSwoosh(attacker, if move.heavy then 1.3 else 0.9)
		if move.heavy then
			local slamPos = (CFrame.lookAt(root.Position, root.Position + aim) * CFrame.new(0, -2.5, -8)).Position
			Fx.slam(slamPos)
			if predicted then
				Fx.shake(0.45, 0.35)
			end
		end
		if predicted then
			local hum = attacker:FindFirstChildOfClass("Humanoid")
			if not hum or hum.Health <= 0 or Deps.isStunned(attacker) then
				return
			end
			local victims = Hitbox.query(attacker, aim, move.hitbox, { fxFolder })
			if move.pull and #victims > 1 then
				victims = { victims[1] }
			end
			for _, v in victims do
				if not Deps.hasIFrames(v) then
					predictedHits[v] = os.clock()
					impactAt(attacker, v, move, aim, true)
				end
			end
		end
	end)
end

-- --------------------------------------------------------------- input
local function tryAttack(kind: string): boolean
	local char, hum, root = myChar()
	if not char or not hum or not root then
		return false
	end
	if Deps.isStunned(char) or char:GetAttribute("Dodging") == true then
		return false
	end
	local t = os.clock()
	if t < cancelAt then
		if cancelAt - t <= MarrowLash.INPUT_BUFFER then
			buffered = { kind = kind, at = t }
		end
		return false
	end

	local moveId: string
	if kind == "Lash" then
		if t < finisherLock then
			if finisherLock - t <= MarrowLash.INPUT_BUFFER then
				buffered = { kind = kind, at = t }
			end
			return false
		end
		local chained = comboIdx > 0 and comboIdx < 4 and t <= lastLashCancel + MarrowLash.COMBO_WINDOW
		comboIdx = if chained then comboIdx + 1 else 1
		moveId = MarrowLash.LASH_CHAIN[comboIdx]
	else
		if t < skewerReadyAt then
			Hud.pulse("Skewer")
			return false
		end
		moveId = "Skewer"
		comboIdx = 0
		skewerReadyAt = t + MarrowLash.SKEWER_COOLDOWN
	end
	local move = MarrowLash.Moves[moveId]

	cancelAt = t + move.cancelAt
	if kind == "Lash" then
		lastLashCancel = cancelAt
	end
	if moveId == "Lash4" then
		finisherLock = t + move.endAt + MarrowLash.COMBO_RESET
		comboIdx = 4
	end
	buffered = nil

	local aim = computeAim(char, root)
	faceAim(hum, root, aim, move.endAt * 0.85)
	AttackRemote:FireServer(kind, aim)
	playMove(char, moveId, aim, true)
	Hud.setCombo(if moveId == "Skewer" then 0 else comboIdx)
	Hud.pulse(if moveId == "Skewer" then "Skewer" else "Lash")
	return true
end

local function onLash(_: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		lashHeld = true
		tryAttack("Lash")
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		lashHeld = false
	end
	-- pass so click detectors / tools still see the click
	return Enum.ContextActionResult.Pass
end

local function onSkewer(_: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		tryAttack("Skewer")
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

-- --------------------------------------------------------------- remotes
local function onCast(attacker: Model, moveId: string, aim: Vector3)
	if typeof(attacker) ~= "Instance" or attacker == player.Character then
		return
	end
	playMove(attacker, moveId, aim, false)
end

local function onHit(attacker: Model, victim: Model, moveId: string, damage: number, killed: boolean, velocity: Vector3, pos: Vector3)
	if typeof(victim) ~= "Instance" then
		return
	end
	local move = MarrowLash.Moves[moveId]
	if not move then
		return
	end
	local mine = attacker == player.Character
	local aimRoot = attacker and attacker:FindFirstChild("HumanoidRootPart") :: BasePart?
	local aim = if aimRoot then flat(pos - aimRoot.Position) else Vector3.new(0, 0, -1)

	if mine then
		local predictedAt = predictedHits[victim]
		if not predictedAt or os.clock() - predictedAt > 1 then
			impactAt(attacker, victim, move, aim, true) -- server found a hit we missed
		end
		predictedHits[victim] = nil
		Fx.damageNumber(pos, damage, move.heavy, killed)
		Fx.healthBar(victim)
	else
		impactAt(attacker, victim, move, aim, false)
	end

	if victim == player.Character then
		local root = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and typeof(velocity) == "Vector3" then
			pushBody(root, velocity, if move.heavy then 0.22 else 0.14, false)
		end
		Fx.shake(move.shake * 1.2, 0.3)
		-- getting hit cancels our own move locally too (the server already did)
		cancelAt = 0
		comboIdx = 0
		buffered = nil
		Hud.setCombo(0)
	end
end

local function onReject(kind: string, _reason: string)
	if kind == "Lash" then
		comboIdx = 0
		lastLashCancel = -math.huge
		Hud.setCombo(0)
	end
	if kind == "Skewer" and _reason == "cooldown" then
		-- keep local cooldown; server is ahead by at most the leeway
		return
	end
end

-- --------------------------------------------------------------- character watch
local function watchCharacter(char: Model)
	local function sync()
		local out = char:GetAttribute("MarrowOut") == true
		local myriad = isMyriad(char)
		-- the other form goes away at once (it may still be lingering after a strike)
		if myriad then
			Tendrils.hide(char)
		else
			Myriad.hide(char)
		end
		Tendrils.setOut(char, out and not myriad)
		Myriad.setOut(char, out and myriad)
	end
	char:GetAttributeChangedSignal("MarrowOut"):Connect(sync)
	char:GetAttributeChangedSignal("KaguneForm"):Connect(sync)
	sync()
end

local function watchPlayer(p: Player)
	if p.Character then
		watchCharacter(p.Character)
	end
	p.CharacterAdded:Connect(function(c)
		watchCharacter(c)
		if p == player then
			cancelAt, comboIdx, finisherLock, skewerReadyAt = 0, 0, 0, 0
			buffered = nil
			lashHeld = false
			Hud.setCombo(0)
		end
	end)
end

-- --------------------------------------------------------------- lifecycle
function CombatController.init()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "HollowCombatFX"
	fxFolder.Parent = Workspace

	AttackRemote = Deps.event("Combat", "Attack")
	CastRemote = Deps.event("Combat", "Cast")
	HitRemote = Deps.event("Combat", "Hit")
	RejectRemote = Deps.event("Combat", "Reject")
	FormRemote = Deps.event("Combat", "Form")

	local camera: any = nil
	local controllers = script.Parent
	local camModule = controllers and controllers:FindFirstChild("CameraController")
	if camModule and camModule:IsA("ModuleScript") then
		local ok, res = pcall(require, camModule)
		if ok then
			camera = res
		end
	end
	Fx.init(fxFolder, camera)
	Tendrils.init(fxFolder, Fx.emerge)
	Myriad.init(fxFolder, Fx.emerge)
end

--- G / D-pad up: ask the server to switch between the Marrow and Myriad forms.
local function onForm(_: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		local char = player.Character
		if char then
			FormRemote:FireServer(if isMyriad(char) then "Marrow" else "Myriad")
		end
	end
	return Enum.ContextActionResult.Sink
end

function CombatController.start()
	Hud.init()

	ContextActionService:BindAction("Hollow_CombatLash", onLash, true, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)
	ContextActionService:BindAction("Hollow_CombatSkewer", onSkewer, true, Enum.KeyCode.E, Enum.KeyCode.ButtonY)
	ContextActionService:SetTitle("Hollow_CombatLash", "Lash")
	ContextActionService:SetTitle("Hollow_CombatSkewer", "Skewer")
	ContextActionService:BindAction("Hollow_KaguneForm", onForm, true, Enum.KeyCode.G, Enum.KeyCode.DPadUp)
	ContextActionService:SetTitle("Hollow_KaguneForm", "Form")
	ContextActionService:SetPosition("Hollow_KaguneForm", UDim2.new(1, -320, 1, -120))
	ContextActionService:SetPosition("Hollow_CombatLash", UDim2.new(1, -250, 1, -120))
	ContextActionService:SetPosition("Hollow_CombatSkewer", UDim2.new(1, -250, 1, -190))

	CastRemote.OnClientEvent:Connect(onCast)
	HitRemote.OnClientEvent:Connect(onHit)
	RejectRemote.OnClientEvent:Connect(onReject)

	for _, p in Players:GetPlayers() do
		watchPlayer(p)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	-- NPC attackers (later: the Butcher) also use MarrowOut
	CollectionService:GetInstanceAddedSignal("HollowCombatant"):Connect(function(m)
		if m:IsA("Model") then
			watchCharacter(m)
		end
	end)

	RunService.Heartbeat:Connect(function()
		local t = os.clock()
		-- buffered press or held M1 fires as soon as the move becomes cancellable
		if buffered and t - buffered.at > 0.45 then
			buffered = nil
		end
		if t >= cancelAt and t >= finisherLock then
			if buffered then
				tryAttack(buffered.kind)
			elseif lashHeld then
				tryAttack("Lash")
			end
		end
		if comboIdx > 0 and comboIdx < 4 and t > lastLashCancel + MarrowLash.COMBO_WINDOW then
			comboIdx = 0
			Hud.setCombo(0)
		elseif comboIdx == 4 and t >= finisherLock then
			comboIdx = 0
			Hud.setCombo(0)
		end
		Hud.setSkewerCooldown(skewerReadyAt - t, MarrowLash.SKEWER_COOLDOWN)
	end)
end

return CombatController
