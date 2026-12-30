--!strict
-- Local-only experiment. B cycles stock, a mixed pair, and a mirrored v3 pair.
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Preview = {}
local player = Players.LocalPlayer
local attribute = "HollowV3Mode"
type Side = "R" | "L"
local restOrigin = Vector3.new(0.0008359, 1.8681139, -0.1510415)
-- Sampled from the saved v2 guide that was used to build v3, in GLB axes.
local guide = {
	Vector3.new(-0.054229, -0.050034, 0.014776),
	Vector3.new(0.135804, 0.125516, -0.037075),
	Vector3.new(0.324396, 0.304467, -0.089487),
	Vector3.new(0.501, 0.48286, -0.142871),
	Vector3.new(0.655988, 0.660459, -0.198029),
	Vector3.new(0.782493, 0.837551, -0.253237),
	Vector3.new(0.878107, 1.012828, -0.307364),
	Vector3.new(0.946125, 1.185805, -0.35847),
	Vector3.new(0.987269, 1.361198, -0.405291),
	Vector3.new(0.992523, 1.542687, -0.449906),
	Vector3.new(0.954558, 1.721808, -0.493354),
	Vector3.new(0.854968, 1.880187, -0.548099),
	Vector3.new(0.726997, 2.060409, -0.598164),
	Vector3.new(0.589157, 2.247755, -0.63237),
	Vector3.new(0.421239, 2.412608, -0.667399),
	Vector3.new(0.200721, 2.559408, -0.713315),
	Vector3.new(-0.003381, 2.749164, -0.72445),
	Vector3.new(-0.209181, 2.924005, -0.728698),
	Vector3.new(-0.428443, 3.071748, -0.738726),
	Vector3.new(-0.663973, 3.226703, -0.739208),
	Vector3.new(-0.860056, 3.402642, -0.705684),
	Vector3.new(-1.030546, 3.561197, -0.665273),
	Vector3.new(-1.196327, 3.703654, -0.630845),
	Vector3.new(-1.338805, 3.857076, -0.571276),
	Vector3.new(-1.427333, 4.001587, -0.489028),
	Vector3.new(-1.481978, 4.128733, -0.408056),
	Vector3.new(-1.515675, 4.273743, -0.332362),
	Vector3.new(-1.491863, 4.401773, -0.219499),
	Vector3.new(-1.426092, 4.507713, -0.100936),
	Vector3.new(-1.321334, 4.594553, 0.023445),
	Vector3.new(-1.179879, 4.658682, 0.152542),
	Vector3.new(-1.005451, 4.694993, 0.284022),
	Vector3.new(-0.802767, 4.697356, 0.415295),
	Vector3.new(-0.577429, 4.65865, 0.543604),
	Vector3.new(-0.335766, 4.570586, 0.666203),
	Vector3.new(-0.084607, 4.423508, 0.780389),
}

