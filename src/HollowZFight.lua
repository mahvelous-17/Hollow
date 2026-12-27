-- HollowZFight: finds pairs of visible block faces that lie in the same plane, face the same way
-- and overlap. Those pairs flicker (z-fight). Standing rule from Aaron (2026-12-09): run this after
-- every build step and fix until it reports 0 pairs.
--   local Z = require(game.ServerStorage.HollowZFight:Clone())
--   local pairs, list = Z.scan(root)            -- count + details
--   local fixed = Z.fix(root)                    -- nudges until 0 (returns passes, last count)
-- Only Block parts are tested; cylinders, balls, wedges and meshes are skipped.
-- Faces closer than PLANE_EPS along the normal count as coplanar.
local Z = {}
local PLANE_EPS = 0.012
local NUDGE = 0.025
local MIN_OVERLAP = 0.0025 -- square studs

local FACES = {
	{ Vector3.new(1, 0, 0), "X", "Y", "Z" }, { Vector3.new(-1, 0, 0), "X", "Y", "Z" },
	{ Vector3.new(0, 1, 0), "Y", "X", "Z" }, { Vector3.new(0, -1, 0), "Y", "X", "Z" },
	{ Vector3.new(0, 0, 1), "Z", "X", "Y" }, { Vector3.new(0, 0, -1), "Z", "X", "Y" },
}

local function visible(p)
	return p:IsA("Part") and p.Shape == Enum.PartType.Block and p.Transparency < 0.98
		and not p:FindFirstAncestorOfClass("Tool")
end

-- returns list of faces: {part, n (world), d, corners {4 world points}, area}
local function faces(p)
	local out = {}
	local cf, s = p.CFrame, p.Size
	for _, f in ipairs(FACES) do
		local ln, a, b, c = f[1], f[2], f[3], f[4]
		local half = s[a] / 2
		local centerL = ln * half
		local u = Vector3.new(b == "X" and 1 or 0, b == "Y" and 1 or 0, b == "Z" and 1 or 0) * (s[b] / 2)
		local v = Vector3.new(c == "X" and 1 or 0, c == "Y" and 1 or 0, c == "Z" and 1 or 0) * (s[c] / 2)
		local n = cf:VectorToWorldSpace(ln)
		local ctr = cf:PointToWorldSpace(centerL)
		local pts = {
			cf:PointToWorldSpace(centerL + u + v), cf:PointToWorldSpace(centerL - u + v),
			cf:PointToWorldSpace(centerL - u - v), cf:PointToWorldSpace(centerL + u - v),
		}
		table.insert(out, { part = p, n = n, d = n:Dot(ctr), pts = pts, area = s[b] * s[c] })
	end
	return out
end

-- convex polygon clip (Sutherland-Hodgman) in 2D
local function clip(poly, a, b)
	local out = {}
	local function inside(p) return (b.X - a.X) * (p.Y - a.Y) - (b.Y - a.Y) * (p.X - a.X) >= 0 end
	local function inter(p, q)
		local x1, y1, x2, y2 = a.X, a.Y, b.X, b.Y
		local x3, y3, x4, y4 = p.X, p.Y, q.X, q.Y
		local den = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4)
		if math.abs(den) < 1e-9 then return q end
		local t = ((x1 - x3) * (y3 - y4) - (y1 - y3) * (x3 - x4)) / den
		return Vector2.new(x1 + t * (x2 - x1), y1 + t * (y2 - y1))
	end
	for i = 1, #poly do
		local cur, prev = poly[i], poly[(i - 2) % #poly + 1]
		if inside(cur) then
			if not inside(prev) then table.insert(out, inter(prev, cur)) end
			table.insert(out, cur)
		elseif inside(prev) then
			table.insert(out, inter(prev, cur))
		end
	end
	return out
end
local function area2(poly)
	local s = 0
	for i = 1, #poly do local p, q = poly[i], poly[i % #poly + 1]; s += p.X * q.Y - q.X * p.Y end
	return s / 2
end
local function overlap(fa, fb)
	-- project both faces onto fa's plane basis
	local n = fa.n
	local e1 = (fa.pts[1] - fa.pts[2]).Unit
	local e2 = n:Cross(e1)
	local function proj(pts)
		local o = {}
		for i, p in ipairs(pts) do o[i] = Vector2.new(p:Dot(e1), p:Dot(e2)) end
		if area2(o) < 0 then local r = {} for i = #o, 1, -1 do table.insert(r, o[i]) end o = r end
		return o
	end
	local A, B = proj(fa.pts), proj(fb.pts)
	local poly = A
	for i = 1, #B do
		if #poly == 0 then return 0 end
		poly = clip(poly, B[i], B[i % #B + 1])
	end
	if #poly < 3 then return 0 end
	return math.abs(area2(poly))
end

function Z.scan(root, opts)
	opts = opts or {}
	local buckets = {}
	local count, list = 0, {}
	local k = 0
	for _, p in ipairs(root:GetDescendants()) do
		if p:IsA("BasePart") and visible(p) then
			for _, f in ipairs(faces(p)) do
				local nk = string.format("%d,%d,%d", math.floor(f.n.X * 200 + 0.5), math.floor(f.n.Y * 200 + 0.5), math.floor(f.n.Z * 200 + 0.5))
				local dk = math.floor(f.d / 0.05 + 0.5)
				for dd = -1, 1 do
					local key = nk .. "|" .. (dk + dd)
					local b = buckets[key]
					if b then
						for _, g in ipairs(b) do
							if g.part ~= p and math.abs(g.d - f.d) < PLANE_EPS and g.n:Dot(f.n) > 0.9999 then
								local ov = overlap(g, f)
								if ov > MIN_OVERLAP then
									count += 1
									if #list < (opts.max or 5000) then table.insert(list, { a = g.part, b = p, n = f.n, area = ov }) end
								end
							end
						end
					end
				end
				local key = nk .. "|" .. dk
				buckets[key] = buckets[key] or {}
				table.insert(buckets[key], f)
			end
			k += 1
			if k % 1500 == 0 then task.wait() end
		end
	end
	return count, list
end

-- Moves the smaller part of each pair a little outward along the shared normal, repeating until clean.
function Z.fix(root, maxPasses)
	local last
	for pass = 1, maxPasses or 6 do
		local n, list = Z.scan(root)
		last = n
		if n == 0 then return pass - 1, 0 end
		local moved = {}
		for i, e in ipairs(list) do
			local va = e.a.Size.X * e.a.Size.Y * e.a.Size.Z
			local vb = e.b.Size.X * e.b.Size.Y * e.b.Size.Z
			local mover = va <= vb and e.a or e.b
			if not moved[mover] then
				moved[mover] = true
				-- staggered offsets so crossing pieces do not land in the same new plane
				mover.CFrame = mover.CFrame + e.n * (NUDGE * 0.7 + (i % 7) * 0.007 + pass * 0.003)
			end
		end
		task.wait()
	end
	return maxPasses or 6, last
end

return Z
