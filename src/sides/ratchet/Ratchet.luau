--!strict
--[[
	Ratchet: the Wardens' folding motor greatsword (client only, purely visual).

	Put away it hangs folded across the back. Drawn, it is carried over the shoulder and the outer half
	swings open. A chain runs up the fuller, and the drum in the hilt has five teeth: as many
	are lit as the wearer has wound (Combat/Gears). Cold light, until Redline.

	The parts are templates in ReplicatedStorage.Hollow.Combat.RatchetKit, built by blender/warden/ratchet.py.
	Weapon space (studs): the grip at the origin, +Y up the blade, +X the cutting edge. A template's
	`Center` says where its middle is there, `Turn` how the importer turned it. The body is RatchetPoses.

	API as the kagune's: init, setOut, hide, strike, freeze, deflect, block, shudder, tip, hit.
]]
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local Deps = require(Shared:WaitForChild("Deps"))
local Gears = require(Shared:WaitForChild("Gears"))
local Kits = require(Shared:WaitForChild("Kits"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))
local Poses = require(Shared:WaitForChild("Poses"))
local Fx = require(script.Parent:WaitForChild("Fx"))
local Tendrils = require(script.Parent:WaitForChild("Tendrils"))

local Ratchet = {}

-- ------------------------------------------------------------------ tuning
local COLD, HOT = Color3.fromRGB(120, 214, 255), Color3.fromRGB(255, 92, 38)
local EMBER = Color3.fromRGB(255, 40, 10) -- HOT, for what glows: bright light washes out to yellow
local DULL = Color3.fromRGB(58, 64, 72) -- a tooth that is not wound
local TOOTH = 4 -- how bright a wound one is
local SPARK = Color3.fromRGB(255, 196, 120)
Ratchet.GLOW = COLD

-- seconds on the clock of Unsling and Sling (RatchetPoses)
local DRAW = { length = 1.5, grab = 0.3, open = 0.76, opened = 0.96 }
local STOW = { length = 0.9, fold = 0.14, folded = 0.4, hang = 0.58 }

local DRUM = Vector3.new(0, 1.24, 0)
local HINGE = Vector3.new(0, 3.6, -0.34)
local TIP = Vector3.new(0.1, 7.35, 0)
local LINKS, LINK_X, LINK_FROM, LINK_STEP = 17, 0, 1.72, 0.21
local CHAIN_SPEED = 15 -- studs a second, flat out
local DRUM_SPEED = 26 -- radians

-- where it hangs on the back (UpperTorso space), the folded half outward
local BACK = CFrame.fromMatrix(Vector3.new(0.75, 0.95, 0.88), Vector3.new(0.8, -0.6, 0), Vector3.new(-0.6, -0.8, 0))
-- and how a hand holds it
local DIAGONAL = math.sqrt(0.5)
local HAND = CFrame.fromMatrix(Vector3.zero, Vector3.new(0, -DIAGONAL, DIAGONAL), Vector3.new(0, -DIAGONAL, -DIAGONAL))

-- ------------------------------------------------------------------ types
type Piece = { part: BasePart, offset: CFrame, kind: string, index: number }
type Strike = { move: MarrowLash.Move, start: number, frozenFor: number, freezeUntil: number, struck: boolean, teeth: number }
type Rig = {
	model: Model,
	folder: Model,
	pieces: { Piece },
	cells: { SurfaceAppearance }, -- a tooth's own
	glows: { SurfaceAppearance }, -- every other part that has a light in it
	light: PointLight,
	trail: Trail,
	sparks: ParticleEmitter,
	steam: ParticleEmitter,
	phase: string, -- back, drawing, out, stowing
	t: number, -- seconds into drawing or stowing
	wantOut: boolean,
	predictedUntil: number,
	held: number, -- 0 on the back, 1 in the hand
	fold: number, -- 1 folded
	rev: number, -- how hard the motor runs, 0..1
	chain: number,
	spin: number,
	kick: number, -- what the drum still has to turn
	heat: number, -- 0 cold, 1 Redline
	shown: number, -- teeth lit
	hot: boolean,
	strike: Strike?,
	posed: boolean,
	tip: Vector3?,
	steamUntil: number,
}
export type Event = "swell" | "tear" | "spread" | "retract"
type Callback = (model: Model, event: Event, pos: Vector3, quick: boolean) -> ()

