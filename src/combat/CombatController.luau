--!strict
--[[
	CombatController — client side of Marrow Lash.

	Inputs (ContextActionService, "Hollow_" names):
	  Hollow_CombatLash    M1 / R2 / touch   tap or hold for the 4-hit chain
	                       with jump held on the 4th: the air combo, a rise and then a slam
	  Hollow_CombatSkewer  E  / Y  / touch   the form's E: Skewer, Burrow or Nightdive
	  Hollow_CombatGuard   R  / L2 / touch   Myriad only: armoured guard, 10 s cooldown
	  Hollow_CombatThird   Z  / R1 / touch   Myriad: Splinter, and again to shatter it
	  Hollow_CombatFourth  X  / X  / touch   Myriad: Fracture, breaks a block
	  Hollow_CombatUltimate V / D-pad left / touch   Myriad: Ten Thousand Thorns, with a full meter
	  Hollow_KaguneDraw    1  / D-pad down / touch   pull the kagune out, again to put it away
	  Hollow_KaguneBlock   F  / L1 / touch   hold: the kagune closes round the body (Combat/Block)
	                                         pressed just before a hit lands: a parry
The dash (Q) and roll are in CharacterController. A dash cuts an attack short from its
cancel point, and an attack cuts a dash short once it is no longer untouchable. Pressed
in the middle of someone's combo it breaks out, if the meter is full (PvP.BREAKOUT_HITS).
	What each input does depends on the kagune form (shared Combat/Kits). Only Draw
	brings the kagune out: while it is away the attacks do nothing at all, and they
	wait until it has finished growing (Kits.readyIn).

	Responsiveness: the attacker's client plays the pose, tendrils, sound and even
	the impact (predicted with the shared Hitbox query) the frame the button is
	pressed. The server re-runs the hit from its own state and is the only one
	that deals damage; a Combat.Reject rolls back the local combo state.

	Feel: a press up to 0.4 s early is kept, soft aim assist toward the nearest target in
	a 55 degree cone, a glide into each hit that stops short of the target
	(CharacterController.strike), a short hitstop that the swing wins back, a view that
	leans with light hits and shakes on heavy ones, hit flash, damage numbers and a
	target health bar.
]]

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local AristocratMoves = require(Shared:WaitForChild("AristocratMoves"))
local AristocratPoses = require(Shared:WaitForChild("AristocratPoses"))
local Courses = require(Shared:WaitForChild("Courses"))
local Gears = require(Shared:WaitForChild("Gears"))
local RatchetMoves = require(Shared:WaitForChild("RatchetMoves"))
local Block = require(Shared:WaitForChild("Block"))
local Deps = require(Shared:WaitForChild("Deps"))
local Hitbox = require(Shared:WaitForChild("Hitbox"))
local Devours = require(Shared:WaitForChild("Devours"))
local Kits = require(Shared:WaitForChild("Kits"))
local SkillTrees = require(Shared:WaitForChild("SkillTrees"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))
local Polarity = require(Shared:WaitForChild("Polarity"))
local Wounds = require(Shared:WaitForChild("Wounds"))
local Sides = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Sides"))
local Poses = require(Shared:WaitForChild("Poses"))
local PvP = require(Shared:WaitForChild("PvP"))
local Push = require(Shared:WaitForChild("Push"))

local Fx = require(script:WaitForChild("Fx"))
local Hud = require(script:WaitForChild("Hud"))
local ShiftlockIcon = require(script.Parent:WaitForChild("ShiftlockIcon"))
local Tendrils = require(script:WaitForChild("Tendrils"))
local Myriad = require(script:WaitForChild("Myriad"))
local Bellwether = require(script:WaitForChild("Bellwether"))
local Stormline = require(script:WaitForChild("Stormline"))
local PolarityFX = require(script:WaitForChild("PolarityFX"))
local LanternWings = require(script:WaitForChild("LanternWings"))
local ExecutionerTail = require(script:WaitForChild("ExecutionerTail"))
local WoundFX = require(script:WaitForChild("WoundFX"))
local Aristocrat = require(script:WaitForChild("Aristocrat"))
local Omen = require(script:WaitForChild("Omen"))
local Ratchet = require(script:WaitForChild("Ratchet"))
local SurgeFX = require(script:WaitForChild("SurgeFX"))
local MyriadAudio = require(script:WaitForChild("MyriadAudio"))
local KaguneVoice = require(script:WaitForChild("KaguneVoice"))

local CombatController = {}

local player = Players.LocalPlayer
local fxFolder: Folder

local AttackRemote: RemoteEvent
local CastRemote: RemoteEvent
local HitRemote: RemoteEvent
local RejectRemote: RemoteEvent
local FormRemote: RemoteEvent
local EruptRemote: RemoteEvent
local DrawRemote: RemoteEvent
local BlockRemote: RemoteEvent
local BreakoutRemote: RemoteEvent
local PolarRemote: RemoteEvent
local WoundRemote: RemoteEvent

-- local timeline (os.clock)
local cancelAt = 0
local comboIdx = 0
local lastLashCancel = -math.huge
local finisherLock = 0
local airUntil = 0 -- our Rise has landed: the next lash is the Drop, until then
local rising = false -- a Rise is out and has not landed yet
local readyAt: { [string]: number } = {} -- by move id
local asked: { [string]: string } = {} -- by input, the last ability we started
local spentPin = 0 -- the PinnedUntil we have already used
local swung: { id: string, lands: number }? = nil -- our last swing, for Sleight to drop
-- when each model last dropped its own swing (Sleight): the later beats of that swing check it
local droppedAt: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local inDynamo = false
local inRedline = false
local comboed = false -- what stuns us is a hit, not a parry: Molt gets out of it
local stunWas: any = nil -- our stun before Molt, in case the server refuses
local buffered: { kind: string, at: number }? = nil
local lashHeld = false
-- pulling the kagune out: what we last asked the server for, until it answers
local askedDrawn: boolean? = nil
local askedUntil = 0
local drawQueuedAt = -math.huge -- pressed during an attack: done when the attack ends
local DRAW_QUEUE = 1
-- the block: F down, and what we last told the server (shown at once)
local blockHeld = false
local blockWanted = false
local blockSentAt = 0
local blockRetryAt = 0
local BLOCK_RESEND = 0.4 -- the server's answer should have arrived by now
local blockShown: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local rotateToken = 0
local movement: any = nil -- foundation CharacterController, if present
local camera: any = nil -- foundation CameraController, if present
local guardTurnAt = 0 -- while blocking: next time the body turns to the nearest target
-- hits already shown for a victim that the server has not confirmed yet
local predictedHits: { [Model]: { n: number, at: number } } = {}
local function notePredicted(victim: Model)
	local p = predictedHits[victim]
	local t = os.clock()
	predictedHits[victim] = { n = if p and t - p.at < 1 then p.n + 1 else 1, at = t }
end

--- Which kagune a character wears: "Marrow" (the default), "Myriad", "Lantern" or "Executioner"
--- (character attribute KaguneForm, set by the server).
local function formOf(model: Model): string
	local form = model:GetAttribute("KaguneForm")
	if form == nil then
		-- a fresh character after respawn: the player keeps the chosen form
		local owner = Players:GetPlayerFromCharacter(model)
		form = owner and owner:GetAttribute("KaguneForm")
	end
	return if form == "Myriad" or form == "Lantern" or form == "Bellwether" or form == "Stormline" or form == "Executioner" or form == "Aristocrat" or form == "Omen" or form == "Ratchet" then form else "Marrow"
end

--- How this character holds a block.
local function blockPose(model: Model): string
	local form = formOf(model)
	return if form == "Bellwether" then "Bulwark" elseif form == "Ratchet" then "Bar" else "Block"
end
local function isMyriad(model: Model): boolean
	return formOf(model) == "Myriad"
end
local function isMarrow(model: Model): boolean
	return formOf(model) == "Marrow"
end
local RENDERERS: { [string]: any } = { Marrow = Tendrils, Myriad = Myriad, Lantern = LanternWings, Bellwether = Bellwether, Stormline = Stormline, Executioner = ExecutionerTail, Aristocrat = Aristocrat, Omen = Omen, Ratchet = Ratchet }
local function kagune(model: Model): any
	return RENDERERS[formOf(model)]
end

local AIM_RADIUS = 15
local DIVE_RADIUS = 23 -- for moves that travel (Nightdive)
local AIM_CONE = math.cos(math.rad(55))

-- --------------------------------------------------------------- helpers
local function myChar(): (Model?, Humanoid?, BasePart?)
	local c = player.Character
	if not c then
		return nil, nil, nil
	end
	local hum = c:FindFirstChildOfClass("Humanoid")
	local root = c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or hum.Health <= 0 or not root or c:GetAttribute("Downed") == true or c:GetAttribute("Devouring") == true then
		return nil, nil, nil
	end
	return c, hum, root
