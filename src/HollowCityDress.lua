-- HollowCityDress: swaps blocky placeholder parts in Workspace.HollowCity for the
-- Blender prop kit in ServerStorage.HollowKit. Safe to run more than once: dressed
-- buildings are tagged with the "Dressed" attribute and skipped.
-- Kit convention: each prop is a Model whose pivot is at its bottom centre with
-- LookVector pointing out of its front, at its authored size.
local D = {}
local KIT = game.ServerStorage:WaitForChild("HollowKit")
local NEON = Enum.Material.Neon

local function kitSize(name)
	local m = KIT[name]
	return m:GetAttribute("NativeSize")
end

-- clone a kit prop and stretch it (per axis, in prop space) to `size`, pivot placed at `cf`
function D.place(name, cf, size, parent)
	local src = KIT[name]
	local n = src:GetAttribute("NativeSize")
	local m = src:Clone()
	local pivot = m:GetPivot()
	local s = size and Vector3.new(size.X / n.X, size.Y / n.Y, size.Z / n.Z) or Vector3.one
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") then
			local rel = pivot:ToObjectSpace(p.CFrame)
			local pos = rel.Position * s
			-- scale part size along whichever prop axis each part axis lines up with
			local r = rel - rel.Position
			local function axisScale(v)
				local a = Vector3.new(math.abs(v.X), math.abs(v.Y), math.abs(v.Z))
				return a.X * s.X + a.Y * s.Y + a.Z * s.Z
			end
			p.Size = p.Size * Vector3.new(axisScale(r.RightVector), axisScale(r.UpVector), axisScale(-r.LookVector))
			p.CFrame = cf * (CFrame.new(pos) * r)
			p.Anchored = true
		end
	end
	m.WorldPivot = cf
	m.Parent = parent
	return m
end

local function role(m, r)
	local out = {}
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") and string.find(p.Name, "__" .. r, 1, true) then table.insert(out, p) end
	end
	return out
end
D.role = role

local function hide(p)
	p.Transparency = 1
	p.CanCollide = false; p.CanQuery = false; p.CanTouch = false; p.CastShadow = false
end

local function near(a, b, eps) return math.abs(a - b) < (eps or 0.05) end