local rigs: { [Model]: Rig } = {}
local fxFolder: Folder
local onEvent: Callback? = nil
local spot: BasePart -- where the next burst of sparks comes from
local burst: ParticleEmitter
local bulkParts: { BasePart } = {}
local bulkCFrames: { CFrame } = {}

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

--- 0 to 1 with a small overshoot: the half blade slams into its catch.
local function snap(x: number): number
	x = math.clamp(x, 0, 1) - 1
	return 1 + 2.4 * x * x * x + 1.4 * x * x
end

local function near(at: number, goal: number, rate: number, dt: number): number
	return at + (goal - at) * (1 - math.exp(-rate * dt))
end

-- ------------------------------------------------------------------ build
local function sparkler(parent: Instance): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Sparks"
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 246, 226)),
		ColorSequenceKeypoint.new(0.35, SPARK),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(214, 74, 20)),
	})
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0.03) })
	e.Squash = NumberSequence.new(2.2)
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Brightness = 3
	e.Lifetime = NumberRange.new(0.16, 0.42)
	e.Speed = NumberRange.new(14, 34)
	e.SpreadAngle = Vector2.new(38, 38)
	e.Acceleration = Vector3.new(0, -70, 0)
	e.Drag = 2
	e.Rate = 0
	e.Enabled = false
	e.Parent = parent
	return e
end

local function buildRig(model: Model, kit: Instance): Rig
	local folder = Instance.new("Model")
	folder.Name = "Ratchet_" .. model.Name
	local pieces: { Piece } = {}
	local cells: { SurfaceAppearance } = {}
	local glows: { SurfaceAppearance } = {}
	local named: { [string]: BasePart } = {}
	local function copy(tpl: BasePart, index: number)
		local p = tpl:Clone()
		p.Parent = folder
		local turn = tpl:GetAttribute("Turn")
		table.insert(pieces, {
			part = p, kind = tpl.Name, index = index,
			offset = CFrame.new(tpl:GetAttribute("Center") :: Vector3) * (if typeof(turn) == "CFrame" then turn else CFrame.identity),
		})
		named[tpl.Name] = p
		local sa = p:FindFirstChildOfClass("SurfaceAppearance")
		if sa and tpl.Name == "Tooth" then
			cells[index] = sa
		elseif sa and (tpl.Name == "Grip" or tpl.Name == "BladeA" or tpl.Name == "BladeB") then
			table.insert(glows, sa)
		end
	end
	for _, tpl in kit:GetChildren() do
		if tpl:IsA("BasePart") then
			for i = 1, if tpl.Name == "Tooth" then Gears.MOST elseif tpl.Name == "Link" then LINKS else 1 do
				copy(tpl, i)
			end
		end
	end

	local blade, housing = named.BladeB, named.Housing
	local function at(host: BasePart, pos: Vector3): Attachment
		local offset = CFrame.identity
		for _, p in pieces do
			if p.part == host then
				offset = p.offset
			end
		end
		local a = Instance.new("Attachment")
		a.CFrame = offset:Inverse() * CFrame.new(pos)
		a.Parent = host
		return a
	end
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = at(blade, Vector3.new(1.05, 2.4, 0)), at(blade, Vector3.new(0.2, 7.2, 0))
	trail.Color = ColorSequence.new(Color3.fromRGB(222, 236, 246), Color3.fromRGB(118, 146, 168))
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(0.5, 0.8), NumberSequenceKeypoint.new(1, 1) })
	trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.5) })
	trail.Lifetime = 0.14
	trail.MinLength = 0.05
	trail.LightEmission = 0.5
	trail.LightInfluence = 0.3
	trail.FaceCamera = false
	trail.Enabled = false
	trail.Parent = blade

	local light = Instance.new("PointLight")
	light.Name = "Gear"
	light.Color = COLD
	light.Range = 7
	light.Brightness = 0
	light.Shadows = false
	light.Parent = at(housing, DRUM)

	local steam = Instance.new("ParticleEmitter")
	steam.Name = "Steam"
	steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
	steam.Color = ColorSequence.new(Color3.fromRGB(214, 222, 230))
	steam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1.7) })
	steam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(0.3, 0.72), NumberSequenceKeypoint.new(1, 1) })
	steam.Lifetime = NumberRange.new(0.35, 0.8)
	steam.Speed = NumberRange.new(4, 10)
	steam.SpreadAngle = Vector2.new(24, 24)
	steam.Acceleration = Vector3.new(0, 5, 0)
	steam.Drag = 4
	steam.Rotation = NumberRange.new(0, 360)
	steam.RotSpeed = NumberRange.new(-60, 60)
	steam.LightInfluence = 0.8
	steam.Rate = 26
	steam.Enabled = false
	steam.Parent = at(housing, Vector3.new(-0.95, 2.26, 0)) -- out of its pipes

	model.Destroying:Once(function()
		folder:Destroy()
		rigs[model] = nil
	end)
	return {
		model = model, folder = folder, pieces = pieces, cells = cells, glows = glows,
		light = light, trail = trail, sparks = sparkler(at(blade, Vector3.new(1, 4, 0))), steam = steam,
		phase = "back", t = 0, wantOut = false, predictedUntil = 0, held = 0, fold = 1,
		rev = 0, chain = 0, spin = 0, kick = 0, heat = 0, shown = -1, hot = false,
		strike = nil, posed = false, tip = nil, steamUntil = 0,
	}
