--!strict
--[[
	Ratchet: the Wardens' greatsword (client only, purely visual).

	A white blade that runs through a great golden ring, hooked like a sun, which turns about a stone at the hilt. It
	never folds: put away it hangs whole across the back. Every tooth the wearer winds (Combat/Gears) lights a stone
	on the ring and drives one plate of the blade (a fang) out, so that the light inside shows. When the ring runs
	fast, light is blown from the seams. Gold, until Redline turns it red.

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
local RatchetFX = require(script.Parent:WaitForChild("RatchetFX"))
local Tendrils = require(script.Parent:WaitForChild("Tendrils"))

local Ratchet = {}

-- ------------------------------------------------------------------ tuning
local GOLD, HOT = Color3.fromRGB(255, 184, 72), Color3.fromRGB(255, 62, 30)
-- the line its point leaves in the air (the cut itself is RatchetFX'): where, how broad, how clear
local BANDS = {
	{ from = Vector3.new(0, 8.35, 0), width = 0.26, clear = 0.15, bright = 1.2 },
}
local WAKE = 0.17 -- seconds it hangs in the air
local EMBER = Color3.fromRGB(255, 40, 10) -- HOT, for what glows: bright light washes out to yellow
local DULL = Color3.fromRGB(74, 64, 48) -- a tooth that is not wound
local TOOTH = 4 -- how bright a wound one is
local STEEL = Color3.fromRGB(255, 240, 214) -- the light that runs along a cutting edge
local GLINT = 4.2 -- seconds between one run of light over the points and the next
local SPARK = Color3.fromRGB(255, 196, 120)
Ratchet.GLOW = GOLD

-- seconds on the clock of Unsling and Sling (RatchetPoses)
local DRAW = { length = 1.5, grab = 0.3, open = 0.76, each = 0.06 } -- each: between one fang and the next
local STOW = { length = 0.9, shut = 0.06, each = 0.05, hang = 0.58 }

local DRUM = Vector3.new(0, 2.35, 0) -- the middle of the ring
local TIP = Vector3.new(0, 8.5, 0)
local LINKS, LINK_X, LINK_FROM, LINK_STEP = 10, 0, 3, 0.3 -- beads of light in the slot down the blade
-- the five fangs, right and left in turn and then the point: where each slides when it is wound, and its barb
local SLIDE = { Vector3.new(0.2, 0.1, 0), Vector3.new(-0.2, 0.1, 0), Vector3.new(0.22, 0.14, 0), Vector3.new(-0.22, 0.14, 0), Vector3.new(0, 0.34, 0) }
local POINTS = { Vector3.new(1, 3.52, 0), Vector3.new(-1, 3.52, 0), Vector3.new(1.18, 4.6, 0), Vector3.new(-1.18, 4.6, 0), TIP }
local AJAR = 0.3 -- how far one stands out that is not wound, while the blade is drawn
local STIFF, DAMP = 1500, 44 -- the spring that throws them out
-- where light is blown out between the plates, back and away from the point
local VENTS = { Vector3.new(0.85, 3.66, 0), Vector3.new(-0.85, 3.66, 0), Vector3.new(1, 4.78, 0), Vector3.new(-1, 4.78, 0), Vector3.new(0.9, 5.84, 0), Vector3.new(-0.9, 5.84, 0) }
local function blow(side: number): CFrame
	local up = Vector3.new(side * 0.6, -0.8, 0)
	return CFrame.fromMatrix(Vector3.zero, Vector3.new(0.8, side * 0.6, 0), up)
end
local CHAIN_SPEED = 15 -- studs a second, flat out
local DRUM_SPEED = 20 -- radians

-- where it hangs on the back (UpperTorso space): hilt over the right shoulder, the ring behind his head
local BACK = CFrame.fromMatrix(Vector3.new(2.2, 2.4, 1.01), Vector3.new(0.6258, -0.78, 0), Vector3.new(-0.78, -0.6258, 0))
-- and how a hand holds it
local DIAGONAL = math.sqrt(0.5)
local HAND = CFrame.fromMatrix(Vector3.zero, Vector3.new(0, -DIAGONAL, DIAGONAL), Vector3.new(0, -DIAGONAL, -DIAGONAL))

-- ------------------------------------------------------------------ types
type Piece = { part: BasePart, offset: CFrame, kind: string, index: number }
type Strike = { move: MarrowLash.Move, start: number, frozenFor: number, freezeUntil: number, struck: boolean, teeth: number }
type Sweep = { at: number, beams: { Beam } }
type Rig = {
	model: Model,
	folder: Model,
	pieces: { Piece },
	cells: { SurfaceAppearance }, -- a tooth's own
	fangs: { SurfaceAppearance }, -- a fang's own
	out: { number }, -- how far each stands out, and how fast it moves
	speed: { number },
	glows: { SurfaceAppearance }, -- every other part that has a light in it
	light: PointLight,
	sweeps: { Sweep },
	sweepNext: number,
	sweepAt: number,
	swept: CFrame?, -- where the blade was when the last piece was drawn
	jets: { ParticleEmitter },
	aura: { ParticleEmitter }, -- a haze round the stone, and embers off the blade, while it is drawn
	glints: { ParticleEmitter }, -- one on each point
	glintAt: number,
	sparks: ParticleEmitter,
	steam: ParticleEmitter,
	phase: string, -- back, drawing, out, stowing
	t: number, -- seconds into drawing or stowing
	wantOut: boolean,
	predictedUntil: number,
	held: number, -- 0 on the back, 1 in the hand
	shut: number, -- 1 on the back, 0 drawn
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
	tipWas: Vector3?,
	tipSpeed: number,
	flames: { ParticleEmitter }, -- off the blade, in Redline
	steamUntil: number,
}
export type Event = "swell" | "tear" | "spread" | "retract"
type Callback = (model: Model, event: Event, pos: Vector3, quick: boolean) -> ()

local rigs: { [Model]: Rig } = {}
local fxFolder: Folder
local onEvent: Callback? = nil
local spot: BasePart -- where the next cloud of dust comes from
local dust: ParticleEmitter
local bulkParts: { BasePart } = {}
local bulkCFrames: { CFrame } = {}

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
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
	local fangs: { SurfaceAppearance } = {}
	local named: { [string]: BasePart } = {}
	local function copy(tpl: BasePart, index: number)
		local fang = tonumber(tpl.Name:match("^Fang(%d)$"))
		index = fang or index
		local p = tpl:Clone()
		p.Parent = folder
		local turn = tpl:GetAttribute("Turn")
		table.insert(pieces, {
			part = p, kind = if fang then "Fang" else tpl.Name, index = index,
			offset = CFrame.new(tpl:GetAttribute("Center") :: Vector3) * (if typeof(turn) == "CFrame" then turn else CFrame.identity),
		})
		named[tpl.Name] = p
		local sa = p:FindFirstChildOfClass("SurfaceAppearance")
		if sa and tpl.Name == "Tooth" then
			cells[index] = sa
		elseif sa and fang then
			fangs[fang] = sa
		elseif sa and tpl.Name ~= "Clasp" then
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

	local spine, hub, point = named.Spine, named.Hub, named.Fang5
	local function at(host: BasePart, pos: Vector3, turn: CFrame?): Attachment
		local offset = CFrame.identity
		for _, p in pieces do
			if p.part == host then
				offset = p.offset
			end
		end
		local a = Instance.new("Attachment")
		a.CFrame = offset:Inverse() * CFrame.new(pos) * (turn or CFrame.identity)
		a.Parent = host
		return a
	end
	local air = Instance.new("Part") -- what the cuts are drawn from; it stays at the origin
	air.Name = "Sweep"
	air.Size = Vector3.one * 0.1
	air.Transparency = 1
	air.Anchored = true
	air.CanCollide, air.CanQuery, air.CanTouch = false, false, false
	air.CFrame = CFrame.identity
	air.Parent = folder
	local sweeps: { Sweep } = {}
	for _ = 1, 16 do
		local beams: { Beam } = {}
		for _, band in BANDS do
			local beam = Instance.new("Beam")
			beam.Attachment0, beam.Attachment1 = Instance.new("Attachment"), Instance.new("Attachment");
			(beam.Attachment0 :: Attachment).Parent, (beam.Attachment1 :: Attachment).Parent = air, air
			beam.Width0, beam.Width1 = band.width, band.width
			beam.FaceCamera = band.width < 0.5
			beam.LightEmission, beam.LightInfluence, beam.Brightness = 0.7, 0, band.bright
			beam.Segments = 8
			beam.Color = ColorSequence.new(STEEL)
			beam.Enabled = false
			beam.Parent = air
			table.insert(beams, beam)
		end
		table.insert(sweeps, { at = 0, beams = beams })
	end

	local glints: { ParticleEmitter } = {}
	for i, p in POINTS do
		local glint = Instance.new("ParticleEmitter")
		glint.Name = "Glint"
		glint.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		glint.Color = ColorSequence.new(STEEL)
		glint.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.35, if i == 5 then 1.5 else 0.9), NumberSequenceKeypoint.new(1, 0) })
		glint.Lifetime = NumberRange.new(0.24)
		glint.Speed = NumberRange.new(0)
		glint.Rotation = NumberRange.new(-12, 12)
		glint.RotSpeed = NumberRange.new(70)
		glint.LightEmission, glint.LightInfluence, glint.Brightness = 1, 0, 2.5
		glint.LockedToPart = true
		glint.ZOffset = 0.3
		glint.Rate = 0
		glint.Enabled = false
		glint.Parent = at(named["Fang" .. i], p)
		table.insert(glints, glint)
	end

	local light = Instance.new("PointLight")
	light.Name = "Gear"
	light.Color = GOLD
	light.Range = 10
	light.Brightness = 0
	light.Shadows = false
	light.Parent = at(hub, DRUM)

	local jets: { ParticleEmitter } = {}
	for _, p in VENTS do
		local jet = Instance.new("ParticleEmitter")
		jet.Name = "Jet"
		jet.Texture = "rbxasset://textures/particles/smoke_main.dds"
		jet.Color = ColorSequence.new(Color3.fromRGB(255, 244, 220), GOLD)
		jet.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(0.4, 0.42), NumberSequenceKeypoint.new(1, 0.1) })
		jet.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.5, 0.5), NumberSequenceKeypoint.new(1, 1) })
		jet.Lifetime = NumberRange.new(0.06, 0.13)
		jet.Speed = NumberRange.new(9, 17)
		jet.SpreadAngle = Vector2.new(7, 7)
		jet.Rotation = NumberRange.new(0, 360)
		jet.LightEmission, jet.LightInfluence, jet.Brightness = 1, 0, 3
		jet.Rate = 90
		jet.LockedToPart = true
		jet.Enabled = false
		jet.Parent = at(spine, p, blow(math.sign(p.X)))
		table.insert(jets, jet)
	end

	local haze = Instance.new("ParticleEmitter")
	haze.Name = "Haze"
	haze.Texture = "rbxasset://textures/particles/smoke_main.dds"
	haze.Color = ColorSequence.new(GOLD)
	haze.Size = NumberSequence.new(3.4, 4.6)
	haze.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.9), NumberSequenceKeypoint.new(1, 1) })
	haze.Lifetime = NumberRange.new(0.9)
	haze.Speed = NumberRange.new(0)
	haze.Rotation = NumberRange.new(0, 360)
	haze.RotSpeed = NumberRange.new(30)
	haze.LightEmission, haze.LightInfluence = 1, 0
	haze.LockedToPart = true
	haze.Rate = 5
	haze.Enabled = false
	haze.Parent = at(hub, DRUM)
	local motes = sparkler(spine)
	motes.Name = "Embers"
	motes.Color = ColorSequence.new(STEEL, GOLD)
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.13), NumberSequenceKeypoint.new(1, 0) })
	motes.Squash = NumberSequence.new(0)
	motes.Shape = Enum.ParticleEmitterShape.Box
	motes.Lifetime = NumberRange.new(0.7, 1.5)
	motes.Speed = NumberRange.new(0.3, 1.2)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Acceleration = Vector3.new(0, 1.6, 0)
	motes.Rate = 9

	local flames: { ParticleEmitter } = {}
	for i = 1, 4 do
		local f = Instance.new("ParticleEmitter")
		f.Name = "Flame"
		f.Texture = "rbxassetid://102773791162265" -- 8 x 8 frames, once through
		f.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
		f.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		f.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 120, 60)), ColorSequenceKeypoint.new(0.35, Color3.fromRGB(226, 30, 12)), ColorSequenceKeypoint.new(1, Color3.fromRGB(40, 6, 8)) })
		f.LightEmission, f.LightInfluence, f.Brightness = 0.7, 0, 1.5
		f.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(0.4, 1.5), NumberSequenceKeypoint.new(1, 2) })
		f.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(0.3, 0.45), NumberSequenceKeypoint.new(1, 1) })
		f.Lifetime = NumberRange.new(0.35, 0.65)
		f.Speed = NumberRange.new(0.5, 2)
		f.SpreadAngle = Vector2.new(60, 60)
		f.Acceleration = Vector3.new(0, 7, 0)
		f.Rotation = NumberRange.new(0, 360)
		f.Rate = 11
		f.Enabled = false
		f.Parent = at(spine, Vector3.new(0, 2.6 + 1.3 * i, 0))
		table.insert(flames, f)
	end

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
	steam.Parent = at(spine, VENTS[1], blow(1))

	model.Destroying:Once(function()
		RatchetFX.forget(model)
		folder:Destroy()
		rigs[model] = nil
	end)
	return {
		model = model, folder = folder, pieces = pieces, cells = cells, glows = glows, fangs = fangs,
		out = { 0, 0, 0, 0, 0 }, speed = { 0, 0, 0, 0, 0 },
		light = light, sweeps = sweeps, sweepNext = 1, sweepAt = 0, swept = nil, jets = jets, aura = { haze, motes }, glints = glints, glintAt = 0, sparks = sparkler(at(hub, Vector3.new(1.4, 2.5, 0))), steam = steam,
		phase = "back", t = 0, wantOut = false, predictedUntil = 0, held = 0, shut = 1,
		rev = 0, chain = 0, spin = 0, kick = 0, heat = 0, shown = -1, hot = false,
		strike = nil, posed = false, tip = nil, tipWas = nil, tipSpeed = 0, flames = flames, steamUntil = 0,
	}