end

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-3 then f.Unit else Vector3.new(0, 0, -1)
end

--- Where an attack goes, with soft aim assist toward the best target in a cone. In shiftlock
--- that is where the camera looks; with a free camera, where the player is heading. Standing
--- still with a free camera, any target close by will do, the ones in front first.
--- `all` looks for a target all round the body instead (blocking) and returns nil without one.
--- Also returns the root of the target it chose.
local function computeAim(char: Model, root: BasePart, all: boolean?, reach: number?): (Vector3?, BasePart?)
	local radius = reach or AIM_RADIUS
	local cam = Workspace.CurrentCamera
	local hum = char:FindFirstChildOfClass("Humanoid")
	local toward = root.CFrame.LookVector
	local wide = all
	if cam and (not camera or camera.isShiftLocked()) then
		toward = cam.CFrame.LookVector
	elseif hum and hum.MoveDirection.Magnitude > 0.1 then
		toward = hum.MoveDirection
	else
		wide = true
	end
	local aim = flat(toward)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char, fxFolder }
	local best: Vector3? = nil
	local target: BasePart? = nil
	local bestScore = -math.huge
	local seen: { [Model]: boolean } = {}
	for _, p in Workspace:GetPartBoundsInRadius(root.Position, radius, params) do
		local m = p:FindFirstAncestorOfClass("Model")
		if m and not seen[m] then
			seen[m] = true
			local hum = m:FindFirstChildOfClass("Humanoid")
			local r = m:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hum and hum.Health > 0 and r and PvP.canHurt(char, m) then
				local d = r.Position - root.Position
				local dir = flat(d)
				local dot = dir:Dot(aim)
				if wide or dot >= AIM_CONE then
					local score = (if all then 0 elseif wide then dot * 0.5 else dot * 2) - d.Magnitude / radius
					if score > bestScore then
						bestScore = score
						best = dir
						target = r
					end
				end
			end
		end
	end
	return best or (if all then nil else aim), target
end

local function faceAim(hum: Humanoid, root: BasePart, aim: Vector3, holdFor: number)
	if movement then
		movement.face(aim, holdFor) -- the body swings round during the wind-up
		return
	end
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

-- Load inside the deferred visual task so combat never waits for the renderer.
local USE_MARROW_SOUND_MIX = true
local function mixedMarrow(moveId: string, attacker: Model): boolean
	return USE_MARROW_SOUND_MIX and (moveId == "Lash4" or moveId == "Skewer") and isMarrow(attacker)
end

local USE_SKEWER_VFX = true
local USE_SEVERANCE = true -- false restores the original MarrowFourth rupture
local function marrowFourth(layer: string, ...: any)
	if USE_SEVERANCE and layer == "rupture" then return end
	local renderer: any = if USE_SEVERANCE then require(script.Severance) else require(script.MarrowFourth)
	renderer[layer](fxFolder, ...)
end

-- --------------------------------------------------------------- impact
-- when each model's attack was last stopped short; the later beats of that attack check it
local stoppedAt: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

--- A parry or a hit ends the attack of `model`: its kagune springs back and its trail ends.
local function stopMove(model: Model)
	stoppedAt[model] = os.clock()
	kagune(model).deflect(model)
	KaguneVoice.stop(model)
	Fx.endSwoosh(model)
end

local function victimReact(victim: Model, move: MarrowLash.Move, crimson: boolean)
	local flying = Poses.playing(victim)
	if move.still and (flying == "Knockdown" or flying == "Launched") then
		return -- they are still falling from the first cut
	end
	local name = if move.react then move.react elseif move.launch then "Launched" elseif move.heavy then "Knockdown" elseif math.random() < 0.5 then "Flinch" else "FlinchL"
	Poses.play(victim, name)
	Poses.freeze(victim, move.hitstop)
	if not crimson then Fx.hitFlash(victim, move.heavy) end
end