end

local function getRig(model: Model): Rig?
	local rig = rigs[model]
	if not rig then
		local kit = Shared:FindFirstChild("RatchetKit")
		if not kit or not kit:FindFirstChild("BladeB") or not kit:FindFirstChild("Housing") then
			warn("[Ratchet] RatchetKit is missing")
			return nil
		end
		rig = buildRig(model, kit)
		rigs[model] = rig
	end
	return rig
end

-- ------------------------------------------------------------------ per frame
local function tell(rig: Rig, event: Event, quick: boolean)
	local torso = rig.model:FindFirstChild("UpperTorso")
	if onEvent and torso and torso:IsA("BasePart") then
		onEvent(rig.model, event, torso.Position, quick)
	end
end

--- Where it is between the back and the hand, and how far it is folded.
local function carry(rig: Rig, want: boolean, alive: boolean, dt: number)
	if want and (rig.phase == "back" or rig.phase == "stowing") then
		local quick = rig.strike ~= nil
		rig.t = if quick then DRAW.length else if rig.phase == "stowing" and rig.held > 0.5 then DRAW.open - 0.1 else 0
		rig.phase = "drawing"
		if not quick and rig.t == 0 then
			Poses.play(rig.model, "Unsling")
		end
		tell(rig, "swell", quick)
	elseif not want and (rig.phase == "out" or rig.phase == "drawing") then
		rig.t = if rig.held < 0.5 then STOW.length else 0
		rig.phase = "stowing"
		if alive and rig.t == 0 then
			Poses.play(rig.model, "Sling")
		end
		tell(rig, "retract", false)
	end
	local held, fold
	if rig.phase == "drawing" then
		local before = rig.t
		rig.t += dt
		held = smooth((rig.t - DRAW.grab) / 0.07)
		fold = 1 - snap((rig.t - DRAW.open) / (DRAW.opened - DRAW.open))
		if before < DRAW.open and rig.t >= DRAW.open then
			tell(rig, "spread", false)
		end
		if before < DRAW.opened and rig.t >= DRAW.opened then
			rig.sparks:Emit(10) -- into the catch
			rig.kick += math.rad(72)
		end
		if rig.t >= DRAW.length then
			rig.phase = "out"
		end
	elseif rig.phase == "stowing" then
		rig.t += dt
		held = 1 - smooth((rig.t - STOW.hang) / 0.1)
		fold = smooth((rig.t - STOW.fold) / (STOW.folded - STOW.fold))
		if rig.t >= STOW.length then
			rig.phase = "back"
		end
	elseif rig.phase == "out" then
		held, fold = 1, 0
	else
		held, fold = 0, 1
	end
	rig.held = near(rig.held, held, 45, dt)
	rig.fold = near(rig.fold, fold, 45, dt)
end

