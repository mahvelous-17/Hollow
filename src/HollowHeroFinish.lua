-- Finishing pass for hero buildings, from the Cyberpunk research notes 07, 12 and 14 (S255):
--   * grime: a dirt band at the base of exposed side and back walls (splash-back and street dirt)
--   * rooftop aircraft-warning lights on tall buildings, so the roofline reads at night
--   * tags every self-lit sign (SurfaceGui with LightInfluence 0) and every light, for the
--     day/night client script (signs dim and lights switch off in daylight)
local CS = game:GetService("CollectionService")
local F = {}

local function deco(p)
	p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false; p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
end

function F.apply(model, O)
	O = O or model:GetPivot()
	-- 1. base grime on the outside faces of side and back walls
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") and (p.Name == "SideL" or p.Name == "SideR" or p.Name == "Back") then
			local rel = O:ToObjectSpace(p.CFrame)
			local s = p.Size
			for k, band in ipairs({ { 3.2, 0.5 }, { 6.5, 0.82 } }) do
				local h, tr = band[1], band[2]
				local g = Instance.new("Part")
				g.Name = "Grime"
				if p.Name == "Back" then
					g.Size = Vector3.new(s.X, h, 0.02)
					g.CFrame = O * CFrame.new(rel.X, rel.Y - s.Y / 2 + h / 2, rel.Z + s.Z / 2 + 0.012 * k)
				else
					local sgn = (rel.X > 0) and 1 or -1
					g.Size = Vector3.new(0.02, h, s.Z)
					g.CFrame = O * CFrame.new(rel.X + sgn * (s.X / 2 + 0.012 * k), rel.Y - s.Y / 2 + h / 2, rel.Z)
				end
				g.Color = Color3.fromRGB(38, 34, 30); g.Material = Enum.Material.SmoothPlastic; g.Transparency = tr
				deco(g); g.Parent = model
			end
		end
	end
	-- 2. aircraft-warning lights on tall buildings (blinking handled by the client script)
	local bcf, size = model:GetBoundingBox()
	if size.Y > 60 then
		for _, c in ipairs({ { -1, -1 }, { 1, 1 } }) do
			local b = Instance.new("Part")
			b.Name = "AviationLight"; b.Shape = Enum.PartType.Ball; b.Size = Vector3.new(0.6, 0.6, 0.6)
			b.CFrame = bcf * CFrame.new(c[1] * (size.X / 2 - 1), size.Y / 2 + 0.3, c[2] * (size.Z / 2 - 1))
			b.Color = Color3.fromRGB(255, 30, 20); b.Material = Enum.Material.Neon
			deco(b); b.Parent = model
			local l = Instance.new("PointLight"); l.Color = Color3.fromRGB(255, 40, 30); l.Range = 6; l.Brightness = 1.5; l.Parent = b
			CS:AddTag(b, "HollowBlink")
		end
	end
	-- 3. tags for the day/night script
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("SurfaceGui") and d.LightInfluence == 0 then CS:AddTag(d, "HollowSign") end
		if d:IsA("Light") and not (d.Parent and CS:HasTag(d.Parent, "HollowBlink")) then CS:AddTag(d, "HollowNightLight") end
	end
	model:SetAttribute("Finished", true)
	return model
end

-- lines of light (S256 pattern 5): thin neon strips on rooflines, fascia/canopy edges, window sills
-- and one tower corner, 1-2 colours per building. Strips are tagged HollowNeon so the day script
-- can turn them into plain coloured tubes in daylight.
function F.edges(model, O, cols)
	O = O or model:GetPivot()
	cols = cols or { Color3.fromRGB(90, 220, 255), Color3.fromRGB(255, 90, 170) }
	local function strip(cf, size, col, lightDown)
		local p = Instance.new("Part")
		p.Name = "NeonEdge"; p.Size = size; p.CFrame = cf; p.Color = col; p.Material = Enum.Material.Neon
		deco(p); p.Parent = model
		CS:AddTag(p, "HollowNeon")
		if lightDown then
			local s = Instance.new("SurfaceLight"); s.Face = Enum.NormalId.Bottom; s.Range = 8; s.Angle = 110
			s.Brightness = 1.2; s.Color = col; s.Parent = p
			CS:AddTag(s, "HollowNightLight")
		end
		return p
	end
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") then
			local n, s = p.Name, p.Size
			local rel = O:ToObjectSpace(p.CFrame)
			if (n == "Coping" or n == "ParapetF") and rel.Z < 3 and s.X > 6 then
				strip(p.CFrame * CFrame.new(0, s.Y / 2 + 0.08, -s.Z / 2 + 0.08), Vector3.new(s.X, 0.16, 0.16), cols[1])
			elseif n == "Fascia" then
				strip(p.CFrame * CFrame.new(0, -s.Y / 2 - 0.1, -s.Z / 2 + 0.1), Vector3.new(s.X, 0.14, 0.14), cols[2], true)
			elseif n == "Canopy" then
				strip(p.CFrame * CFrame.new(0, -s.Y / 2 + 0.05, -s.Z / 2 + 0.08), Vector3.new(s.X, 0.14, 0.14), cols[1], true)
			elseif n == "WSill" then
				strip(p.CFrame * CFrame.new(0, -s.Y / 2 - 0.05, -s.Z / 2 + 0.05), Vector3.new(s.X, 0.12, 0.12), cols[2])
			end
		end
	end
	-- one vertical corner line on the front-left corner of tall narrow buildings
	local bcf, size = model:GetBoundingBox()
	if size.Y > 50 and model:GetAttribute("CornerLine") ~= false then
		local front = O * CFrame.new(0, 0, 0)
		local hx = 0
		for _, p in ipairs(model:GetChildren()) do
			if p.Name == "SideL" then hx = math.abs(O:ToObjectSpace(p.CFrame).X) + p.Size.X / 2 end
		end
		if hx > 0 then
			strip(front * CFrame.new(-hx - 0.05, size.Y * 0.5 + 6, -0.05), Vector3.new(0.14, size.Y - 14, 0.14), cols[1])
		end
	end
	return model