--- The target of a Drop meets the road.
local function crash(victim: Model, vroot: BasePart, noRocks: boolean?)
	local chars: { Instance } = { victim, fxFolder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(chars, p.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = chars
	params.RespectCanCollide = true
	local ground = Workspace:Raycast(vroot.Position, Vector3.new(0, -40, 0), params)
	if not ground then
		return
	end
	task.delay(math.max(ground.Distance - 3, 0) / Push.SLAM_SPEED, function()
		Fx.slam(ground.Position, noRocks)
		Fx.sound("slam", ground.Position)
		local cam = Workspace.CurrentCamera
		if cam and (cam.CFrame.Position - ground.Position).Magnitude < 60 then
			Fx.shake(0.5, 0.3)
		end
	end)
end

--- Our Rise has a target: go up with it.
local function riseWith(root: BasePart, move: MarrowLash.Move)
	if rising then
		rising = false
		airUntil = os.clock() + MarrowLash.AIR_TIME
		Push.hover(root, move.launch :: number, MarrowLash.AIR_TIME)
	end
end

local leanSide = 1
local function impactAt(attacker: Model, victim: Model, move: MarrowLash.Move, aim: Vector3, mine: boolean, guarded: boolean?)
	local vroot = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not vroot then
		return
	end
	local pos = vroot.Position + Vector3.new(0, 0.8, 0) - aim * 0.6
	local from = attacker:FindFirstChild("HumanoidRootPart") :: BasePart?
	local blocked = from ~= nil and Block.covers(victim, from.Position)
	if blocked then
		kagune(victim).shudder(victim)
	end
	local armour = victim:GetAttribute("ArmourUntil")
	local armoured = not move.heavy and type(armour) == "number" and armour > Deps.now()
	if guarded or blocked or armoured or Kits.isGuarding(victim, Deps.now()) then
		Fx.guard(pos - aim * 1.6, aim)
		if not KaguneVoice.guard("guard", formOf(attacker), formOf(victim), pos - aim * 1.6, attacker) then
			MyriadAudio.guarded(pos - aim * 1.6)
		end
		Poses.freeze(attacker, move.hitstop)
		kagune(attacker).freeze(attacker, move.hitstop)
		if mine then
			ShiftlockIcon.hit("guard")
			Fx.shake(move.shake * 0.8, 0.15)
			if blocked and move.heavy and not move.breaks and swung and swung.id == move.id
				and Block.cost(move.damage, true) < Block.guardOf(victim, Deps.now()) then
				cancelAt = math.max(cancelAt, swung.lands + Block.HEAVY_OPEN) -- the server does the same
			end
		end
		return
	end
	if move.pins and isMyriad(attacker) then
		Myriad.pin(victim, aim, move.pins)
	elseif move.pinned then
		Myriad.shatter(victim, pos)
	end
	if move.launch then
		SurgeFX.rise(attacker, victim, move.hitstop)
		if mine and from then
			riseWith(from, move)
		end
	elseif move.slam then
		crash(victim, vroot, formOf(attacker) == "Executioner")
	end
	local skewerVfx = USE_SKEWER_VFX and move.id == "Skewer" and isMarrow(attacker)
	local ratchet = formOf(attacker) == "Ratchet"
	local aristocrat = formOf(attacker) == "Aristocrat" or formOf(attacker) == "Omen" or ratchet -- these draw their own contact
	local crimson = skewerVfx or aristocrat or (move.id == "Lash4" and isMarrow(attacker))
	if not crimson then Fx.impact(pos, aim, move.heavy) end
	if not KaguneVoice.hit(move.id, pos, attacker) and not MyriadAudio.hit(move.id, pos) then
		Fx.sound(move.sound.hit, pos)
		Fx.sound("hitWet", pos, if move.heavy then 1.3 else 1)
	end
	victimReact(victim, move, crimson)
	if formOf(attacker) == "Stormline" then
		Stormline.hit(attacker, victim, pos, aim, move.heavy)
	elseif formOf(attacker) == "Bellwether" then
		Bellwether.hit(attacker, pos, aim, move.heavy)
	elseif formOf(attacker) == "Aristocrat" then
		Aristocrat.hit(attacker, victim, pos, aim, move.id)
	elseif ratchet then
		Ratchet.hit(attacker, victim, pos, aim, move.id)
	elseif formOf(attacker) == "Omen" then
		Omen.hit(attacker, victim, pos, aim, move.id)
	elseif formOf(attacker) == "Executioner" then
		ExecutionerTail.hit(attacker, victim, pos, aim, move.id)
	elseif isMyriad(attacker) then
		Myriad.hit(attacker, pos, aim, move.heavy)
	end
	Poses.freeze(attacker, move.hitstop)
	kagune(attacker).freeze(attacker, move.hitstop)
	if mine then
		ShiftlockIcon.hit(if move.heavy then "heavy" else "light")
		-- combo escalation: level 1 for the light lashes, 2 for the third lash
		-- and the skewer, 3 for the finisher (bigger cut, double air ring)
		local level = move.level or if move.heavy then 3 elseif move.id == "Lash3" or move.id == "Skewer" then 2 else 1
		if not skewerVfx and not aristocrat then Fx.pop(pos, aim, level, { attacker, victim }) end
		if move.heavy then
			Fx.speedLines(0.28)
		end
		if move.heavy then
			Fx.shake(move.shake * (1 + 0.25 * level), 0.18 + move.hitstop)
			Fx.punchFov(8, 0.24)
		else
			-- several of these land each second: the view leans with the blow instead of rattling
			Fx.shake(move.shake * 0.35, 0.14)
			Fx.punchFov(1 + 0.6 * level, 0.22)
			if camera then
				leanSide = -leanSide
				camera.footfall(0.8 + 0.15 * level, leanSide)
			end
		end
	end
end

--- A parry: the blow rings off the guard and the attacker reels, open to an answer.
local function onParried(attacker: Model, victim: Model, move: MarrowLash.Move, aim: Vector3, velocity: Vector3)
	local vroot = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not vroot then
		return
	end
	local pos = vroot.Position + Vector3.new(0, 0.8, 0) - aim * 2.2
	Fx.guard(pos, aim)
	Fx.guard(pos, -aim)
	if not KaguneVoice.guard("parry", formOf(attacker), formOf(victim), pos) then
		Fx.sound("parry", pos)
		MyriadAudio.guarded(pos)
	end
	kagune(victim).shudder(victim)
	stopMove(attacker)
	local guard = Poses.playing(victim)
	if guard == "Brace" then
		if victim == player.Character then
			cancelAt = os.clock() -- free to answer
		end
	elseif guard ~= "Palate" then -- its own answer follows
		Poses.play(victim, "Parry")
	end
	Poses.play(attacker, "Reel")
	Poses.freeze(victim, 0.06)
	Poses.freeze(attacker, 0.06)
	task.delay(0.55, function()
		if blockShown[victim] and Poses.playing(victim) == nil then
			Poses.play(victim, blockPose(victim)) -- F is still down
		end
	end)
	if attacker == player.Character then
		comboed = false
		cancelAt, comboIdx, buffered, airUntil = 0, 0, nil, 0
		if movement then
			movement.endStrike()
		end
		Hud.setCombo(0)
		local root = attacker:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			Push.apply(root, velocity, Push.PARRY_TIME)
		end
		Fx.shake(0.7, 0.3)
	elseif victim == player.Character then
		Fx.healthBar(attacker) -- who is open, and how much they have left
		ShiftlockIcon.hit("heavy")
		Fx.shake(0.35, 0.18)
		Fx.punchFov(4, 0.2)
	end
end

--- Someone dashed through a hit: the attacker stumbles past them.
local function onSlipped(attacker: Model, victim: Model)
	local vroot = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
	stopMove(attacker)
	Poses.play(attacker, "Reel")
	if vroot then
		Fx.shockRing(vroot.Position, Vector3.yAxis, 1, 6, 0.2)
		Fx.sound("swingHeavy", vroot.Position)
	end
	if attacker == player.Character then
		comboed = false
		cancelAt, comboIdx, buffered, airUntil = 0, 0, nil, 0
		if movement then
			movement.endStrike()
		end
		Hud.setCombo(0)
		Fx.shake(0.4, 0.2)
	elseif victim == player.Character then
		Fx.healthBar(attacker) -- who is open
		ShiftlockIcon.hit("heavy")
		Fx.punchFov(5, 0.25)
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

local marrowRed = Color3.fromRGB(155, 5, 30)
local marrowInk = Color3.fromRGB(51, 3, 20)
local marrowDark = Color3.fromRGB(81, 4, 24)
local marrowPale = Color3.fromRGB(232, 173, 164)

-- Fx draws the shared swoosh at Last + 5 and rewrites Color each frame.
-- Recolor only the host(s) made by this synchronous Marrow call.
local paletteId = 0
local function tintMarrowRibbon(host: BasePart)
	local colors = {
		edge = ColorSequence.new(marrowInk),
		body = ColorSequence.new(marrowRed),
		core = ColorSequence.new(Color3.fromRGB(192, 23, 43)),
		accent = ColorSequence.new(marrowPale),
	}
	local layers: { { beam: Beam, core: boolean, tint: ColorSequence } } = {}
	for _, child in host:GetChildren() do
		if not child:IsA("Beam") then continue end
		-- Original Fx layer brightnesses: halo 1.2, body 2, core 3.
		local core = child.Brightness > 2.5
		local edge = child.Brightness < 1.5
		child.LightEmission = 0
		child.Brightness = if edge then 0.8 elseif core then 0.92 else 1
		table.insert(layers, {
			beam = child, core = core,
			tint = if core then colors.core elseif edge then colors.edge else colors.body,
		})
	end
	paletteId += 1
	local key = "HollowMarrowPalette" .. tostring(paletteId)
	RunService:BindToRenderStep(key, Enum.RenderPriority.Last.Value + 6, function()
		if not host.Parent then
			RunService:UnbindFromRenderStep(key)
			return
		end
		for _, layer in layers do
			local beam = layer.beam
			if beam.Enabled then
				local thin = layer.core and math.max(beam.Width0, beam.Width1) <= 0.2
				beam.Color = if thin then colors.accent else layer.tint
			end
		end
	end)
end

local function marrowSwoosh(attacker: Model, side: string, getTip: any, duration: number, heavy: boolean)
	local existing: { [Instance]: boolean } = {}
	for _, item in fxFolder:GetChildren() do existing[item] = true end
	Fx.swoosh(attacker, side, getTip, duration, heavy)
	for _, item in fxFolder:GetChildren() do
		if not existing[item] and item.Name == "Swoosh" and item:IsA("BasePart") then
			tintMarrowRibbon(item)
		end
	end
end


--- The local player's own hit, shown at once; the server confirms it later.
local function predictHit(attacker: Model, move: MarrowLash.Move, aim: Vector3)
	local hum = attacker:FindFirstChildOfClass("Humanoid")
	if not attacker.Parent or not hum or hum.Health <= 0 or Deps.isStunned(attacker) then
		return
	end
	local victims = Hitbox.query(attacker, aim, move.hitbox, { fxFolder })
	if move.fan then
		victims = Hitbox.inFan((attacker:FindFirstChild("HumanoidRootPart") :: BasePart).Position, aim, move.fan, victims)
	end
	if move.pull and #victims > 1 then
		victims = { victims[1] } -- as on the server: a pull takes the first body in line
	end
	for _, v in victims do
		if not Deps.hasIFrames(v) and PvP.canHurt(attacker, v) then
			notePredicted(v)
			impactAt(attacker, v, move, aim, true)
		end
	end
end

--- The extra beats of a Myriad or Bellwether move: a trail per tail, and the later hits.
local function playMyriadExtras(attacker: Model, root: BasePart?, move: MarrowLash.Move, aim: Vector3, predicted: boolean, live: () -> boolean)
	local own = isMyriad(attacker) -- Myriad draws its own trails, thorns and bursts (MyriadFX)
	for _, smear in if own then {} else move.smears or {} do
		task.delay(smear.from, function()
			if live() then
				Fx.swoosh(attacker, smear.side, kagune(attacker).tip, smear.to - smear.from, move.heavy)
			end
		end)
	end
	for _, more in move.hits or {} do
		if predicted then
			task.delay(more.at, predictHit, attacker, move, aim)
		end
	end
	if move.braid then
		task.delay(move.hitAt - 0.04, function()
			if root and root.Parent then
				Fx.wake(root.Position, aim) -- the road splits along its path
			end
		end)
	end
	if move.id == "Bristle" then
		task.delay(move.hitAt, function()
			if root and root.Parent then
				Fx.slam(root.Position - Vector3.new(0, 2.5, 0), true) -- dust off the road
			end
		end)
	end
end

--- Visual timeline for any attacker. predicted=true for the local player's own moves.
local function playMove(attacker: Model, moveId: string, aim: Vector3, predicted: boolean)
	local move = Kits.find(moveId)
	if not move then
		return
	end
	if moveId == "Carve" then
		move = AristocratMoves.carve(#Courses.read(attacker, Deps.now()))
	elseif moveId == "Overwind" then
		move = RatchetMoves.overwind(Gears.teeth(attacker, Deps.now()))
	end
	move = SkillTrees.tune(attacker, move) -- its reach, for the hit shown at once
	if moveId ~= "Polarity" then
		Poses.play(attacker, moveId)
	end
	kagune(attacker).strike(attacker, moveId)
	local root = attacker:FindFirstChild("HumanoidRootPart") :: BasePart?

	local started = os.clock()
	local function live(): boolean -- still going: not parried, nor hit out of it
		return attacker.Parent ~= nil and (stoppedAt[attacker] or -math.huge) < started
	end
	if moveId == "Polarity" then
		PolarityFX.cast(attacker, live) -- the pose depends on what it will do
	elseif moveId == "Dynamo" then
		PolarityFX.dynamo(attacker)
	end
	playMyriadExtras(attacker, root, move, aim, predicted, live)

	-- smooth smear that follows each swinging hook through the fast part of the swing
	local swooshFrom = math.max(move.hitAt - 0.2, 0)
	-- the form is fixed for the whole move, so a switch can't jump the smear
	-- (the Lantern Moth draws its own: a sheet of fire behind the wing; so does Executioner)
	local form = formOf(attacker)
	local marrow = form == "Marrow"
	local crimson = moveId == "Lash4" and marrow
	local mixThisCast = mixedMarrow(moveId, attacker)
	local skewerVfx = USE_SKEWER_VFX and moveId == "Skewer" and marrow
	if skewerVfx then
		task.defer(function() require(script.SkewerVFX).cast(attacker, move.hitAt) end)
	end
	local getTip = RENDERERS[form].tip
	task.delay(swooshFrom, function()
		if live() then
			for side in (if move.smears or skewerVfx or form == "Lantern" or form == "Executioner" then {} else move.tendrils) do
				if crimson then
					task.defer(marrowFourth, "streak", attacker, side, move.hitAt - swooshFrom + 0.14)
				elseif marrow and moveId ~= "Lash4" and moveId ~= "Skewer" then
					marrowSwoosh(attacker, side, getTip, move.hitAt - swooshFrom + 0.14, move.heavy)
				else
					Fx.swoosh(attacker, side, getTip :: any, move.hitAt - swooshFrom + 0.14, move.heavy)
				end
			end
		end
	end)

	local function still(): boolean
		local hum = attacker:FindFirstChildOfClass("Humanoid")
		return hum ~= nil and hum.Health > 0 and not Deps.isStunned(attacker)
	end
	local voiced = KaguneVoice.move(moveId, attacker, still)
		or MyriadAudio.move(moveId, root, if move.guard then move.guard.to else move.endAt, still)
	if not voiced then
		task.delay(move.sound.swingAt, function()
			if root and root.Parent and live() then
				if mixThisCast then
					require(script.MarrowSoundMix).swing(moveId, root)
					return
				end
				Fx.sound(move.sound.swing, root)
			end
		end)
	end

	task.delay(math.max(move.hitAt - 0.06, 0), function()
		if not root or not root.Parent or not live() then
			return
		end
		local origin = CFrame.lookAt(root.Position, root.Position + Vector3.new(aim.X, 0, aim.Z))
		-- Lash moves draw their slash with the hook-following swoosh above, so the
		-- static arc sprite is no longer stamped on top of it
		if moveId == "Skewer" and not skewerVfx then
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
	if (move.heavy and move.step > 0) or moveId == "Lash3" or (moveId == "Skewer" and not skewerVfx) then
		for k = 0, 2 do
			task.delay(math.max(move.hitAt - 0.16, 0) + k * 0.06, function()
				if attacker.Parent and (droppedAt[attacker] or -math.huge) < started then
					Fx.afterimage(attacker, 0.22 + 0.04 * k, if form == "Stormline" then Stormline.glow(attacker) elseif form == "Bellwether" then Bellwether.GLOW elseif form == "Myriad" then Myriad.GLOW elseif form == "Omen" then Omen.GLOW elseif form == "Aristocrat" then Aristocrat.GLOW elseif form == "Ratchet" then Ratchet.GLOW else nil)
				end
			end)
		end
	end

	task.delay(move.hitAt, function()
		if not attacker.Parent or not root or (droppedAt[attacker] or -math.huge) >= started then
			return
		end
		-- the smear flares at the contact frame, hit or miss
		if not crimson and not skewerVfx then Fx.boostSwoosh(attacker, if move.heavy then 1.3 else 0.9) end
		if move.heavy and not move.smears and not move.slam then
			local slamPos = (CFrame.lookAt(root.Position, root.Position + aim) * CFrame.new(0, -2.5, -8)).Position
			if crimson and isMarrow(attacker) then
				task.defer(marrowFourth, "rupture", slamPos, aim, attacker)
			else
				Fx.slam(slamPos, (moveId == "Lash4" and isMarrow(attacker)) or form == "Executioner")
			end
			if predicted then
				Fx.shake(0.45, 0.35)
			end
		end
		if predicted and move.smears then
			if not move.burrow and not move.harmless and not move.pinned then
				predictHit(attacker, move, aim)
			end
		elseif predicted then
			local hum = attacker:FindFirstChildOfClass("Humanoid")
			if not hum or hum.Health <= 0 or Deps.isStunned(attacker) then
				return
			end
			local victims = Hitbox.query(attacker, aim, move.hitbox, { fxFolder })
			if move.pull and #victims > 1 then
				victims = { victims[1] }
			end
			for _, v in victims do
				if not Deps.hasIFrames(v) and PvP.canHurt(attacker, v) then
					notePredicted(v)
					impactAt(attacker, v, move, aim, true)
				end
			end
		end
	end)
end

--- Devouring, looks only: the form's own way of doing it (Kits: Feast). Its beats are in Devours.
function CombatController.devour(attacker: Model)
	local id = Kits.of(attacker).Feast
	Poses.play(attacker, id)
	kagune(attacker).strike(attacker, id)
	local feast = Devours.Feasts[id]
	if not feast or not isMarrow(attacker) then
		return -- the other forms draw their own trails
	end
	local started = os.clock()
	for _, beat in feast.beats do
		if beat.side then
			task.delay(beat.at - 0.16, function()
				if attacker.Parent and (stoppedAt[attacker] or -math.huge) < started then
					marrowSwoosh(attacker, beat.side :: string, RENDERERS.Marrow.tip, 0.22, true)
				end
			end)
		end
	end
end

--- One beat of it landed on `victim`: what this kagune leaves where it hits.
function CombatController.devourHit(attacker: Model, victim: Model, pos: Vector3, aim: Vector3, heavy: boolean)
	local form = formOf(attacker)
	if form == "Stormline" then
		Stormline.hit(attacker, victim, pos, aim, heavy)
	elseif form == "Bellwether" then
		Bellwether.hit(attacker, pos, aim, heavy)
	elseif form == "Aristocrat" then
		Aristocrat.hit(attacker, victim, pos, aim, if heavy then "Digestif" else "Delicacy")
	elseif form == "Ratchet" then
		Ratchet.hit(attacker, victim, pos, aim, if heavy then "Deadfall" else "Notch")
	elseif form == "Omen" then
		Omen.hit(attacker, victim, pos, aim, if heavy then "Interment" else "Lychgate")
	elseif form == "Myriad" then
		Myriad.hit(attacker, pos, aim, heavy)
	end
end

--- It was interrupted: the kagune springs back.
function CombatController.stopDevour(attacker: Model)
	stopMove(attacker)
end

-- --------------------------------------------------------------- input
--- Whether our kagune is out, or on its way out or in.
local function isDrawn(char: Model): boolean
	if askedDrawn ~= nil and os.clock() < askedUntil then
		return askedDrawn
	end
	return char:GetAttribute("MarrowOut") == true
end

--- Close or open the kagune round a character.
local function showBlock(model: Model, on: boolean)
	if (blockShown[model] == true) == on then
		return
	end
	blockShown[model] = if on then true else nil
	if on then
		kagune(model).block(model, true)
		Poses.play(model, blockPose(model))
	else
		-- all of them: the form may have changed since it closed
		for _, renderer in RENDERERS do
			renderer.block(model, false)
		end
		local pose = Poses.playing(model)
		if pose == "Block" or pose == "Bulwark" then
			Poses.play(model, "Unblock")
		elseif pose == "Bar" then
			Poses.play(model, "Lower")
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and not KaguneVoice.block(model, formOf(model), on) then
		MyriadAudio.block(root, on)
	end
end

--- Every frame: block while F is down and nothing else is going on, tell the server
--- about every change, and tell it again if its state does not follow.
local function updateBlock(t: number)
	local char = player.Character
	if not char then
		return
	end
	local now = Deps.now()
	local want = blockHeld
		and myChar() ~= nil
		and isDrawn(char)
		and Kits.readyIn(char, now) == 0
		and t >= cancelAt -- the block cuts the recovery of an attack short, like a dash
		and t >= blockRetryAt
		and not (movement and movement.isEvading())
		and not Deps.isStunned(char)
		and not Block.isBroken(char, now)
	if want ~= blockWanted or (t - blockSentAt > BLOCK_RESEND and (char:GetAttribute("Blocking") == true) ~= want) then
		blockWanted, blockSentAt = want, t
		if want then
			buffered = nil
		end
		BlockRemote:FireServer(want)
	end
	showBlock(char, want)
	-- the shell only covers the front, so keep it toward whoever is close. In shiftlock the
	-- player aims it with the camera.
	if want and movement and t >= guardTurnAt and not (camera and camera.isShiftLocked()) then
		guardTurnAt = t + 0.1
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local toward = if root then computeAim(char, root, true) else nil
		if toward then
			movement.face(toward, 0.2)
		end
	end
	local guard = Block.guardOf(char, now)
	Hud.setGuard(guard / Block.STRENGTH, myChar() ~= nil and (want or guard < Block.STRENGTH), Block.isBroken(char, now))
end

--- 1: ask the server to pull the kagune out, or to put it away.
local function toggleDraw()
	local char = myChar()
	if not char or Deps.isStunned(char) or (Sides.isWarden(char) and not Sides.ARMED) then
		return
	end
	if char:GetAttribute("Attacking") == true then
		drawQueuedAt = os.clock()
		return
	end
	local out = not isDrawn(char)
	askedDrawn, askedUntil = out, os.clock() + 1
	buffered = nil
	DrawRemote:FireServer(out)
end

--- Whether the jump button is down: on the keyboard, a gamepad or the screen.
local function jumpHeld(hum: Humanoid): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.Space)
		or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA)
		or (UserInputService.TouchEnabled and hum.Jump)
end

--- Molt: out from under the blow, and the armour stays behind. Shown before the server has answered.
local function slipOut(char: Model, root: BasePart, away: Vector3, stunned: boolean)
	stunWas = if stunned then char:GetAttribute("StunnedUntil") else nil
	if stunned then
		char:SetAttribute("StunnedUntil", 0) -- the server says the same in a moment
		comboed = false
	end
	WoundFX.shed(char, 0, Deps.now() + Wounds.SHELL_TIME)
	Push.fall(root)
	Push.apply(root, away * (Wounds.MOLT_BACK / Wounds.MOLT_TIME), Wounds.MOLT_TIME)
	for k = 0, 2 do
		task.delay(0.05 + k * 0.06, function()
			if char.Parent then
				Fx.afterimage(char, 0.2, Color3.fromRGB(150, 12, 24))
			end
		end)
	end
	Fx.punchFov(6, 0.3)
end

--- Gallows: the tail holds on, and a wall pulls us to it.
local function swing(char: Model, root: BasePart, goal: any, perch: Vector3?, move: MarrowLash.Move)
	local started = os.clock()
	local far = if perch then (perch - root.Position).Magnitude else 0
	WoundFX.hook(char, goal, if perch then far / Wounds.GALLOWS_SPEED + 0.35 else 0.3)
	if not perch then
		return
	end
	task.delay(move.hitAt, function()
		if not char.Parent or not myChar() or Deps.isStunned(char) or (stoppedAt[char] or -math.huge) >= started then
			return
		end
		Fx.punchFov(9, 0.35)
		Push.fly(root, perch, Wounds.GALLOWS_SPEED, function()
			ExecutionerTail.unhook(char)
		end)
	end)
end

local function tryAttack(kind: string): boolean
	local char, hum, root = myChar()
	if not char or not hum or not root then
		return false
	end
	local t = os.clock()
	local key = (Kits.of(char) :: any)[kind]
	local keyed = if type(key) == "string" then Kits.find(key) else nil
	local slipping = false
	if Deps.isStunned(char) then
		slipping = keyed ~= nil and keyed.escapes == true and comboed and t >= (readyAt[key] or 0)
		if not slipping then
			if keyed and keyed.escapes then
				Hud.pulse(kind)
			end
			return false
		end
	end
	local wait = if isDrawn(char) then Kits.readyIn(char, Deps.now()) else nil
	if blockHeld or blockWanted then
		buffered = nil -- F comes first: no attack, now or later
		return false
	end
	if not wait then
		buffered = nil -- put away: no attack, now or later
		return false
	elseif wait > 0 then
		if wait <= MarrowLash.INPUT_BUFFER then
			buffered = { kind = kind, at = t } -- comes out when it has grown
		end
		return false
	end
	if movement and movement.isEvading() then
		buffered = { kind = kind, at = t } -- comes out of the dash or roll
		return false
	end
	local dropping = key == "Sleight"
	if dropping then
		-- the server lands a swing sooner than we do, by the time it took to hear of it
		local ahead = Courses.SLEIGHT_LATEST + math.clamp(player:GetNetworkPing() / 2, 0, 0.1)
		if not swung or not Courses.DROPS[swung.id] or t >= swung.lands - ahead or t < (readyAt.Sleight or 0) then
			Hud.pulse(kind) -- nothing to drop, or too late
			return false
		end
	elseif t < cancelAt then
		if cancelAt - t <= MarrowLash.INPUT_BUFFER then
			buffered = { kind = kind, at = t }
		end
		return false
	end

	local kit = Kits.of(char)
	local moveId: string
	local told = kind -- what the server is told
	if kind == "Lash" and t < airUntil then
		moveId = kit.Drop
	elseif kind == "Lash" and comboIdx == 3 and t <= lastLashCancel + MarrowLash.COMBO_WINDOW and jumpHeld(hum) and char:GetAttribute("Flight") == nil then
		moveId, told = kit.Rise, "Rise"
	elseif kind == "Lash" then
		if t < finisherLock then
			if finisherLock - t <= MarrowLash.INPUT_BUFFER then
				buffered = { kind = kind, at = t }
			end
			return false
		end
		local chained = comboIdx > 0 and comboIdx < 4 and t <= lastLashCancel + MarrowLash.COMBO_WINDOW
		comboIdx = if chained then comboIdx + 1 else 1
		moveId = kit.chain[comboIdx]
	else
		local pinned = char:GetAttribute("PinnedUntil")
		local special = Kits.ability(kit, kind, if type(pinned) == "number" and pinned ~= spentPin then pinned else 0, Deps.now())
		if not special then
			return false
		end
		if t < (readyAt[special] or 0) or (kind == "Ultimate" and (char:GetAttribute("Ultimate") or 0) < 1) then
			Hud.pulse(kind)
			return false
		end
		if special ~= (kit :: any)[kind] then
			spentPin = pinned :: number
		end
		asked[kind] = special
		moveId = special
		if not (Kits.find(special) :: MarrowLash.Move).keepsCombo then
			comboIdx = 0
		end
	end
	local move = Kits.find(moveId) :: MarrowLash.Move
	if moveId == "Carve" then
		move = AristocratMoves.carve(#Courses.read(char, Deps.now()))
	elseif moveId == "Overwind" then
		move = RatchetMoves.overwind(Gears.teeth(char, Deps.now()))
	elseif dropping and swung then
		droppedAt[char] = t
		rising = false
		if swung.id == kit.chain[#kit.chain] or swung.id == kit.Rise then
			comboIdx, finisherLock = #kit.chain - 1, 0 -- the finish can still be had, or the rise
		end
		if movement then
			movement.endStrike()
		end
	end
	move = SkillTrees.tune(char, move)
	swung = { id = moveId, lands = t + move.hitAt }
	-- what it goes to. Without that nothing is spent
	local goal: any, perch: Vector3? = nil, nil
	if moveId == "Gallows" then
		goal, perch = WoundFX.hookGoal(char)
	elseif moveId == "DeathSentence" then
		goal = WoundFX.sentenceGoal(char)
	end
	if (move.goal and not goal) or (moveId == "Reopen" and WoundFX.best(char) == 0) then
		Hud.pulse(kind)
		return false
	end
	if kind ~= "Lash" then
		readyAt[moveId] = t + Gears.cooldown(char, moveId, Polarity.cooldown(char, moveId, Kits.cooldown(move), Deps.now()), Deps.now())
	end

	cancelAt = t + move.cancelAt
	if kind == "Lash" or (move.keepsCombo and comboIdx > 0) then
		lastLashCancel = cancelAt
	end
	if move.launch or move.slam then
		comboIdx = 4 -- the last mark on the HUD
	end
	if move.slam then
		Push.hover(root, 0, move.hitAt + 0.1) -- stay up until it has landed
	end
	if not move.keepsCombo then
		airUntil, rising = 0, move.launch ~= nil
	end
	if comboIdx == 4 and kind == "Lash" then
		finisherLock = t + move.endAt + MarrowLash.COMBO_RESET
	end
	buffered = nil

	local toward, target = computeAim(char, root, false, if move.rush then math.max(DIVE_RADIUS, move.rush.reach - 1) else move.far)
	local aim = toward :: Vector3
	local travel = move
	if moveId == "Surge" then
		-- the other charge pulls it further
		local pulled = PolarityFX.drawn(char, aim)
		if pulled then
			aim, target, travel = flat(pulled.Position - root.Position), pulled, SkillTrees.tune(char, Polarity.longSurge())
		end
	end
	if goal then
		local place = if typeof(goal) == "Vector3" then goal else goal:GetPivot().Position
		aim, target = flat(place - root.Position), nil
	end
	if not move.keepsCombo then
		faceAim(hum, root, aim, move.cancelAt + 0.06)
	end
	if moveId == "Molt" then
		-- where the player pushes, or else away from whoever is close. The body keeps facing them
		aim = if hum.MoveDirection.Magnitude > 0.1 then flat(hum.MoveDirection) else -aim
		slipOut(char, root, aim, slipping)
	end
	if movement then
		movement.strike(aim, travel, target)
	end
	AttackRemote:FireServer(told, aim, goal)
	playMove(char, moveId, aim, true)
	if moveId == "Gallows" then
		swing(char, root, goal, perch, move)
	end
	Hud.setCombo(comboIdx)
	Hud.pulse(kind)
	return true
end

local function onLash(_: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		lashHeld = not blockHeld
		tryAttack("Lash")
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		lashHeld = false
	end
	-- pass so click detectors / tools still see the click
	return Enum.ContextActionResult.Pass
end

local function onSkewer(_: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	local char = player.Character
	if state == Enum.UserInputState.Begin and char and isDrawn(char) then
		tryAttack("Skewer")
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

local function onGuard(_: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		tryAttack("Guard")
	end
	return Enum.ContextActionResult.Sink
end

-- abilities that only some forms have: what they are bound to while they do
local EXTRA = {
	Third = { Enum.KeyCode.Z, Enum.KeyCode.ButtonR1 },
	Fourth = { Enum.KeyCode.X, Enum.KeyCode.ButtonX },
	Ultimate = { Enum.KeyCode.V, Enum.KeyCode.DPadLeft },
}

--- Names on the HUD and touch buttons, and the keys of what only some forms have, follow the form.
local function refreshKit()
	local char = player.Character
	local kit = if char then Kits.of(char) else Kits.Marrow
	Hud.setKit(kit)
	ContextActionService:SetTitle("Hollow_CombatSkewer", kit.Skewer)
	ContextActionService:UnbindAction("Hollow_CombatGuard")
	if kit.Guard then
		ContextActionService:BindAction("Hollow_CombatGuard", onGuard, true, Enum.KeyCode.R, Enum.KeyCode.ButtonL2)
		ContextActionService:SetTitle("Hollow_CombatGuard", kit.Guard)
		ContextActionService:SetPosition("Hollow_CombatGuard", UDim2.new(1, -320, 1, -190))
	end
	for input, keys in EXTRA do
		local action = "Hollow_Combat" .. input
		local has, bound = (kit :: any)[input] ~= nil, next(ContextActionService:GetBoundActionInfo(action)) ~= nil
		if bound and not has then
			ContextActionService:UnbindAction(action)
		elseif has and not bound then
			ContextActionService:BindAction(action, function(_: string, state: Enum.UserInputState)
				if GuiService.SelectedObject then
					return Enum.ContextActionResult.Pass -- a gamepad is steering a menu
				end
				if state == Enum.UserInputState.Begin then
					tryAttack(input)
				end
				return Enum.ContextActionResult.Sink
			end, true, table.unpack(keys))
		end
	end
end

-- --------------------------------------------------------------- remotes
local function onCast(attacker: Model, moveId: string, aim: Vector3)
	if typeof(attacker) ~= "Instance" then
		return
	end
	if attacker == player.Character then
		-- our own moves were predicted, except the counter: only the server starts it
		if moveId ~= "Bristle" and moveId ~= "Riposte" then
			return
		end
		local move = Kits.find(moveId) :: MarrowLash.Move
		cancelAt = os.clock() + move.cancelAt
		comboIdx = 0
		if movement then
			if moveId == "Riposte" then
				movement.face(aim, move.cancelAt) -- whoever it was may stand behind us
			end
			movement.strike(aim, move)
		end
	end
	playMove(attacker, moveId, aim, false)
end

local function onErupt(attacker: Model, spot: Vector3, delay: number)
	local root = typeof(attacker) == "Instance" and attacker:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local aim = flat(spot - root.Position)
	Fx.furrow(root.Position + aim * 6.5 - Vector3.new(0, 3, 0), spot, delay)
	Myriad.tunnel(root.Position + aim * 6.5, spot, delay)
	MyriadAudio.tunnel(root.Position, spot)
	task.delay(delay - 0.07, function()
		-- a stunned digger never brings it up (the server drops the hit as well)
		local hum = attacker:FindFirstChildOfClass("Humanoid")
		if not attacker.Parent or not hum or hum.Health <= 0 or Deps.isStunned(attacker) then
			return
		end
		Myriad.erupt(attacker, spot, aim, 0.07)
		Fx.slam(spot)
		MyriadAudio.erupt(spot)
		local cam = Workspace.CurrentCamera
		if cam and (cam.CFrame.Position - spot).Magnitude < 60 then
			Fx.shake(0.4, 0.3)
		end
	end)
end

local function onHit(attacker: Model, victim: Model, moveId: string, damage: number, killed: boolean, velocity: Vector3, pos: Vector3, guarded: boolean?, block: string?)
	if typeof(victim) ~= "Instance" then
		return
	end
	local move = Kits.find(moveId)
	if not move then
		return
	end
	local mine = attacker == player.Character
	if attacker and formOf(attacker) == "Stormline" then
		PolarityFX.watch(victim)
	end
	if block == "parried" or block == "slipped" then
		local shown = predictedHits[victim]
		if mine and shown then
			shown.n = math.max(shown.n - 1, 0)
		end
		if attacker and block == "slipped" then
			onSlipped(attacker, victim)
		elseif attacker then
			onParried(attacker, victim, move, -flat(velocity), velocity)
		end
		return
	end
	if victim == player.Character and attacker and Players:GetPlayerFromCharacter(attacker) then
		Fx.healthBar(attacker) -- who is hitting us, and how much they have left
	end
	local aimRoot = attacker and attacker:FindFirstChild("HumanoidRootPart") :: BasePart?
	local aim = if aimRoot then flat(pos - aimRoot.Position) else Vector3.new(0, 0, -1)
	if killed and attacker and isMyriad(attacker) then
		MyriadAudio.kill(pos)
	end
	if moveId == "Lash4" and attacker and isMarrow(attacker) then
		task.defer(marrowFourth, "contact", pos, aim, attacker)
	elseif USE_SKEWER_VFX and moveId == "Skewer" and attacker and not guarded and isMarrow(attacker) then
		task.defer(function() require(script.SkewerVFX).contact(pos, aim) end)
	end

	if mine then
		if killed then
			ShiftlockIcon.hit("kill")
		end
		local shown = predictedHits[victim]
		if shown and shown.n > 0 and os.clock() - shown.at < 1 then
			shown.n -= 1
		else
			impactAt(attacker, victim, move, aim, true, guarded) -- server found a hit we missed
		end
		if move.heavy and block ~= "held" and swung and swung.id == moveId then
			cancelAt = math.min(cancelAt, swung.lands - move.hitAt + move.cancelAt) -- it was not blocked after all
		end
		Fx.damageNumber(pos, damage, move.heavy, killed)
		Fx.healthBar(victim)
	else
		impactAt(attacker, victim, move, aim, false, guarded)
	end

	if block == "broken" then
		-- the guard gives way: the shell is knocked open
		Fx.shockRing(pos, aim, 1.5, 9, 0.24)
		Fx.guard(pos - aim * 1.2, aim)
		Fx.guard(pos - aim * 1.2, -aim)
		if not KaguneVoice.guard("broken", nil, formOf(victim), pos) then
			MyriadAudio.broken(pos)
		end
		Poses.play(victim, "Flinch")
	end
	if block and victim == player.Character then
		Fx.shake(if block == "broken" then 0.6 else 0.12 + move.shake * 0.3, if block == "broken" then 0.35 else 0.15)
	end

	if not guarded then
		stopMove(victim)
	end
	if victim == player.Character then
		comboed = not guarded
	end
	if victim == player.Character and not guarded then
		local root = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and typeof(velocity) == "Vector3" then
			if airUntil > 0 then
				Push.fall(root) -- hit out of our own air combo
			end
			if not move.still then
				Push.apply(root, velocity, Push.time(move))
			end
			if move.slam then
				Push.slam(root)
			elseif move.launch and not killed then
				Push.hover(root, move.launch, MarrowLash.AIR_TIME)
			end
		end
		Fx.shake(move.shake * 1.2, 0.3)
		-- getting hit cancels our own move locally too (the server already did)
		if movement then
			movement.endStrike()
		end
		cancelAt, airUntil = 0, 0
		comboIdx = 0
		buffered = nil
		Hud.setCombo(0)
	end
end

--- Someone broke out of a combo; `by` is the attacker they threw off, if one was near.
local function onBreakout(char: Model, by: Model?, velocity: Vector3)
	local root = typeof(char) == "Instance" and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	Poses.play(char, "Breakout")
	kagune(char).shudder(char)
	Fx.shockRing(root.Position, Vector3.yAxis, 1.5, 11, 0.26)
	Fx.slam(root.Position - Vector3.new(0, 2.5, 0), true)
	Fx.sound("parry", root.Position)
	Fx.sound("swingHeavy", root.Position)
	if by then
		stopMove(by)
		Poses.play(by, "Reel")
	end
	if char == player.Character then
		Push.fall(root)
		Fx.shake(0.5, 0.25)
		Fx.punchFov(6, 0.25)
	elseif by and by == player.Character then
		cancelAt, comboIdx, buffered, airUntil = 0, 0, nil, 0
		if movement then
			movement.endStrike()
		end
		Hud.setCombo(0)
		local mine = by:FindFirstChild("HumanoidRootPart") :: BasePart?
		if mine then
			Push.fall(mine)
			Push.apply(mine, velocity, Push.PARRY_TIME)
		end
		Fx.shake(0.7, 0.3)
	end
end

local function onReject(kind: string, _reason: string)
	if kind == "Draw" then
		askedDrawn = nil
		if _reason == "busy" then
			drawQueuedAt = os.clock()
		end
		return
	end
	if kind == "Block" then
		blockWanted = false -- F may still be down: ask again in a moment
		blockRetryAt = os.clock() + 0.25
		return
	end
	if movement then
		movement.endStrike()
	end
	if kind == "Lash" or kind == "Rise" then
		comboIdx, airUntil = 0, 0
		lastLashCancel = -math.huge
		Hud.setCombo(0)
	end
	if asked[kind] == "Invert" and player.Character then
		Stormline.unflip(player.Character)
	end
	if (asked[kind] == "Molt" or asked[kind] == "Gallows") and player.Character then
		local char = player.Character
		local root = char:FindFirstChild("HumanoidRootPart")
		local pushed = root and root:FindFirstChild("CombatPush")
		if pushed then
			pushed:Destroy()
		end
		stopMove(char)
		if asked[kind] == "Molt" then
			WoundFX.unshed(char)
			if stunWas and char:GetAttribute("StunnedUntil") == 0 then
				char:SetAttribute("StunnedUntil", stunWas)
			end
		end
	end
	if asked[kind] and _reason ~= "cooldown" then
		-- the server never started the move, so its cooldown is not running either
		readyAt[asked[kind]] = 0
	end
end

-- --------------------------------------------------------------- character watch
local function watchCharacter(char: Model)
	local function sync()
		local out = char:GetAttribute("MarrowOut") == true
		local worn = formOf(char)
		-- the other forms go away at once (one may still be lingering after a strike)
		for form, renderer in RENDERERS do
			if form ~= worn then
				renderer.hide(char)
			end
		end
		RENDERERS[worn].setOut(char, out)
		if char == player.Character then
			if askedDrawn == out then
				askedDrawn = nil
			end
			Hud.setDrawn(out)
			refreshKit()
		end
	end
	char:GetAttributeChangedSignal("MarrowOut"):Connect(sync)
	char:GetAttributeChangedSignal("KaguneForm"):Connect(sync)
	sync()
	local function syncBlock()
		if char ~= player.Character then -- ours is shown by updateBlock
			showBlock(char, char:GetAttribute("Blocking") == true)
		end
	end
	char:GetAttributeChangedSignal("Blocking"):Connect(syncBlock)
	syncBlock()
end

local function watchPlayer(p: Player)
	if p.Character then
		watchCharacter(p.Character)
	end
	p.CharacterAdded:Connect(function(c)
		watchCharacter(c)
		if p == player then
			cancelAt, comboIdx, finisherLock, airUntil = 0, 0, 0, 0
			table.clear(readyAt)
			table.clear(asked)
			spentPin = 0
			refreshKit()
			buffered = nil
			lashHeld = false
			askedDrawn = nil
			drawQueuedAt = -math.huge
			blockWanted = false
			Hud.setCombo(0)
		end
	end)
end

-- --------------------------------------------------------------- lifecycle
function CombatController.init()
	AristocratPoses.isMoving = function(): boolean
		return movement ~= nil and movement.isMoving()
	end
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "HollowCombatFX"
	fxFolder.Parent = Workspace

	AttackRemote = Deps.event("Combat", "Attack")
	CastRemote = Deps.event("Combat", "Cast")
	HitRemote = Deps.event("Combat", "Hit")
	RejectRemote = Deps.event("Combat", "Reject")
	FormRemote = Deps.event("Combat", "Form")
	EruptRemote = Deps.event("Combat", "Erupt")
	DrawRemote = Deps.event("Combat", "Draw")
	BlockRemote = Deps.event("Combat", "Block")
	BreakoutRemote = Deps.event("Combat", "Breakout")
	PolarRemote = Deps.event("Combat", "Polar")
	WoundRemote = Deps.event("Combat", "Wound")

	local controllers = script.Parent
	local camModule = controllers and controllers:FindFirstChild("CameraController")
	if camModule and camModule:IsA("ModuleScript") then
		local ok, res = pcall(require, camModule)
		if ok then
			camera = res
		end
	end
	local moveModule = controllers and controllers:FindFirstChild("CharacterController")
	if moveModule and moveModule:IsA("ModuleScript") then
		local ok, res = pcall(require, moveModule)
		if ok then
			movement = res
			movement.mayDodge = function(): boolean
				return os.clock() >= cancelAt
			end
			movement.dodged:Connect(function()
				-- the dash or roll ends our attack (the server does the same)
				cancelAt, airUntil = 0, 0
				local _, _, root = myChar()
				if root then
					Push.fall(root)
				end
			end)
			movement.stunnedDash = function()
				local char = player.Character
				if char and (char:GetAttribute("Breakout") or 0) >= 1 then
					BreakoutRemote:FireServer()
					return true
				end
				return false
			end
		end
	end
	Fx.init(fxFolder, camera)
	local function tipOf(model: Model, side: string): Vector3?
		return kagune(model).tip(model, side)
	end
	MyriadAudio.init(tipOf)
	KaguneVoice.init(tipOf)
	-- both forms tear out of the back with the same blood, sounds and hunched body
	local function onGrow(model: Model, event: any, tail: number, pos: Vector3, dir: Vector3, quick: boolean)
		Fx.grow(model, event, tail, pos, dir, quick)
		MyriadAudio.grow(model, event, pos, quick)
		if event == "swell" and not quick then
			Poses.play(model, "Draw")
		end
	end
	Tendrils.init(fxFolder, onGrow)
	Myriad.init(fxFolder, onGrow)
	Bellwether.init(fxFolder, onGrow)
	Stormline.init(fxFolder, onGrow)
	PolarityFX.init(fxFolder)
	WoundFX.init(fxFolder)
	SurgeFX.init(fxFolder, require(script:WaitForChild("BellwetherFX")))
	ExecutionerTail.init(fxFolder, function(model: Model, event: any, tail: number, pos: Vector3, dir: Vector3, quick: boolean)
		Fx.grow(model, event, tail, pos, dir, quick)
		if not KaguneVoice.grow("Executioner", model, event, quick) then
			MyriadAudio.grow(model, event, pos, quick)
		end
		if event == "swell" and not quick then
			Poses.play(model, "Draw")
		end
	end)
	-- Aristocrat plays its own body poses
	Aristocrat.init(fxFolder, function(model: Model, event: any, tail: number, pos: Vector3, dir: Vector3, quick: boolean)
		Fx.grow(model, event, tail, pos, dir, quick)
		if not KaguneVoice.grow("Aristocrat", model, event, quick) then
			MyriadAudio.grow(model, event, pos, quick)
		end
	end)
	-- its heart, breath and feathers are heard as the wing makes them
	Omen.heard = { beat = KaguneVoice.beat, breath = KaguneVoice.breath, shed = KaguneVoice.shed }
	-- Omen spills ink, not blood
	Omen.init(fxFolder, function(model: Model, event: any, _tail: number, pos: Vector3, _dir: Vector3, quick: boolean)
		if not KaguneVoice.grow("Omen", model, event, quick) then
			MyriadAudio.grow(model, event, pos, quick)
		end
		if event == "swell" and not quick then
			Poses.play(model, "Draw")
		end
	end)
	-- a weapon, not a kagune: nothing breaks the skin, and its body poses are its own
	Ratchet.init(fxFolder, function(model: Model, event: any, _pos: Vector3, quick: boolean)
		KaguneVoice.grow("Ratchet", model, event, quick)
	end)
	-- the Lantern Moth burns its way out instead: fire, no blood
	LanternWings.init(fxFolder, function(model: Model, event: string, pos: Vector3, quick: boolean)
		if event == "swell" or event == "spread" or event == "retract" then
			Fx.sound(if event == "swell" then "ignite" elseif event == "spread" then "flare" else "gutter", pos)
		end
		if event == "swell" and not quick then
			Poses.play(model, "Draw")
		end
	end)
end

--- G / D-pad up: ask the server for the next kagune form.
local NEXT_FORM = { Marrow = "Myriad", Myriad = "Lantern", Lantern = "Executioner", Executioner = "Bellwether", Bellwether = "Stormline", Stormline = "Aristocrat", Aristocrat = "Omen", Omen = "Marrow" }
local function onForm(_: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		local char = player.Character
		if char and not Sides.isWarden(char) then
			FormRemote:FireServer(NEXT_FORM[formOf(char)])
		end
	end
	return Enum.ContextActionResult.Sink
end

local function onDraw(_: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if player:GetAttribute("LockMove") == true then
		return Enum.ContextActionResult.Pass -- a conversation: 1 picks an answer
	end
	if state == Enum.UserInputState.Begin then
		toggleDraw()
	end
	return Enum.ContextActionResult.Sink
end

--- F / L1: pressed as a hit lands it parries, held it blocks. The server is told at once,
--- so even the shortest tap counts.
local function onBlock(_: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	local char = player.Character
	blockHeld = state == Enum.UserInputState.Begin
	if blockHeld then
		updateBlock(os.clock())
	end
	return if char and isDrawn(char) then Enum.ContextActionResult.Sink else Enum.ContextActionResult.Pass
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
	ContextActionService:BindAction("Hollow_KaguneDraw", onDraw, true, Enum.KeyCode.One, Enum.KeyCode.DPadDown)
	ContextActionService:SetTitle("Hollow_KaguneDraw", "Kagune")
	ContextActionService:SetPosition("Hollow_KaguneDraw", UDim2.new(1, -250, 1, -260))
	ContextActionService:BindAction("Hollow_KaguneBlock", onBlock, true, Enum.KeyCode.F, Enum.KeyCode.ButtonL1)
	ContextActionService:SetTitle("Hollow_KaguneBlock", "Block")
	ContextActionService:SetPosition("Hollow_KaguneBlock", UDim2.new(1, -320, 1, -260))
	-- the key-up never arrives if the window or a text box takes the keyboard
	UserInputService.WindowFocusReleased:Connect(function()
		blockHeld = false
	end)
	UserInputService.TextBoxFocused:Connect(function()
		blockHeld = false
	end)
	ContextActionService:SetPosition("Hollow_CombatLash", UDim2.new(1, -250, 1, -120))
	ContextActionService:SetPosition("Hollow_CombatSkewer", UDim2.new(1, -250, 1, -190))

	CastRemote.OnClientEvent:Connect(onCast)
	HitRemote.OnClientEvent:Connect(onHit)
	RejectRemote.OnClientEvent:Connect(onReject)
	EruptRemote.OnClientEvent:Connect(onErupt)
	BreakoutRemote.OnClientEvent:Connect(onBreakout)
	WoundRemote.OnClientEvent:Connect(function(kind: string, attacker: Model, target: any, cuts: number, over: number, at: Vector3?)
		if kind == "Whiff" then
			readyAt.Reopen = os.clock() + Wounds.WHIFF
		else
			WoundFX.onEvent(kind, attacker, target, cuts, over, at)
			if attacker == player.Character then
				Hud.woundBeat(kind, cuts)
			end
		end
	end)
	Deps.event("Combat", "Skill").OnClientEvent:Connect(function(seconds: number, moveId: string?)
		-- a skill brought cooldowns closer: the server's clock has moved already
		if moveId then
			readyAt[moveId] = 0
		else
			for id, at in readyAt do
				readyAt[id] = at - seconds
			end
		end
	end)
	PolarRemote.OnClientEvent:Connect(function(kind: string, attacker: Model, pole: number, list: { any })
		if kind == "Whiff" then
			readyAt.Polarity = os.clock() + Polarity.WHIFF -- nobody was charged: it is back sooner
		else
			PolarityFX.onEvent(kind, attacker, pole, list)
		end
	end)

	for _, p in Players:GetPlayers() do
		watchPlayer(p)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	-- NPC attackers (later: the Butcher) also use MarrowOut
	local function watchNpc(m: Instance)
		if m:IsA("Model") then
			watchCharacter(m)
		end
	end
	CollectionService:GetInstanceAddedSignal("HollowCombatant"):Connect(watchNpc)
	for _, m in CollectionService:GetTagged("HollowCombatant") do
		watchNpc(m)
	end

	RunService.Heartbeat:Connect(function(dt)
		local t = os.clock()
		-- buffered press or held M1 fires as soon as the move becomes cancellable
		if buffered and t - buffered.at > 0.45 then
			buffered = nil
		end
		if t - drawQueuedAt < DRAW_QUEUE then
			-- 1 was pressed during an attack: no further attacks, and it goes when this one ends
			buffered = nil
			if player.Character and player.Character:GetAttribute("Attacking") ~= true then
				drawQueuedAt = -math.huge
				toggleDraw()
			end
		elseif t >= cancelAt and (t >= finisherLock or t < airUntil) then
			if buffered then
				tryAttack(buffered.kind)
			elseif lashHeld and not (movement and movement.isDodging()) then -- a held button lets a dash finish
				tryAttack("Lash")
			end
		end
		updateBlock(t)
		Hud.setGrounded(PvP.inCombat(player))
		if comboIdx > 0 and comboIdx < 4 and t > lastLashCancel + MarrowLash.COMBO_WINDOW then
			comboIdx = 0
			Hud.setCombo(0)
		elseif comboIdx == 4 and t >= finisherLock then
			comboIdx = 0
			Hud.setCombo(0)
		end
		local kit = if player.Character then Kits.of(player.Character) else Kits.Marrow
		local char = player.Character
		local pinned = char and char:GetAttribute("PinnedUntil")
		local follow = type(pinned) == "number" and pinned ~= spentPin and pinned > Deps.now()
		Hud.setPinned(follow)
		for _, slot in Kits.ABILITIES do
			local id = (kit :: any)[slot] :: string?
			if id and slot ~= "Ultimate" then
				local move = Kits.find(id) :: MarrowLash.Move
				-- a follow-up is ready at once, whatever its first half still waits for
				Hud.setCooldown(slot, if follow and move.follow then 0 else (readyAt[id] or 0) - t, Gears.cooldown(char, id, Polarity.cooldown(char, id, Kits.cooldown(move), Deps.now()), Deps.now()))
			end
		end
		if char and kit == Kits.Stormline then
			local now = Deps.now()
			local dynamo = Polarity.dynamo(char, now)
			if dynamo and not inDynamo then
				readyAt.Polarity = 0
			end
			inDynamo = dynamo
			local out, into = PolarityFX.reach(char)
			Hud.setPolarity(Polarity.level(char, now), Stormline.pole(char), dynamo, out, into, dt)
		else
			Hud.setPolarity(0, 1, false, 0, 0, dt)
		end
		if char then
			local untilT = char:GetAttribute("RawUntil")
			Hud.setWounds(if kit == Kits.Executioner then (WoundFX.best(char)) else 0, Wounds.raw(char), if type(untilT) == "number" then untilT - Deps.now() else 0)
		else
			Hud.setWounds(0, 0, 0)
		end
		if char and kit == Kits.Ratchet then
			local now = Deps.now()
			local redline = Gears.redline(char, now)
			if redline > 0 and not inRedline then
				readyAt.Overwind = 0
			end
			inRedline = redline > 0
			Hud.setGears(Gears.teeth(char, now), Gears.left(char, now), redline)
		else
			inRedline = false
			Hud.setGears(0, 0, 0)
		end
		if char and kit == Kits.Aristocrat then
			local now = Deps.now()
			local untilT = char:GetAttribute("CoursesUntil")
			Hud.setCourses(Courses.read(char, now), if type(untilT) == "number" then untilT - now else 0, char:GetAttribute("Courses") == "", Courses.banquet(char, now))
		else
			Hud.setCourses({}, 0, false, 0)
		end
		Hud.setMeter(if char then char:GetAttribute("Ultimate") or 0 else 0)
	end)
end

return CombatController