--- How hard the motor should be running.
local function revs(rig: Rig, clock: number): number
	local strike = rig.strike
	if strike then
		local m = strike.move
		local t = clock - strike.start - strike.frozenFor
		if clock < strike.freezeUntil then
			return 0.55 -- it labours in what it has hit
		elseif m.id == "Overwind" then
			return if t < 0.56 then 0.35 + 0.65 * smooth(t / 0.3) else 0.1
		elseif m.id == "Redline" then
			return smooth(t / 0.3)
		elseif m.id == "Drive" then
			return if t > 0.1 and t < 0.6 then 1 else 0.2
		elseif m.id == "FeastRatchet" then
			return if t > 0.3 and t < 1.42 then 1 else 0.15
		elseif not m.harmless then
			return if t > m.hitAt - 0.14 and t < m.hitAt + 0.1 then 0.9 else 0.2
		end
	end
	if rig.phase ~= "out" then
		return if rig.phase == "drawing" and rig.t > DRAW.opened then 0.5 else 0
	end
	return if rig.heat > 0.5 then 0.45 else 0.035
end

local function light(rig: Rig, clock: number, now: number, dt: number)
	local redline = Gears.redline(rig.model, now)
	rig.heat = near(rig.heat, if redline > 0 then 1 else 0, if redline > 0 then 14 else 3, dt)
	local teeth = if rig.fold < 0.5 then Gears.teeth(rig.model, now) else 0
	local hot = rig.heat > 0.5
	if teeth ~= rig.shown or hot ~= rig.hot then
		if teeth > rig.shown and rig.shown >= 0 then
			rig.kick += math.rad(72) * (teeth - rig.shown)
		end
		rig.shown, rig.hot = teeth, hot
		for i, sa in rig.cells do
			local lit = i <= teeth
			sa.EmissiveTint = if hot then EMBER else COLD
			sa.Color = if lit then sa.EmissiveTint else DULL
			sa.EmissiveStrength = if not lit then 0 elseif hot then TOOTH * 0.6 else TOOTH
		end
		rig.light.Color = if hot then HOT else COLD
		for _, sa in rig.glows do
			sa.EmissiveTint = if hot then EMBER else COLD
		end
	end
	-- the last seconds before the teeth slip
	local left = Gears.left(rig.model, now)
	local waver = if redline <= 0 and teeth > 0 and left < 3 then 0.6 + 0.4 * math.cos(clock * 11) else 1
	rig.light.Brightness = (0.22 * teeth + 0.9 * rig.heat) * waver * rig.held
	local strength = (1.5 + 0.5 * teeth + 4 * rig.rev) * (1 - 0.8 * rig.fold) * (1 - 0.45 * rig.heat)
	strength = math.round(strength * 4) / 4
	for _, sa in rig.glows do
		if sa.EmissiveStrength ~= strength then
			sa.EmissiveStrength = strength
		end
	end
	local venting = clock < rig.steamUntil or (redline > 0 and rig.held > 0.9)
	if rig.steam.Enabled ~= venting then
		rig.steam.Enabled = venting
	end
end

local function draw(rig: Rig, torso: BasePart, dt: number)
	local hand = rig.model:FindFirstChild("RightHand")
	local back = torso.CFrame * (BACK.Rotation + BACK.Position * (torso.Size / Vector3.new(1.4, 1.68, 0.85)))
	local weapon = back
	if hand and hand:IsA("BasePart") and rig.held > 0.001 then
		local grip = hand:FindFirstChild("RightGripAttachment")
		local inHand = hand.CFrame * CFrame.new(if grip and grip:IsA("Attachment") then grip.Position else Vector3.zero) * HAND
		weapon = if rig.held > 0.999 then inHand else back:Lerp(inHand, rig.held)
	end
	if rig.rev > 0.3 and rig.held > 0.9 then -- the motor shakes the whole of it
		local a = 0.012 * rig.rev
		weapon *= CFrame.Angles((math.random() - 0.5) * a, (math.random() - 0.5) * a, (math.random() - 0.5) * a)
	end
	local folded = CFrame.new(HINGE) * CFrame.Angles(-math.pi * rig.fold, 0, 0) * CFrame.new(-HINGE)
	local outer = weapon * folded

	rig.chain = (rig.chain + rig.rev * CHAIN_SPEED * dt) % LINK_STEP
	local step = rig.kick * (1 - math.exp(-18 * dt))
	rig.kick -= step
	rig.spin = (rig.spin + step + rig.rev * DRUM_SPEED * dt) % (2 * math.pi)
	local drum = weapon * CFrame.new(DRUM) * CFrame.Angles(0, 0, rig.spin) * CFrame.new(-DRUM)
	for _, p in rig.pieces do
		local cf
		if p.kind == "BladeB" then
			cf = outer * p.offset
		elseif p.kind == "Drum" then
			cf = drum * p.offset
		elseif p.kind == "Tooth" then
			cf = drum * CFrame.new(DRUM) * CFrame.Angles(0, 0, p.index * math.rad(72)) * CFrame.new(-DRUM) * p.offset
		elseif p.kind == "Link" then
			local y = LINK_FROM + (p.index - 1) * LINK_STEP + rig.chain
			cf = (if y > HINGE.Y then outer else weapon) * CFrame.new(LINK_X, y, 0) * p.offset
		else
			cf = weapon * p.offset
		end
		table.insert(bulkParts, p.part)
		table.insert(bulkCFrames, cf)
	end
	rig.tip = outer * TIP