end

local function getRig(model: Model): Rig?
	local rig = rigs[model]
	if not rig then
		local kit = Shared:FindFirstChild("RatchetKit")
		if not kit or not kit:FindFirstChild("Spine") or not kit:FindFirstChild("Fang5") then
			warn("[Ratchet] RatchetKit is missing")
			return nil
		end
		rig = buildRig(model, kit)
		rigs[model] = rig
	end
	return rig
end

--- Light runs up the points, one after the other.
local function glint(rig: Rig, apart: number)
	rig.glintAt = os.clock()
	for i, e in rig.glints do
		task.delay((i - 1) * apart, function()
			e:Emit(1)
		end)
	end
end

-- ------------------------------------------------------------------ per frame
local function tell(rig: Rig, event: Event, quick: boolean)
	local torso = rig.model:FindFirstChild("UpperTorso")
	if onEvent and torso and torso:IsA("BasePart") then
		onEvent(rig.model, event, torso.Position, quick)
	end
end

--- Where it is between the back and the hand.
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
	local held
	if rig.phase == "drawing" then
		local before = rig.t
		rig.t += dt
		held = smooth((rig.t - DRAW.grab) / 0.07)
		rig.shut = if rig.t < DRAW.open then 1 else 0
		if before < DRAW.open and rig.t >= DRAW.open then
			tell(rig, "spread", false)
		end
		for i = 1, 5 do -- one after another they slam out, and the wheel jumps a tooth with each
			local at = DRAW.open + (i - 1) * DRAW.each
			if before < at and rig.t >= at then
				rig.speed[i] = 34
				rig.kick += math.rad(24)
				rig.sparks:Emit(3)
			end
		end
		if rig.t >= DRAW.length then
			rig.phase = "out"
		end
	elseif rig.phase == "stowing" then
		rig.t += dt
		held = 1 - smooth((rig.t - STOW.hang) / 0.1)
		rig.shut = 1
		if rig.t >= STOW.length then
			rig.phase = "back"
		end
	elseif rig.phase == "out" then
		held, rig.shut = 1, 0
	else
		held, rig.shut = 0, 1
	end
	rig.held = near(rig.held, held, 45, dt)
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
		return if rig.phase == "drawing" and rig.t > DRAW.open then 0.5 else 0
	end
	-- the ring turns with the blade: every move of it winds it up
	return math.clamp((if rig.heat > 0.5 then 0.45 else 0.05) + rig.tipSpeed / 42, 0, 0.8)