-- dress one generated building model
function D.building(m)
	if m:GetAttribute("Dressed") then return end
	local body = m:FindFirstChild("Body")
	if not body then return end
	local w, h, d = body.Size.X, body.Size.Y, body.Size.Z
	local base = body.CFrame * CFrame.new(0, -h / 2, 0)
	local fz = -d / 2
	for _, p in ipairs(m:GetChildren()) do
		if p:IsA("BasePart") and p ~= body then
			local rel = base:ToObjectSpace(p.CFrame)
			local lp = rel.Position
			local sz = p.Size
			local straight = math.abs(rel.LookVector.Z) > 0.99 or math.abs(rel.LookVector.X) > 0.99
			-- front window band -> window frame storey
			if straight and near(sz.Z, 0.3) and near(lp.Z, fz - 0.1) and sz.X > 4 and sz.Y > 4 and sz.Y < 7 then
				D.place("FloorFrame", base * CFrame.new(lp.X, lp.Y - sz.Y / 2, fz - 0.05), Vector3.new(sz.X + 0.4, sz.Y, 0.5), m)
			-- mullions are replaced by the frames
			elseif straight and near(sz.X, 0.5) and near(sz.Z, 0.5) and near(lp.Z, fz - 0.3) then
				p:Destroy()
			-- balcony slab + rail -> balcony
			elseif straight and near(sz.Y, 0.6) and near(sz.Z, 3.5) then
				D.place("Balcony", base * CFrame.new(lp.X, lp.Y - 0.3, fz), Vector3.new(sz.X, kitSize("Balcony").Y, 3.6), m)
				p:Destroy()
			elseif straight and near(sz.Y, 3.4) and near(sz.Z, 0.3) and near(lp.Z, fz - 3.4) then
				p:Destroy()
			-- rooftop AC boxes -> rooftop unit / AC unit
			elseif near(sz.X, 3) and near(sz.Y, 2.2) and near(sz.Z, 2.6) then
				local name = (math.random() < 0.5) and "RoofUnit" or "ACUnit"
				local ks = kitSize(name)
				D.place(name, base * CFrame.new(lp.X, lp.Y - sz.Y / 2, lp.Z) * CFrame.Angles(0, math.rad(90 * math.random(0, 3)), 0), (name == "RoofUnit") and ks * 0.6 or ks, m)
				p:Destroy()
			-- water tank cylinder (+ its base box) -> water tank
			elseif p:IsA("Part") and p.Shape == Enum.PartType.Cylinder and near(sz.X, 5) and near(sz.Y, 5) then
				D.place("WaterTank", base * CFrame.new(lp.X, lp.Y - 5, lp.Z), nil, m)
				p:Destroy()
			elseif near(sz.X, 4) and near(sz.Y, 2.5) and near(sz.Z, 4) then
				p:Destroy()
			-- vertical blade sign -> framed blade sign, keep its text
			elseif straight and near(sz.X, 1.2) and near(sz.Z, 4.6) and sz.Y > 10 then
				local s = D.place("BladeSign", base * CFrame.new(lp.X, lp.Y - sz.Y / 2, fz), Vector3.new(1.3, sz.Y, 4.7), m)
				local face = role(s, "Face")[1]
				face.Color = p.Color
				for _, g in ipairs(p:GetChildren()) do if g:IsA("SurfaceGui") then g.Parent = face end end
				p:Destroy()
			elseif straight and near(sz.X, 1.5) and near(sz.Z, 0.4) and p.Material == NEON and sz.Y > 10 then
				-- neon edge strip stays: it reads as the sign's lit outer edge
				p.Size = Vector3.new(1.0, sz.Y - 0.6, 0.25)
			end
		end
	end
	-- shopfront: replace the dark header bar + sign with the kit fascia (keeps the sign text)
	local header, sign
	for _, p in ipairs(m:GetChildren()) do
		if p:IsA("BasePart") then
			local lp = base:ToObjectSpace(p.CFrame).Position
			if near(p.Size.Y, 2.6) and near(p.Size.Z, 0.8) and near(lp.Z, fz - 0.3) then header = p end
			if near(p.Size.Y, 2.0) and near(p.Size.Z, 0.3) and near(lp.Z, fz - 0.8) then sign = p end
		end
	end
	if header then
		local gf = base:ToObjectSpace(header.CFrame).Position.Y + 2.3
		local sf = D.place("Shopfront", base * CFrame.new(0, 0, fz), Vector3.new(w, gf, kitSize("Shopfront").Z), m)
		local face = role(sf, "FasciaFace")[1]
		if sign then
			face.Color = sign.Color
			for _, g in ipairs(sign:GetChildren()) do if g:IsA("SurfaceGui") then g.Parent = face end end
			sign:Destroy()
		else
			face.Color = Color3.fromRGB(30, 30, 34)
		end
		header:Destroy()
	end
	m:SetAttribute("Dressed", true)
end

-- yokocho lantern cylinders -> paper lanterns
function D.lanterns(root)
	for _, p in ipairs(root:GetDescendants()) do
		if p:IsA("Part") and p.Shape == Enum.PartType.Cylinder and p.Material == NEON and near(p.Size.X, 1.7) then
			local l = D.place("Lantern", CFrame.new(p.Position - Vector3.new(0, 1.0, 0)), Vector3.new(1.5, 2.1, 1.5), p.Parent)
			for _, q in ipairs(role(l, "Paper")) do q.Material = NEON; q.Color = Color3.fromRGB(190, 40, 26) end
			local light = p:FindFirstChildWhichIsA("Light")
			if light then light.Parent = role(l, "Paper")[1] end
			p:Destroy()
		end
	end