end

-- finished rooftops (S256 pattern 9): ghouls run across roofs, so every roof gets a small kit
-- (hatch, vent stacks, a condenser, a dish, a steam vent) placed on the RoofSlab's free front half.
function F.roof(model, O)
	O = O or model:GetPivot()
	local slab
	for _, p in ipairs(model:GetChildren()) do
		if p.Name == "RoofSlab" and (not slab or p.Position.Y > slab.Position.Y) then slab = p end
	end
	if not slab or model:FindFirstChild("RoofKit") then return model end
	local kit = Instance.new("Model"); kit.Name = "RoofKit"; kit.Parent = model
	local top = slab.CFrame * CFrame.new(0, slab.Size.Y / 2, 0)
	local hx, hz = slab.Size.X / 2 - 1.6, slab.Size.Z / 2 - 1.6
	local function box(name, size, cf, col, mat, shape)
		local p = Instance.new("Part")
		p.Name = name; p.Size = size; p.CFrame = cf; p.Color = col; p.Material = mat or Enum.Material.Metal
		if shape then p.Shape = shape end
		p.Anchored = true; p.CanCollide = size.Magnitude > 2; p.CanTouch = false
		p.CastShadow = size.Magnitude > 2; p.Parent = kit
		return p
	end
	local front = -1 -- local -Z faces the street; the tank usually sits at the back
	local GREY = Color3.fromRGB(150, 152, 150)
	-- hatch
	box("Hatch", Vector3.new(2.6, 0.9, 2.6), top * CFrame.new(-hx + 1.6, 0.45, front * (hz - 3)), Color3.fromRGB(110, 112, 108))
	box("HatchLid", Vector3.new(2.8, 0.15, 2.8), top * CFrame.new(-hx + 1.6, 0.98, front * (hz - 3)), Color3.fromRGB(80, 84, 82))
	-- two vent stacks with caps
	for k, dx in ipairs({ hx - 1, hx - 3.2 }) do
		box("VentStack", Vector3.new(2.2 + k * 0.4, 0.6, 0.6), top * CFrame.new(dx, 1.1 + k * 0.2, 0) * CFrame.Angles(0, 0, math.pi / 2), GREY, nil, Enum.PartType.Cylinder)
		local cap = box("VentCap", Vector3.new(0.25, 1, 1), top * CFrame.new(dx, 2.4 + k * 0.4, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(90, 92, 94), nil, Enum.PartType.Cylinder)
		if k == 1 then
			local a = Instance.new("Attachment"); a.Position = Vector3.new(0, 0.5, 0)
			a.Parent = cap
			local e = Instance.new("ParticleEmitter")
			e.Texture = "rbxasset://textures/particles/smoke_main.dds"; e.Rate = 2; e.Lifetime = NumberRange.new(4, 6)
			e.Speed = NumberRange.new(1.5, 2.5); e.SpreadAngle = Vector2.new(10, 10)
			e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 5) })
			e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.75), NumberSequenceKeypoint.new(1, 1) })
			e.Color = ColorSequence.new(Color3.fromRGB(200, 204, 210)); e.LightEmission = 0.1; e.Parent = a
		end
	end
	-- condenser on rails
	local cpos = top * CFrame.new(0, 0, front * (hz - 2.4))
	box("CondRail", Vector3.new(3.4, 0.3, 0.3), cpos * CFrame.new(0, 0.15, -0.8), Color3.fromRGB(70, 72, 74))
	box("CondRail", Vector3.new(3.4, 0.3, 0.3), cpos * CFrame.new(0, 0.15, 0.8), Color3.fromRGB(70, 72, 74))
	box("Condenser", Vector3.new(3, 2.2, 2), cpos * CFrame.new(0, 1.4, 0), Color3.fromRGB(214, 214, 206))
	box("CondFan", Vector3.new(0.1, 1.5, 1.5), cpos * CFrame.new(0, 2.55, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(40, 40, 42), nil, Enum.PartType.Cylinder)
	-- dish on a short mast
	local dpos = top * CFrame.new(-hx + 1.2, 0, 0)
	box("DishMast", Vector3.new(0.2, 2.4, 0.2), dpos * CFrame.new(0, 1.2, 0), Color3.fromRGB(80, 80, 80))
	box("Dish", Vector3.new(0.2, 1.6, 1.6), dpos * CFrame.new(0, 2.4, -0.3) * CFrame.Angles(math.rad(-30), math.rad(90), 0) * CFrame.Angles(0, 0, 0), Color3.fromRGB(226, 226, 222), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	return model
end

return F