type Frame = { center: Vector3, tangent: Vector3, normal: Vector3, distance: number }
type Binding = { id: number, station: number, offset: Vector3 }
type State = { mesh: EditableMesh?, part: MeshPart?, bindings: { Binding }?, visible: boolean }
local states: { [Model]: { [Side]: State } } = {}
local frames: { Frame } = {}
local length = 0
local normal = Vector3.zAxis
for i, point in guide do
	local before = guide[math.max(i - 1, 1)]
	local after = guide[math.min(i + 1, #guide)]
	local tangent = (after - before).Unit
	normal = (normal - tangent * normal:Dot(tangent)).Unit
	if i > 1 then
		length += (point - before).Magnitude
	end
	frames[i] = { center = point - restOrigin, tangent = tangent, normal = normal, distance = length }
end

UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.K then -- B devours
		local mode = player:GetAttribute(attribute) or 0
		player:SetAttribute(attribute, (mode + 1) % 3)
	end
end)

function Preview.isEnabled(model: Model, side: Side): boolean
	local mode = player:GetAttribute(attribute)
	return model == player.Character and (mode == 2 or (mode == 1 and side == "R"))
end

local function bind(mesh: EditableMesh): ({ Binding }, number, number)
	local ids = mesh:GetVertices()
	local faces = mesh:GetFaces()
	local neighbors: { [number]: { [number]: boolean } } = {}
	local stations: { [number]: number } = {}
	for index, id in ids do
		neighbors[id] = {}
		local p = mesh:GetPosition(id)
		local best = math.huge
		for j = 1, #frames - 1 do
			local a, b = frames[j], frames[j + 1]
			local delta = b.center - a.center
			local alpha = math.clamp((p - a.center):Dot(delta) / delta:Dot(delta), 0, 1)
			local difference = p - (a.center + delta * alpha)
			local distance = difference:Dot(difference)
			if distance < best then
				best = distance
				stations[id] = (a.distance + (b.distance - a.distance) * alpha) / length
			end
		end
		if index % 256 == 0 then
			task.wait()
		end
	end
	local triangles: { { number } } = {}
	for i, face in faces do
		local vertices = mesh:GetFaceVertices(face)
		triangles[i] = vertices
		local a, b, c = vertices[1], vertices[2], vertices[3]
		neighbors[a][b], neighbors[b][a] = true, true
		neighbors[b][c], neighbors[c][b] = true, true
		neighbors[c][a], neighbors[a][c] = true, true
	end
	-- The tight hook gives some adjacent vertices two plausible guide segments.
	-- Smooth their station values along mesh edges before encoding rest offsets.
	local nextStations: { [number]: number } = {}
	for pass = 1, 18 do
		for _, id in ids do
			local station = stations[id]
			local sum, count = station * 2, 2
			local largestJump = 0
			for neighbor in neighbors[id] do
				local other = stations[neighbor]
				sum += other
				count += 1
				largestJump = math.max(largestJump, math.abs(station - other))
			end
			nextStations[id] = if largestJump > 0.045 then sum / count else station
		end
		stations, nextStations = nextStations, stations
		if pass % 6 == 0 then
			task.wait()
		end
	end

	local bindings: { Binding } = {}
	local maxError, maxFaceSpan = 0, 0
	for index, id in ids do
		local station = stations[id]
		local distance = station * length
		local j = 1
		while j < #frames - 1 and distance > frames[j + 1].distance do
			j += 1
		end
		local a, b = frames[j], frames[j + 1]
		local alpha = (distance - a.distance) / (b.distance - a.distance)
		local tangent = a.tangent:Lerp(b.tangent, alpha).Unit
		local n = a.normal:Lerp(b.normal, alpha)
		n = (n - tangent * n:Dot(tangent)).Unit
		local binormal = tangent:Cross(n)
		local center = a.center:Lerp(b.center, alpha)
		local p = mesh:GetPosition(id)
		local difference = p - center
		local offset = Vector3.new(difference:Dot(n), difference:Dot(binormal), difference:Dot(tangent))
		bindings[index] = { id = id, station = station, offset = offset }
		maxError = math.max(maxError, (center + n * offset.X + binormal * offset.Y + tangent * offset.Z - p).Magnitude)
	end
	for _, vertices in triangles do
		local a, b, c = stations[vertices[1]], stations[vertices[2]], stations[vertices[3]]
		maxFaceSpan = math.max(maxFaceSpan, math.max(a, b, c) - math.min(a, b, c))
	end
	return bindings, maxError, maxFaceSpan
end

local function reverseWinding(mesh: EditableMesh): number
	local faces = mesh:GetFaces()
	for index, face in faces do
		local vertices = mesh:GetFaceVertices(face)
		local colors = mesh:GetFaceColors(face)
		local normals = mesh:GetFaceNormals(face)
		local uvs = mesh:GetFaceUVs(face)
		mesh:SetFaceVertices(face, { vertices[1], vertices[3], vertices[2] })
		mesh:SetFaceColors(face, { colors[1], colors[3], colors[2] })
		mesh:SetFaceNormals(face, { normals[1], normals[3], normals[2] })
		if #uvs == 3 then
			mesh:SetFaceUVs(face, { uvs[1], uvs[3], uvs[2] })
		end
		if index % 512 == 0 then
			task.wait()
		end
	end
	return #faces
end

local function prepare(folder: Model, side: Side): State
	local state: State = { visible = false }
	local pair = states[folder]
	if not pair then
		pair = {}
		states[folder] = pair
	end
	pair[side] = state
	folder.Destroying:Once(function()
		local mesh = state.mesh
		pair[side] = nil
		states[folder] = nil
		if mesh then
			mesh:Destroy()
		end
	end)
	folder:SetAttribute("HollowV3Status" .. side, "Binding")
	task.spawn(function()
		local ok, failure = pcall(function()
			local template = game:GetService("ReplicatedStorage"):FindFirstChild("HollowTendrilV3Source")
			assert(template and template:IsA("MeshPart"), "Imported v3 MeshPart unavailable")
			local mesh = AssetService:CreateEditableMeshAsync(template.MeshContent, { FixedSize = side == "R" })
			assert(mesh, "EditableMesh budget unavailable")
			if pair[side] ~= state then
				mesh:Destroy()
				return
			end
			state.mesh = mesh
			assert(#mesh:GetVertices() == 3778 and #mesh:GetFaces() == 7560, "Unexpected v3 mesh")
			local bindings, errorSize, maxFaceSpan = bind(mesh)
			assert(errorSize < 0.0001 and maxFaceSpan < 0.15, string.format("Rest binding error %.6f, face span %.3f", errorSize, maxFaceSpan))
			-- Relight the very dark baked pigment while keeping the existing color assignments.
			local colors = mesh:GetColors()
			assert(#colors > 0, "Imported vertex colors unavailable")
			for _, id in colors do
				local c = mesh:GetColor(id)
				mesh:SetColor(id, Color3.new(math.min(1, c.R * 2.4 + 0.035), math.min(1, c.G * 1.8 + 0.008), math.min(1, c.B * 2 + 0.012)))
			end
			if side == "L" then
				folder:SetAttribute("HollowV3MirroredFaces", reverseWinding(mesh))
			end
			for _, id in mesh:GetNormals() do
				mesh:ResetNormal(id)
			end
			local part = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
			})
			if pair[side] ~= state then
				part:Destroy()
				return
			end
			part.Name = "TendrilV3Preview" .. side
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Massless = true
			part.Color = Color3.new(1, 1, 1)
			part.Material = Enum.Material.Sandstone
			part.Transparency = 1
			part.Parent = folder
			state.part = part
			state.bindings = bindings
			folder:SetAttribute("HollowV3RestError" .. side, errorSize)
			folder:SetAttribute("HollowV3MaxFaceSpan" .. side, maxFaceSpan)
			folder:SetAttribute("HollowV3Status" .. side, "Ready")
		end)
		if not ok and pair[side] == state then
			local mesh = state.mesh
			state.mesh = nil
			if mesh then
				mesh:Destroy()
			end
			folder:SetAttribute("HollowV3Status" .. side, tostring(failure))
			warn("[Hollow v3 preview]", failure)
		end
	end)
	return state
end

function Preview.update(folder: Model, side: Side, enabled: boolean, centers: { Vector3 }, normals: { Vector3 },
	tangents: { Vector3 }, anchor: Vector3, grow: number, stockFlesh: MeshPart?, stockClaw: MeshPart?,
	segments: { BasePart }?)
	local pair = states[folder]
	local state = pair and pair[side]
	if enabled and not state then
		state = prepare(folder, side)
	end
	if not state then
		return
	end
	local mesh, part, bindings = state.mesh, state.part, state.bindings
	local visible = enabled and mesh ~= nil and part ~= nil and bindings ~= nil
	if visible and mesh and part and bindings then
		local scale = 0.72 * grow
		-- A reflection reverses the handedness of the live tangent frame.
		local mirror = if side == "L" then -1 else 1
		for _, binding in bindings do
			local sample = binding.station * (#centers - 1)
			local i = math.min(math.floor(sample) + 1, #centers - 1)
			local alpha = sample - (i - 1)
			local tangent = tangents[i]:Lerp(tangents[i + 1], alpha).Unit
			local n = normals[i]:Lerp(normals[i + 1], alpha)
			n = (n - tangent * n:Dot(tangent)).Unit
			local b = tangent:Cross(n)
			local o = binding.offset * scale
			mesh:SetPosition(binding.id, centers[i]:Lerp(centers[i + 1], alpha) - anchor + n * o.X + b * (o.Y * mirror) + tangent * o.Z)
		end
		part.CFrame = CFrame.new(anchor)
	end
	if visible ~= state.visible then
		state.visible = visible
		local modifier = if visible then 1 else 0
		if part then
			part.Transparency = if visible then 0 else 1
		end
		if stockFlesh then
			stockFlesh.LocalTransparencyModifier = modifier
		end
		if stockClaw then
			stockClaw.LocalTransparencyModifier = modifier
		end
		if segments then
			for _, segment in segments do
				segment.LocalTransparencyModifier = modifier
			end
		end
	end
end

return Preview
