-- HollowTowerSides: close-up detail for the side and back walls of tower models (SideL, SideR, Back).
-- Each exposed face gets floor joint bands, small framed windows with sills, a downpipe with
-- clamps, wall AC units (kit 2 mesh) with a duct, and rain streaks. A face is skipped when another
-- building stands within 2.5 studs of it (a party wall nobody can see).
-- Idempotent: models are marked with the DetailSides attribute.
local CS = game:GetService("CollectionService")
local T = {}

local function P(parent, name, size, cf, col, mat, props)
	local p = Instance.new("Part")
	p.Name = name; p.Size = size; p.CFrame = cf; p.Color = col
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = true; p.CanTouch = false; p.CanQuery = false; p.CanCollide = false
	p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
	if size.Magnitude < 3 then p.CastShadow = false end
	if props then for k, v in pairs(props) do p[k] = v end end
	p.Parent = parent
	return p
end

local function floorHeights(model, O)
	local ys, seen = {}, {}
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and (p.Name == "Slab" or p.Name == "FloorSlab" or p.Name == "SlabBand" or p.Name == "BalSlab") then
			local y = math.floor(O:PointToObjectSpace(p.Position).Y * 2 + 0.5) / 2
			if y > 3 and not seen[y] then seen[y] = true; table.insert(ys, y) end
		end
	end
	table.sort(ys)
	return ys
end

local function blocked(model, origin, dir)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { model }
	local hit = workspace:Raycast(origin, dir * 2.5, rp)
	return hit ~= nil and hit.Instance.Size.Magnitude > 8
end

function T.apply(model, seed)
	if model:GetAttribute("DetailSides") then return 0 end
	model:SetAttribute("DetailSides", true)
	local O = model.WorldPivot
	local rng = Random.new(seed or 3)
	local kit = game.ServerStorage:FindFirstChild("HollowKit2")
	local folder = Instance.new("Model"); folder.Name = "SideDetail"; folder.Parent = model
	local floors = floorHeights(model, O)
	local n = 0
	for _, nm in ipairs({ "SideL", "SideR", "Back" }) do
		local w = model:FindFirstChild(nm)
		if w and w:IsA("BasePart") then
			local rel = O:ToObjectSpace(w.CFrame)
			local normalL, width
			if nm == "Back" then normalL = Vector3.new(0, 0, 1); width = w.Size.X
			else normalL = Vector3.new(rel.Position.X > 0 and 1 or -1, 0, 0); width = w.Size.Z end
			local nW = O:VectorToWorldSpace(normalL)
			local thick = (nm == "Back") and w.Size.Z or w.Size.X
			local H = w.Size.Y
			local faceC = w.Position + nW * (thick / 2)
			-- face frame: X across the face, Y up, -Z out of the wall (so "Front" faces outward)
			local F = CFrame.lookAt(faceC, faceC + nW)
			local bottom = -H / 2
			if not blocked(model, faceC, nW) then
				local wallCol = w.Color
				-- floor joint bands
				for _, fy in ipairs(floors) do
					local y = bottom + fy
					if y < H / 2 - 0.5 then
						P(folder, "JointBand", Vector3.new(width - 0.3, 0.3, 0.1), F * CFrame.new(0, y, -0.05), wallCol:Lerp(Color3.new(), 0.18), Enum.Material.Concrete)
						n += 1
					end
				end
				-- small windows between bands (stair / toilet windows on the side walls)
				local winX = (rng:NextNumber() < 0.5 and -1 or 1) * (width / 2 - 3.2)
				for i = 1, #floors - 1 do
					local y0, y1 = bottom + floors[i], bottom + floors[i + 1]
					if y1 - y0 > 5 and rng:NextNumber() < 0.7 then
						local cy = (y0 + y1) / 2 + 0.4
						local wf = F * CFrame.new(winX, cy, 0)
						P(folder, "SWinFrame", Vector3.new(2.4, 2.8, 0.16), wf * CFrame.new(0, 0, -0.08), Color3.fromRGB(150, 150, 146), Enum.Material.Metal)
						local lit = rng:NextNumber() < 0.35
						local g = P(folder, "SWinGlass", Vector3.new(2.0, 2.4, 0.06), wf * CFrame.new(0, 0, -0.17), lit and Color3.fromRGB(255, 226, 170) or Color3.fromRGB(70, 84, 96), lit and Enum.Material.SmoothPlastic or Enum.Material.Glass)
						if lit then CS:AddTag(g, "HollowNeon") end
						P(folder, "SWinMull", Vector3.new(0.08, 2.4, 0.08), wf * CFrame.new(0, 0, -0.22), Color3.fromRGB(150, 150, 146), Enum.Material.Metal)
						P(folder, "SWinGrille", Vector3.new(2.2, 0.08, 0.08), wf * CFrame.new(0, 0.5, -0.3), Color3.fromRGB(90, 92, 96), Enum.Material.Metal)
						P(folder, "SWinGrille", Vector3.new(2.2, 0.08, 0.08), wf * CFrame.new(0, -0.5, -0.3), Color3.fromRGB(90, 92, 96), Enum.Material.Metal)
						P(folder, "SWinSill", Vector3.new(2.8, 0.14, 0.4), wf * CFrame.new(0, -1.47, -0.2), Color3.fromRGB(160, 158, 150), Enum.Material.Concrete)
						P(folder, "SWinStreak", Vector3.new(0.5, rng:NextNumber(1.5, 3.5), 0.02), wf * CFrame.new(rng:NextNumber(-0.6, 0.6), -3, -0.015), Color3.fromRGB(50, 46, 40), nil, { Transparency = 0.7 })
						n += 7
					end
				end
				-- downpipe with clamps and a shoe at the bottom
				local px = -winX * 0.9
				local pipe = P(folder, "DownPipe", Vector3.new(H - 0.6, 0.45, 0.45), F * CFrame.new(px, 0, -0.45) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(176, 174, 166), Enum.Material.SmoothPlastic)
				pipe.Shape = Enum.PartType.Cylinder
				for y = bottom + 3, H / 2 - 2, 6 do
					P(folder, "PipeClamp", Vector3.new(0.7, 0.18, 0.5), F * CFrame.new(px, y, -0.27), Color3.fromRGB(110, 110, 106), Enum.Material.Metal)
					n += 1
				end
				P(folder, "PipeShoe", Vector3.new(0.5, 0.4, 0.9), F * CFrame.new(px, bottom + 0.2, -0.75), Color3.fromRGB(150, 150, 144), Enum.Material.SmoothPlastic)
				-- wall AC units on some floors (kit 2 mesh)
				if kit and kit:FindFirstChild("WallAC") then
					for i = 2, #floors - 1 do
						if rng:NextNumber() < 0.3 then
							local ac = kit.WallAC:Clone()
							local y = bottom + floors[i] + 1.2
							ac:PivotTo(F * CFrame.new(winX * -0.35, y, -0.6) * CFrame.Angles(0, math.pi, 0))
							ac.Parent = folder
							n += 5
						end
					end
				end
				-- rain streaks from the top edge
				for k = 1, 4 do
					local len = rng:NextNumber(4, 12)
					P(folder, "Streak", Vector3.new(rng:NextNumber(0.3, 0.9), len, 0.02), F * CFrame.new(rng:NextNumber(-width / 2 + 1, width / 2 - 1), H / 2 - len / 2 - 0.3, -0.012), Color3.fromRGB(50, 46, 42), nil, { Transparency = rng:NextNumber(0.65, 0.82) })
					n += 1
				end
			end
		end
	end
	return n
end

return T
