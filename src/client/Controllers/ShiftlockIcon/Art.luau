--!strict
-- The shape of the shiftlock icon at any moment, as thin strokes in pixels around the centre (y down).
-- Pure maths, no Roblox types, so it can be previewed outside Studio.
--
-- At rest: a narrow eye made of two crossing blades with a red slit pupil, inside a broken ring of
-- four talons. A hit throws the talons out in a spin, widens the pupil and flashes red.
local Art = {}

export type Kind = "light" | "heavy" | "kill" | "guard"
export type Stroke = {
	points: { number }, -- x1, y1, x2, y2, ...
	red: number, -- 0 its own paper white, 1 red
	thickness: number,
	alpha: number, -- 1 solid, 0 gone
}

local REACH = { light = 4, heavy = 7, kill = 10, guard = -2 } -- how far the talons are thrown
local TURN = { light = 0.35, heavy = 0.9, kill = 1.57, guard = 0 } -- how far they twist
local GROW = { light = 0.16, heavy = 0.3, kill = 0.4, guard = -0.1 } -- how much the eye swells
Art.DURATION = { light = 0.24, heavy = 0.36, kill = 0.5, guard = 0.2 }

local function blade(out: { Stroke }, rise: number, flip: number, open: number, size: number)
	local points = {}
	for i = 0, 14 do
		local u = i / 14
		local x = -6.4 + 14.4 * u
		local y = 0.8 - 1.4 * u * open - rise * open * math.sin(math.pi * u ^ 0.86)
		-- past the corner the blade sweeps on down to its tip
		y += 3.6 * open * math.max(0, u - 0.8) ^ 1.3
		table.insert(points, x * flip * size)
		table.insert(points, y * flip * size)
	end
	table.insert(out, { points = points, red = 0, thickness = 1, alpha = 1 })
end

local function talon(angle: number, edge: number, radius: number, span: number): { number }
	local points = {}
	for i = 0, 10 do
		local u = i / 10 -- 0 at the root, 1 at the tip
		local a = angle + span * (u - 0.5)
		-- thick behind the middle, sharp at both ends, and the tip hooks inward
		local r = radius - 2.6 * u ^ 2.4 + edge * 0.85 * math.sin(math.pi * u ^ 0.7)
		table.insert(points, r * math.cos(a))
		table.insert(points, r * math.sin(a))
	end
	return points
end

--- open: 0 shut, 1 open. kind and age: the last hit and the seconds since. boost: 1, rising with a combo.
--- way: 1 or -1, which way this hit twists the talons.
function Art.strokes(open: number, kind: Kind?, age: number, boost: number, way: number): { Stroke }
	local out: { Stroke } = {}
	local throw, flash, grow, turn, pinch, ring = 0, 0, 0, 0, 0, 1
	if kind then
		local t = math.clamp(age / Art.DURATION[kind], 0, 1)
		-- full on the very first frame, so it lands with the hit, then eases home
		local left = (1 - t) ^ 2.2
		throw = REACH[kind] * left * boost
		turn = TURN[kind] * left * way
		grow = GROW[kind] * left * boost
		flash = if kind == "guard" then 0 else math.min(1, 1.5 * (1 - t))
		if kind == "guard" then
			pinch = 0.55 * left
		elseif kind ~= "light" then
			ring = t
		end
	end

	local size = 1 + grow
	local lids = open * (1 - pinch)
	for _, flip in { 1, -1 } do
		for _, rise in { 3.7, 4.2, 4.7 } do
			blade(out, rise, flip, lids, size)
		end
	end

	-- pupil: a slit at rest, wide open on a hit
	local wide = 0.6 + 1.7 * flash
	for _, bulge in { -wide, -wide / 2, 0, wide / 2, wide } do
		local points = {}
		for i = 0, 8 do
			local u = i / 8
			table.insert(points, bulge * math.sin(math.pi * u) * size)
			table.insert(points, (u - 0.5) * 5.2 * lids * size)
		end
		table.insert(out, { points = points, red = 1, thickness = 1.2, alpha = 1 })
	end

	for i = 0, 3 do
		local angle = i * math.pi / 2 - 0.55 + turn
		-- they slide in as the eye opens
		local radius = 11 + throw + 4 * (1 - open)
		for _, edge in { -1, 0, 1 } do
			table.insert(out, {
				points = talon(angle, edge, radius, 1.24),
				red = flash,
				thickness = 1,
				alpha = open,
			})
		end
	end

	-- heavy hits and kills send a ring out
	local points = {}
	local r = 15 + 11 * (1 - (1 - ring) ^ 3)
	for i = 0, 24 do
		local a = i / 24 * 2 * math.pi
		table.insert(points, r * math.cos(a))
		table.insert(points, r * math.sin(a))
	end
	table.insert(out, { points = points, red = if kind == "kill" then 1 else 0, thickness = 1.2, alpha = (1 - ring) * open })
	return out
end

return Art
