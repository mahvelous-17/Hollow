--!strict
--[[
	The effects of the skill tree: bursts, shock rings, sparks, embers and splinters of crystal. All of them
	are pictures of light by tools/ui_art/fx.py that are moved here, one list for everything, and the labels
	are used again when they are done. Places are in points from the middle of the tree.
	Two layers: what is behind the skills, so that the crystals stay clear, and what flies in front.
]]
local Ui = script.Parent.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))

local WHITE = Color3.new(1, 1, 1)
local MID = Vector2.new(0.5, 0.5)
local TAU = math.pi * 2
local FRAMES = 16 -- of the burst, four in a row
local MOST = 260 -- pieces at once; past that the small ones are left out

-- size: its first and its last one. wide: how much wider than high. clear: how faint at its best
type Piece = {
	label: ImageLabel, next: ImageLabel?, p: Vector2, v: Vector2, drag: number, push: Vector2, goal: Vector2?,
	life: number, at: number, from: number, to: number, wide: number, clear: number, rise: number,
	turn: number, spin: number, fly: boolean, seed: number, twinkle: number, ease: number,
}

local Light = {}

function Light.new(behind: Frame, front: Frame)
	local pieces: { Piece } = {}
	local spare: { ImageLabel } = {}

	local function take(name: string, parent: Instance, color: Color3, z: number): ImageLabel
		local label = table.remove(spare)
		if not label then
			label = Art.sprite(name, { AnchorPoint = MID, ImageTransparency = 1 })
		end
		local l = label :: ImageLabel
		Art.set(l, name)
		l.ImageColor3, l.ZIndex, l.Rotation, l.Visible, l.Parent = color, z, 0, true, parent
		return l
	end

	local function put(name: string, at: Vector2, color: Color3, how: { [string]: any }): Piece?
		if #pieces >= MOST and not how.must then
			return nil
		end
		local parent = if how.behind then behind else front
		local piece: Piece = {
			label = take(name, parent, color, how.z or 2), next = nil, p = at, v = how.v or Vector2.zero, drag = how.drag or 0, push = how.push or Vector2.zero,
			goal = how.goal, life = how.life or 1, at = -(how.wait or 0), from = how.from or 10, to = how.to or how.from or 10, wide = how.wide or 1, clear = how.clear or 0,
			rise = how.rise or 0.06, turn = how.turn or 0, spin = how.spin or 0, fly = how.fly == true, seed = math.random() * TAU, twinkle = how.twinkle or 0, ease = how.ease or 3,
		}
		piece.label.ImageTransparency = 1
		table.insert(pieces, piece)
		return piece
	end

	local fx = {}

	--- Light that tears itself apart. In its colour behind the skills, and its white heart in front.
	function fx.burst(at: Vector2, size: number, color: Color3, life: number, heart: number?)
		local turn = math.random(0, 359)
		local one = put("FxBurst", at, color, { behind = true, must = true, life = life, from = size * 0.86, to = size, turn = turn, z = 3 }) :: Piece
		one.next = take("FxBurst", behind, color, 3)
		if heart then
			local two = put("FxBurst", at, color:Lerp(WHITE, 0.8), { must = true, life = life * 0.8, from = size * 0.62, to = size * 0.74, turn = turn + 40, clear = heart, z = 3 }) :: Piece
			two.next = take("FxBurst", front, two.label.ImageColor3, 3)
		end
	end

	--- A shock ring that runs outwards.
	function fx.ring(at: Vector2, from: number, to: number, life: number, color: Color3, clear: number, wait: number?)
		put("FxRing", at, color, { behind = true, must = true, life = life, from = from, to = to, clear = clear, turn = math.random(0, 359), spin = 20, ease = 4, wait = wait, rise = 0.02, z = 2 })
	end

	--- A point of light, as a lens sees it.
	function fx.glint(at: Vector2, size: number, color: Color3, life: number, clear: number?, turn: number?)
		put("FxGlint", at, color:Lerp(WHITE, 0.55), { life = life, from = size * 0.35, to = size, clear = clear or 0, turn = turn or 0, spin = 26, ease = 3, rise = 0.14, z = 6, must = true })
	end

	--- Light of any picture, for a moment.
	function fx.glow(name: string, at: Vector2, from: number, to: number, life: number, color: Color3, clear: number, spin: number?)
		put(name, at, color, { behind = true, must = true, life = life, from = from, to = to, clear = clear, spin = spin or 0, rise = 0.08, turn = math.random(0, 359), z = 1 })
	end

	--- Sparks in every direction, or round `way` if there is one.
	function fx.sparks(at: Vector2, n: number, color: Color3, fast: number, start: number, way: Vector2?)
		for _ = 1, n do
			local a = if way then math.atan2(way.Y, way.X) + (math.random() - 0.5) * 1.5 else math.random() * TAU
			local d = Vector2.new(math.cos(a), math.sin(a))
			local k = 0.25 + 0.75 * math.random() ^ 1.6
			put("FxStreak", at + d * start, color:Lerp(WHITE, 0.25 + 0.5 * math.random()), { v = d * fast * k, drag = 4.4, push = Vector2.new(0, 70), life = 0.35 + 0.55 * math.random(), from = 5 + 5 * math.random(), to = 1.5, fly = true, rise = 0.02, z = 4 })
		end
	end

	--- Embers that hang in the air and go up.
	function fx.embers(at: Vector2, n: number, color: Color3, fast: number, start: number)
		for _ = 1, n do
			local a = math.random() * TAU
			local d = Vector2.new(math.cos(a), math.sin(a))
			put("FxMote", at + d * start * (0.6 + 0.5 * math.random()), color:Lerp(WHITE, 0.3 * math.random()), { v = d * fast * (0.2 + 0.8 * math.random()), drag = 2.6, push = Vector2.new(0, -26), life = 1.1 + 1.9 * math.random(), from = 9 + 11 * math.random() ^ 2, to = 4, clear = 0.05, twinkle = 0.5, rise = 0.1, z = 4 })
		end
	end

	--- Splinters of the crystal.
	function fx.shards(at: Vector2, n: number, color: Color3, fast: number, start: number)
		for i = 1, n do
			local a = (i + math.random() * 0.8) / n * TAU
			local d = Vector2.new(math.cos(a), math.sin(a))
			put("FxShard" .. math.random(1, 4), at + d * start, color:Lerp(WHITE, 0.25), { v = d * fast * (0.5 + 0.6 * math.random()), drag = 2.2, push = Vector2.new(0, 260), life = 0.7 + 0.5 * math.random(), from = 15 + 15 * math.random(), to = 9, turn = math.random(0, 359), spin = math.random(-520, 520), rise = 0.01, clear = 0.05, z = 5 })
		end
	end

	--- Motes that are drawn into a place, and are there after `life`.
	function fx.gather(at: Vector2, n: number, color: Color3, far: number, life: number)
		for _ = 1, n do
			local a = math.random() * TAU
			local d = Vector2.new(math.cos(a), math.sin(a))
			put("FxMote", at + d * far * (0.7 + 0.5 * math.random()), color:Lerp(WHITE, 0.35), { v = Vector2.new(-d.Y, d.X) * far * 1.6, goal = at, life = life * (0.7 + 0.3 * math.random()), from = 12 + 9 * math.random(), to = 5, rise = 0.25, z = 4 })
		end
	end

	--- One ember.
	function fx.mote(at: Vector2, v: Vector2, color: Color3, size: number, life: number, goal: Vector2?)
		put("FxMote", at, color, { v = v, drag = 0.5, goal = goal, push = if goal then Vector2.zero else Vector2.new(0, -7), life = life, from = size, to = size * 0.4, clear = 0.05, twinkle = 0.4, rise = 0.25, z = 1 })
	end

	local function frame(label: ImageLabel, i: number)
		i = math.clamp(i, 0, FRAMES - 1)
		label.ImageRectOffset = Vector2.new(i % 4 * 256, i // 4 * 256)
	end

	function fx.step(dt: number)
		for i = #pieces, 1, -1 do
			local o = pieces[i]
			o.at += dt
			if o.at >= o.life then
				o.label.Visible = false
				table.insert(spare, o.label)
				if o.next then
					o.next.Visible = false
					table.insert(spare, o.next)
				end
				pieces[i] = pieces[#pieces]
				pieces[#pieces] = nil
				continue
			elseif o.at < 0 then
				continue
			end
			local t = o.at / o.life
			if o.goal then -- it winds its way in
				local left = math.max(o.life - o.at, 0.03)
				o.v = o.v:Lerp((o.goal - o.p) / left, math.min(1, dt * (4 + 26 * t)))
			else
				o.v = o.v * math.exp(-o.drag * dt) + o.push * dt
			end
			o.p += o.v * dt
			local size = o.from + (o.to - o.from) * (1 - (1 - t) ^ o.ease)
			local light = math.min(t / o.rise, 1)
			if not o.next then
				light *= (1 - t) ^ 1.3 -- the burst goes out by itself
			end
			if o.twinkle > 0 then
				light *= 1 - o.twinkle * (0.5 + 0.5 * math.sin(o.at * 11 + o.seed))
			end
			light *= 1 - o.clear
			local place = UDim2.fromOffset(o.p.X, o.p.Y)
			o.label.Position = place
			if o.fly then
				local fast = o.v.Magnitude
				o.label.Size = UDim2.fromOffset(6 + fast * 0.11, size)
				o.label.Rotation = math.deg(math.atan2(o.v.Y, o.v.X))
			else
				o.turn += o.spin * dt
				o.label.Size = UDim2.fromOffset(size * o.wide, size)
				o.label.Rotation = o.turn
			end
			local nxt = o.next
			if nxt then -- each picture of the burst melts into the one after it
				local f = t * FRAMES
				local k = f % 1
				frame(o.label, math.floor(f))
				frame(nxt, math.floor(f) + 1)
				nxt.Position, nxt.Size, nxt.Rotation = place, o.label.Size, o.turn
				o.label.ImageTransparency = 1 - light * math.min(1, (1 - k) * 1.35)
				nxt.ImageTransparency = 1 - light * math.min(1, k * 1.35)
			else
				o.label.ImageTransparency = 1 - light
			end
		end
	end

	--- Nothing is left of it.
	function fx.clear()
		for _, o in pieces do
			o.label:Destroy()
			if o.next then
				o.next:Destroy()
			end
		end
		table.clear(pieces)
	end

	return fx
end

return Light