end

local function light(rig: Rig, clock: number, now: number, dt: number)
	local redline = Gears.redline(rig.model, now)
	rig.heat = near(rig.heat, if redline > 0 then 1 else 0, if redline > 0 then 14 else 3, dt)
	local teeth = if rig.shut < 0.5 then Gears.teeth(rig.model, now) else 0
	local hot = rig.heat > 0.5
	if teeth ~= rig.shown or hot ~= rig.hot then
		if teeth > rig.shown and rig.shown >= 0 then
			rig.kick += math.rad(72) * (teeth - rig.shown)
			if rig.tip and rig.held > 0.9 then
				RatchetFX.sun(rig.folder:GetPivot(), 0.72, 0.4, hot)
			end
		end
		rig.shown, rig.hot = teeth, hot
		for i, sa in rig.cells do
			local lit = i <= teeth
			sa.EmissiveTint = if hot then EMBER else GOLD
			sa.Color = if lit then sa.EmissiveTint else DULL
			sa.EmissiveStrength = if not lit then 0 elseif hot then TOOTH * 0.6 else TOOTH
		end
		rig.light.Color = if hot then HOT else GOLD
		for _, sa in rig.glows do
			sa.EmissiveTint = if hot then EMBER else GOLD
		end
		for i, sa in rig.fangs do
			sa.EmissiveTint = if hot then EMBER elseif i <= teeth then GOLD else STEEL
		end
		local pale, full = if hot then Color3.fromRGB(255, 150, 110) else Color3.fromRGB(255, 236, 190), if hot then HOT else GOLD
		for _, sweep in rig.sweeps do
			for i, beam in sweep.beams do
				beam.Color = ColorSequence.new(if i == #BANDS then pale else full:Lerp(pale, 0.5))
			end
		end
		for _, jet in rig.jets do
			jet.Color = ColorSequence.new(pale, full)
		end
		rig.aura[1].Color, rig.aura[2].Color = ColorSequence.new(full), ColorSequence.new(pale, full)
		rig.aura[2].Rate = if hot then 45 else 9 + 5 * teeth
	end
	-- the last seconds before the teeth slip
	local left = Gears.left(rig.model, now)
	local waver = if redline <= 0 and teeth > 0 and left < 3 then 0.6 + 0.4 * math.cos(clock * 11) else 1
	rig.light.Brightness = (0.22 * teeth + 0.9 * rig.heat) * waver * rig.held
	local strength = (1.5 + 0.5 * teeth + 4 * rig.rev) * (1 - 0.8 * rig.shut) * (1 - 0.45 * rig.heat)
	strength = math.round(strength * 4) / 4
	for i, sa in rig.fangs do
		local s = if rig.shut > 0.5 then 0.25 elseif i <= teeth then 2.25 * waver + 2 * rig.rev else 1.25 + 1.5 * rig.rev
		s = math.round(s * (1 - 0.4 * rig.heat) * 4) / 4
		if sa.EmissiveStrength ~= s then
			sa.EmissiveStrength = s
		end
	end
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

local function draw(rig: Rig, torso: BasePart, dt: number): CFrame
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
	for i = 1, 5 do
		-- shut on the back, ajar in the hand, out when its tooth is wound; on the way out of the back each waits its turn
		local goal = if i <= rig.shown then 1 + 0.25 * rig.heat else AJAR
		if rig.phase == "stowing" then
			goal = if rig.t > STOW.shut + (5 - i) * STOW.each then 0 else AJAR
		elseif rig.phase == "drawing" then
			goal = if rig.t < DRAW.open + (i - 1) * DRAW.each then 0 elseif rig.t < DRAW.open + 0.5 then 1 else goal
		elseif rig.shut > 0.5 then
			goal = 0
		end
		local d = math.min(dt, 1 / 45) -- a stiff spring runs away on a long frame
		local v = rig.speed[i] + ((goal - rig.out[i]) * STIFF - rig.speed[i] * DAMP) * d
		rig.speed[i] = math.clamp(v, -60, 60)
		rig.out[i] = math.clamp(rig.out[i] + rig.speed[i] * d, 0, 1.7)
	end

	rig.chain = (rig.chain + rig.rev * CHAIN_SPEED * dt) % LINK_STEP
	local step = rig.kick * (1 - math.exp(-18 * dt))
	rig.kick -= step
	rig.spin = (rig.spin + step + rig.rev * DRUM_SPEED * dt) % (2 * math.pi)
	local drum = weapon * CFrame.new(DRUM) * CFrame.Angles(0, 0, rig.spin) * CFrame.new(-DRUM)
	for _, p in rig.pieces do
		local cf
		if p.kind == "Fang" then
			cf = weapon * CFrame.new(SLIDE[p.index] * rig.out[p.index]) * p.offset
		elseif p.kind == "Clasp" then
			cf = back * p.offset -- it stays on him
		elseif p.kind == "Wheel" then
			cf = drum * p.offset
		elseif p.kind == "Tooth" then
			cf = drum * CFrame.new(DRUM) * CFrame.Angles(0, 0, p.index * math.rad(72)) * CFrame.new(-DRUM) * p.offset
		elseif p.kind == "Link" then
			local y = LINK_FROM + (p.index - 1) * LINK_STEP + rig.chain
			cf = weapon * CFrame.new(LINK_X, y, 0) * p.offset
		else
			cf = weapon * p.offset
		end
		table.insert(bulkParts, p.part)
		table.insert(bulkCFrames, cf)
	end
	rig.tip = weapon * TIP
	rig.folder.WorldPivot = weapon * CFrame.new(DRUM)
	return weapon
end

--- The wake of a cut: between one frame and the next the blade is taken round the hand, so it is a true curve however
--- fast it goes.
local function wake(rig: Rig, weapon: CFrame, cutting: boolean, clock: number)
	local was = rig.swept
	if not cutting then
		rig.swept = nil
	elseif not was then
		rig.swept, rig.sweepAt = weapon, clock
	elseif clock - rig.sweepAt > 1 / 90 and ((was * TIP) - (weapon * TIP)).Magnitude > 0.25 then
		local sweep = rig.sweeps[rig.sweepNext]
		rig.sweepNext = rig.sweepNext % #rig.sweeps + 1
		rig.swept, rig.sweepAt, sweep.at = weapon, clock, clock
		local early, late = was:Lerp(weapon, 0.04), was:Lerp(weapon, 0.96)
		for i, beam in sweep.beams do
			local p = BANDS[i].from
			local p0, p1 = was * p, weapon * p
			local v0, v1 = (early * p - p0) / 0.04, (p1 - late * p) / 0.04
			beam.CurveSize0, beam.CurveSize1 = v0.Magnitude / 3, v1.Magnitude / 3
			for j, a in { beam.Attachment0 :: Attachment, beam.Attachment1 :: Attachment } do
				local x = (if j == 1 then v0 else v1).Unit
				local up = (if j == 1 then was else weapon).UpVector
				a.CFrame = CFrame.fromMatrix(if j == 1 then p0 else p1, x, (up - x * up:Dot(x)).Unit)
			end
			beam.Enabled = true
		end
	end
	for _, sweep in rig.sweeps do
		if sweep.beams[1].Enabled then
			local age = (clock - sweep.at) / WAKE
			for i, beam in sweep.beams do
				local clear = BANDS[i].clear
				local function at(x: number): number
					return 1 - (1 - clear) * (1 - math.clamp(x, 0, 1))
				end
				beam.Transparency = NumberSequence.new(at(age + 0.1), at(age))
				beam.Enabled = age < 1
			end
		end
	end
end

--- How fast the point moves over the body, and what it does when it comes down on the road with nobody swinging.
local function heft(rig: Rig, torso: BasePart, dt: number)
	local tip = rig.tip
	if not tip or rig.phase ~= "out" then
		rig.tipWas, rig.tipSpeed = nil, 0
		return
	end
	local here = torso.CFrame:PointToObjectSpace(tip)
	local was = rig.tipWas
	rig.tipWas = here
	if not was then
		return
	end
	local before = rig.tipSpeed
	local now = (here - was).Magnitude / dt
	rig.tipSpeed = near(before, now, 20, dt)
	if not rig.strike and before > 15 and now < before * 0.5 then
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { rig.model, fxFolder }
		params.RespectCanCollide = true
		local hit = Workspace:Raycast(tip + Vector3.new(0, 1, 0), Vector3.new(0, -2.4, 0), params)
		if hit then
			RatchetFX.spit(hit.Position + Vector3.new(0, 0.1, 0), Vector3.yAxis, 2, 10, rig.hot)
			RatchetFX.sun(CFrame.new(hit.Position + Vector3.new(0, 0.07, 0)) * CFrame.Angles(-math.pi / 2, 0, 0), 0.5, 0.45, rig.hot)
		end
	end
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
		local firing = rig.rev > 0.6
		if rig.jets[1].Enabled ~= firing then
			for _, jet in rig.jets do
				jet.Enabled = firing
			end
		end
		local alight = rig.phase == "out"
		if rig.aura[1].Enabled ~= alight then
			for _, e in rig.aura do
				e.Enabled = alight
			end
		end
		local burning = alight and rig.heat > 0.5
		if rig.flames[1].Enabled ~= burning then
			for _, e in rig.flames do
				e.Enabled = burning
			end
		end
		light(rig, clock, now, dt)
		if rig.phase == "out" and not rig.strike and clock - rig.glintAt > GLINT then
			glint(rig, 0.06)
		end
		local weapon = draw(rig, torso, dt)
		wake(rig, weapon, cutting, clock)
		heft(rig, torso, dt)
		-- the ring's own light: a little more of it with every tooth
		local strength = if alight then math.clamp(0.11 * math.max(rig.shown, 0) + 0.4 * rig.heat + 0.45 * (rig.rev - 0.1), 0, 1) else 0
		RatchetFX.halo(model, weapon * CFrame.new(DRUM), strength, rig.hot, dt)
	end
	if #bulkParts > 0 then
		Workspace:BulkMoveTo(bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	RatchetFX.step(dt) -- after the blade: the cut follows its point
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
	dust = Instance.new("ParticleEmitter")
	dust.Name = "Dust"
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(128, 126, 124))
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 3) })
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(0.4, 0.76), NumberSequenceKeypoint.new(1, 1) })
	dust.Lifetime = NumberRange.new(0.4, 0.9)
	dust.Speed = NumberRange.new(4, 11)
	dust.SpreadAngle = Vector2.new(70, 70)
	dust.Drag = 4
	dust.Rotation = NumberRange.new(0, 360)
	dust.LightInfluence = 1
	dust.Rate = 0
	dust.Enabled = false
	dust.Parent = spot
	-- one after the kagune, as they clear the stance of whoever has none
	RunService:BindToRenderStep("HollowRatchet", Enum.RenderPriority.Character.Value + 7, step)
	task.spawn(function()
		local kit = Shared:WaitForChild("RatchetKit", 20)
		if kit then
			pcall(function()
				ContentProvider:PreloadAsync(kit:GetDescendants())
			end)
		end
		local fxKit = Shared:WaitForChild("RatchetFxKit", 20)
		if fxKit then
			pcall(function()
				local all = fxKit:GetDescendants()
				for _, wearer in RatchetFX.pictures() do
					table.insert(all, wearer)
				end
				ContentProvider:PreloadAsync(all)
			end)
			RatchetFX.init(fxFolder, fxKit)
		else
			warn("[Ratchet] RatchetFxKit is missing")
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
		RatchetFX.forget(model)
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
	local source: RatchetFX.Source = {
		model = model,
		time = function()
			return if rig.strike == strike then os.clock() - strike.start - strike.frozenFor else nil
		end,
		tip = function()
			return if rig.held > 0.5 then rig.tip else nil
		end,
		stopped = function()
			return os.clock() < strike.freezeUntil
		end,
	}
	local hot = rig.hot
	RatchetFX.swing(moveId, source, if moveId == "Overwind" then 1 + 0.05 * strike.teeth else 1, hot)
	if moveId == "Drive" then
		RatchetFX.swing("DriveOut", source, 1, hot)
		task.delay(0.2, function() -- the ring runs down the line of the thrust
			local root = model:FindFirstChild("HumanoidRootPart")
			if rig.strike == strike and root and root:IsA("BasePart") then
				for i = 1, 3 do
					RatchetFX.sun(root.CFrame * CFrame.new(0, 0.1, -3.4 - 3.4 * i), 1.02 - 0.2 * i, 0.42, hot, 0.05 * i)
				end
			end
		end)
	elseif moveId == "Brace" then
		task.delay(0.04, function() -- it opens in front of him like a shield
			local root = model:FindFirstChild("HumanoidRootPart")
			if rig.strike == strike and root and root:IsA("BasePart") then
				RatchetFX.sun(root.CFrame * CFrame.new(-0.3, 0.5, -2.6), 1.45, 0.6, hot)
				RatchetFX.sun(root.CFrame * CFrame.new(-0.3, 0.5, -3.1), 0.8, 0.45, hot, 0.07)
			end
		end)
	end
	if moveId == "Redline" then
		task.delay(move.hitAt, function()
			if rig.strike == strike then
				rig.steamUntil = os.clock() + 0.7
				rig.sparks:Emit(24)
				local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root then
					local at = ground(model, 0)
					if at then
						RatchetFX.slam(at, 3, true)
					end
					RatchetFX.sun(root.CFrame * CFrame.new(0, 1.6, 1.6), 1.9, 0.9, true)
					Fx.shockRing(root.Position, Vector3.yAxis, 1.5, 9, 0.28)
				end
			end
		end)
	elseif moveId == "Notch" or moveId == "Backspin" or moveId == "Crank" then
		task.delay(move.hitAt - 0.2, function() -- at the top of it, before it falls
			if rig.strike == strike then
				glint(rig, 0.015)
			end
		end)
		-- the weight of it lands in his feet, and its points tear up what they touch
		task.delay(move.hitAt + 0.05, function()
			if rig.strike ~= strike then
				return
			end
			if model == Players.LocalPlayer.Character then
				Fx.shake(0.16, 0.14)
			end
			local tip = rig.tip
			local root = model:FindFirstChild("HumanoidRootPart")
			if tip and root and root:IsA("BasePart") then
				local params = RaycastParams.new()
				params.FilterDescendantsInstances = { model, fxFolder }
				params.RespectCanCollide = true
				local hit = Workspace:Raycast(tip + Vector3.new(0, 1, 0), Vector3.new(0, -2.8, 0), params)
				if hit then
					RatchetFX.spit(hit.Position + Vector3.new(0, 0.1, 0), Vector3.new(0, 1, 0) - root.CFrame.RightVector, 2, 18, hot)
					spot.CFrame = CFrame.new(hit.Position)
					dust:Emit(7)
				end
			end
		end)
	elseif moveId == "Deadfall" or moveId == "Overwind" then
		task.delay(move.hitAt - 0.24, function()
			if rig.strike == strike then
				glint(rig, 0.02)
			end
		end)
		task.delay(move.hitAt, function()
			if rig.strike ~= strike then
				return
			end
			local at = ground(model, 5.5)
			if at then
				Fx.slam(at, true)
				if model == Players.LocalPlayer.Character then
					Fx.shake(0.75, 0.3)
				end
				RatchetFX.slam(at, if moveId == "Overwind" then strike.teeth else 2, hot)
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

--- A strike of ours landed (not on a guard).
function Ratchet.hit(model: Model, victim: Model, pos: Vector3, aim: Vector3, moveId: string)
	local rig = rigs[model]
	local teeth = if rig and rig.strike then rig.strike.teeth else 0
	local big = moveId == "Overwind"
	RatchetFX.contact(moveId, model, victim, pos, aim, if big then teeth else 0, rig ~= nil and rig.hot)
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