end

local lastClock = os.clock()
local function step()
	local clock = os.clock()
	local dt = math.clamp(clock - lastClock, 1 / 240, 1 / 15)
	lastClock = clock
	local now = Deps.now()
	table.clear(bulkParts)
	table.clear(bulkCFrames)
	for model, rig in rigs do
		if not model.Parent then
			rig.folder:Destroy()
			rigs[model] = nil
			continue
		end
		local torso = model:FindFirstChild("UpperTorso")
		local hum = model:FindFirstChildOfClass("Humanoid")
		if not torso or not torso:IsA("BasePart") then
			rig.folder.Parent = nil
			continue
		end
		if not rig.folder.Parent then
			rig.folder.Parent = fxFolder
		end
		local strike = rig.strike
		local cutting = false
		if strike then
			Tendrils.advanceHitstop(strike, clock, dt)
			local t = clock - strike.start - strike.frozenFor
			local m = strike.move
			cutting = not m.harmless and ((t > m.hitAt - 0.12 and t < m.hitAt + 0.09) or (m.id == "Drive" and t > 0.46 and t < 0.6))
			if t > m.endAt then
				rig.strike = nil
			end
		end
		local alive = hum ~= nil and hum.Health > 0
		local want = alive and (rig.wantOut or clock < rig.predictedUntil)
		carry(rig, want, alive, dt)
		if rig.phase ~= "back" then
			Poses.stance(model, "Haul")
			rig.posed = true
		elseif rig.posed then
			rig.posed = false -- once: the form that comes after may have set its own
			Poses.stance(model, nil)
		end
		rig.rev = near(rig.rev, revs(rig, clock), 16, dt)
		if rig.trail.Enabled ~= cutting then
			rig.trail.Enabled = cutting
		end
		light(rig, clock, now, dt)
		draw(rig, torso, dt)
	end
	if #bulkParts > 0 then
		Workspace:BulkMoveTo(bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- ------------------------------------------------------------------ API
function Ratchet.init(folder: Folder, callback: Callback)
	fxFolder = folder
	onEvent = callback
	spot = Instance.new("Part")
	spot.Name = "RatchetSparks"
	spot.Size = Vector3.one * 0.2
	spot.Transparency = 1
	spot.Anchored = true
	spot.CanCollide, spot.CanQuery, spot.CanTouch = false, false, false
	spot.Parent = folder
	burst = sparkler(spot)
	burst.EmissionDirection = Enum.NormalId.Front
	-- one after the kagune, as they clear the stance of whoever has none
	RunService:BindToRenderStep("HollowRatchet", Enum.RenderPriority.Character.Value + 7, step)
	task.spawn(function()
		local kit = Shared:WaitForChild("RatchetKit", 20)
		if kit then
			pcall(function()
				ContentProvider:PreloadAsync(kit:GetDescendants())
			end)
		end
	end)
end

--- Drawn, or hanging on the back: a Warden always has it on.
function Ratchet.setOut(model: Model, out: boolean)
	local rig = getRig(model)
	if rig then
		rig.wantOut = out
		if not out then
			rig.predictedUntil = 0
			rig.strike = nil
		end
	end
end

--- The character is no Warden any more.
function Ratchet.hide(model: Model)
	local rig = rigs[model]
	if rig then
		rigs[model] = nil
		rig.folder:Destroy()
		if rig.posed then
			Poses.stance(model, nil)
		end
	end
end

function Ratchet.block(model: Model, on: boolean)
	local rig = rigs[model]
	if rig and on then
		rig.strike = nil
	end
end

local function sparksAt(pos: Vector3, dir: Vector3, count: number)
	spot.CFrame = CFrame.lookAt(pos, pos + dir)
	burst:Emit(count)
end

--- A hit landed on the flat of it.
function Ratchet.shudder(model: Model)
	local rig = rigs[model]
	if rig then
		rig.sparks:Emit(16)
		rig.rev = math.max(rig.rev, 0.5)
	end
end

--- The ground in front of someone, `reach` studs out.
local function ground(model: Model, reach: number): Vector3?
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { model, fxFolder }
	params.RespectCanCollide = true
	local hit = Workspace:Raycast((root.CFrame * CFrame.new(0, 1, -reach)).Position, Vector3.new(0, -7, 0), params)
	return if hit then hit.Position else nil
end

function Ratchet.strike(model: Model, moveId: string)
	local move = Kits.find(moveId)
	local rig = if move then getRig(model) else nil
	if not move or not rig then
		return
	end
	local clock = os.clock()
	local strike: Strike = { move = move, start = clock, frozenFor = 0, freezeUntil = 0, struck = false, teeth = Gears.teeth(model, Deps.now()) }
	rig.strike = strike
	-- a player's is only out while the server says so (1)
	if not Players:GetPlayerFromCharacter(model) then
		rig.predictedUntil = clock + MarrowLash.MARROW_LINGER
	end
	if moveId == "Redline" then
		task.delay(move.hitAt, function()
			if rig.strike == strike then
				rig.steamUntil = os.clock() + 0.7
				rig.sparks:Emit(24)
				local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root then
					Fx.shockRing(root.Position, Vector3.yAxis, 1.5, 9, 0.28)
				end
			end
		end)
	elseif moveId == "Deadfall" or moveId == "Overwind" then
		task.delay(move.hitAt, function()
			if rig.strike ~= strike then
				return
			end
			local at = ground(model, 5.5)
			if at then
				Fx.slam(at, false)
				sparksAt(at + Vector3.new(0, 0.2, 0), Vector3.new(0, 1, 0), 18 + 8 * strike.teeth)
			end
			if moveId == "Overwind" then
				rig.steamUntil = os.clock() + 0.45 + 0.1 * strike.teeth
				rig.kick -= math.rad(72) * strike.teeth -- the spring runs out
			end
		end)
	end
end

--- The strike was parried.
function Ratchet.deflect(model: Model)
	local rig = rigs[model]
	if rig then
		rig.strike = nil
		rig.rev = 0
		rig.sparks:Emit(12)
	end
end

--- A strike landed: hold it for the hitstop.
function Ratchet.freeze(model: Model, duration: number)
	local rig = rigs[model]
	local strike = rig and rig.strike
	if strike then
		strike.freezeUntil = math.max(strike.freezeUntil, os.clock() + duration)
	end
end

--- A strike of ours landed (not on a guard): the chain throws sparks back along the cut.
function Ratchet.hit(model: Model, _victim: Model, pos: Vector3, aim: Vector3, moveId: string)
	local rig = rigs[model]
	local teeth = if rig and rig.strike then rig.strike.teeth else 0
	local big = moveId == "Overwind"
	local heavy = big or moveId == "Deadfall" or moveId == "Piledrive"
	sparksAt(pos, Vector3.new(0, 0.5, 0) - aim, if big then 26 + 10 * teeth elseif heavy then 26 else 14)
	if big then
		Fx.shockRing(pos, aim, 1, 5 + 1.4 * teeth, 0.24)
	end
end

--- World position of the point of the blade.
function Ratchet.tip(model: Model, _side: string): Vector3?
	local rig = rigs[model]
	return if rig and rig.held > 0.5 then rig.tip else nil
end

return Ratchet