end

-- street furniture
function D.street(root)
	for _, m in ipairs(root:GetDescendants()) do
		if m:IsA("Model") and not m:GetAttribute("Dressed") then
			if m.Name == "VendingMachine" and m.Parent then
				local body
				for _, p in ipairs(m:GetChildren()) do if p:IsA("BasePart") and near(p.Size.Y, 7) then body = p end end
				if body then
					local cf = body.CFrame * CFrame.new(0, -3.5, 0)
					local v = D.place("VendingMachine", cf, nil, m)
					for _, q in ipairs(role(v, "Body")) do q.Color = body.Color end
					for _, q in ipairs(role(v, "Display")) do q.Material = NEON; q.Color = Color3.fromRGB(190, 205, 225) end
					local light = m:FindFirstChildWhichIsA("PointLight", true)
					if light then light.Parent = role(v, "Display")[1] end
					for _, p in ipairs(m:GetChildren()) do if p:IsA("BasePart") then p:Destroy() end end
					m:SetAttribute("Dressed", true)
				end
			elseif m.Name == "StreetLight" then
				local pole, lamp
				for _, p in ipairs(m:GetChildren()) do
					if p:IsA("Part") and p.Shape == Enum.PartType.Cylinder then pole = p end
					if p:IsA("BasePart") and p.Material == NEON then lamp = p end
				end
				if pole and lamp then
					local foot = pole.Position - Vector3.new(0, 9.5, 0)
					local dir = (lamp.Position - pole.Position) * Vector3.new(1, 0, 1)
					dir = dir.Unit
					local s = D.place("StreetLight", CFrame.lookAt(foot, foot + dir), nil, m)
					for _, q in ipairs(role(s, "Lamp")) do q.Material = NEON; q.Color = lamp.Color end
					local light = lamp:FindFirstChildWhichIsA("Light")
					if light then light.Parent = role(s, "Lamp")[1] end
					for _, p in ipairs(m:GetChildren()) do if p:IsA("BasePart") then p:Destroy() end end
					m:SetAttribute("Dressed", true)
				end
			elseif m.Name == "UtilityPole" then
				local pole
				for _, p in ipairs(m:GetChildren()) do
					if p:IsA("BasePart") and p.Name ~= "PoleLamp" then
						if p:IsA("Part") and p.Shape == Enum.PartType.Cylinder and p.Size.X > 20 then pole = p end
						hide(p) -- keep parts (the wires hang from their attachments) but hide them
					end
				end
				if pole then
					local foot = pole.Position - Vector3.new(0, 13, 0)
					local lampPart = m:FindFirstChild("PoleLamp")
					local face = lampPart and ((lampPart.Position - pole.Position) * Vector3.new(1, 0, 1)).Unit or Vector3.new(0, 0, 1)
					local k = D.place("UtilityPole", CFrame.lookAt(foot, foot + face), nil, m)
					for _, q in ipairs(role(k, "Lamp")) do q.Material = NEON; q.Color = Color3.fromRGB(215, 228, 255) end
					if lampPart then
						local light = lampPart:FindFirstChildWhichIsA("Light")
						if light then light.Parent = role(k, "Lamp")[1] end
						hide(lampPart)
					end
					m:SetAttribute("Dressed", true)
				end
			end
		end
	end
end

function D.run(only)
	local root = workspace.HollowCity
	local n = 0
	local targets = only and { root.Districts:FindFirstChild(only) } or root.Districts:GetChildren()
	for _, f in ipairs(targets) do
		for _, m in ipairs(f:GetDescendants()) do
			if m:IsA("Model") and m:FindFirstChild("Body") then
				D.building(m)
				n += 1
				if n % 10 == 0 then task.wait() end
			end
		end
		D.lanterns(f)
		task.wait()
	end
	if not only then D.street(root) end
	return n
end

return D
