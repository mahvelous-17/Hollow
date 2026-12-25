-- Marrow visual skin. One continuous fan of adjoining triangles per side.
local Wings = {}
local FX = require(script.Parent.ButterflyFX)
-- Preserve the 29 vein landmarks. Additional contour samples round the
-- shoulder and scallops without smoothing across the ripped notches.
local outline = {
	{.37,-.54},{.69,-.64},{.89,-.37},{1,0},
	{1.14,.91},{1.22,1.98},{1.33,3.48},{1.145,3.19},
	{1.086,3.81},{.969,4.03},{.852,3.63},{.83,4.04},
	{.748,3.85},{.646,3.51},{.534,3.12},{.269,1.84},
	{.458,3.58},{.423,3.94},{.349,4.18},{.282,3.78},
	{.24,4.17},{.141,4.21},{.054,3.93},{-.034,3.58},
	{-.119,3.05},{-.257,3.57},{-.192,2.49},{-.173,1.87},{-.133,1.25}
}
-- Each inserted point lies between the rays of two adjacent landmarks.
local extra = {
	[1]={{.52,-.661}}, [2]={{.792,-.543}}, [3]={{.947,-.212}},
	[4]={{1.078,.402}}, [5]={{1.188,1.43}}, [6]={{1.252,2.73}},
	[8]={{1.16,3.57}}, [9]={{1.041,3.976}}, [12]={{.791,3.994}},
	[13]={{.694,3.79},{.638,3.405}}, [15]={{.424,2.63}},
	[17]={{.452,3.79}}, [18]={{.398,4.09}},
	[21]={{.19,4.24}}, [22]={{.092,4.12}},
	[23]={{.024,3.63},{.006,3.86}}, [24]={{-.083,3.39}},
	[26]={{-.207,2.84}}, [28]={{-.143,1.62}}
}
local order = {}
for i=1,29 do
	table.insert(order,i)
	if extra[i] then
		for _,point in extra[i] do
			table.insert(outline,point)
			table.insert(order,#outline)
		end
	end
end
-- Junctions 61..66 belong to the vein graph, outside the membrane indices.
local function pin(host)
	local a = Instance.new("Attachment")
	a.Name = "VeilPin"
	a.Parent = host
	return a
end

function Wings.build(kit)
	local host = kit.root.part
	local w = {host=host, panels={}, points={}, sign=if kit.side=="R" then 1 else -1}
	for i=1,#order-1 do
		local b = Instance.new("Beam")
		b.Name = "VeilMembrane"
		b.Attachment0 = pin(host)
		b.Attachment1 = pin(host)
		b.Width0 = 0
		b.Segments = 3
		b.FaceCamera = false
		b.LightInfluence = 0.08
		b.LightEmission = 0
		b.Transparency = NumberSequence.new(0.25)
		b.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0,Color3.fromRGB(39,1,9)),
			ColorSequenceKeypoint.new(0.64,Color3.fromRGB(173,4,32)),
			ColorSequenceKeypoint.new(1,Color3.fromRGB(63,0,13))})
		b.Enabled = false
		b.Parent = host
		w.panels[i] = b
	end
	kit.hook.part.LocalTransparencyModifier = 1
	for _, cord in kit.cords do cord.part.LocalTransparencyModifier = 1 end
	FX.build(w, order)
	return w
end

function Wings.sample(w, origin, hinge, cuttingEdge, o)
	w.hinge,w.axis = hinge-origin, cuttingEdge-hinge
	w.origin,w.speed = origin,o.speed
	w.clock,w.strike,w.grow = o.clock,o.striking,o.hookOut
end

function Wings.pose(w,right,up,back)
	if not w.axis then return end
	local axis = w.axis
	local span = axis.Magnitude
	local along = if span > 0.001 then axis.Unit else up
	local chord = along:Cross(back)*w.sign
	if chord.Magnitude < 0.08 then chord = right*w.sign end
	chord = chord.Unit
	-- Collapse only the fast-moving fan. The opposite side stays broad.
	local target = math.clamp(w.strike,0,1)*math.clamp((w.speed-4)/23,0.12,1)
	local fold = w.fold or 0
	local elapsed = math.clamp(w.clock-(w.last or w.clock),0,0.1)
	fold += (target-fold)*(1-math.exp(-elapsed*(if target>fold then 48 else 10)))
	w.last,w.fold = w.clock,fold
	local width = math.min(span/5,1) * math.clamp(w.grow,0,1)
	-- Independent slow wing beats with a brief irregular shiver near extension.
	local t = w.clock * (if w.sign>0 then 1.72 else 1.51) + w.sign*0.94
	local beat = math.sin(t + 0.36*math.sin(t*0.71))
	local shiver = math.max(0,beat)^9 * math.sin(t*14)
	local roll = (0.24 + 0.32*beat + 0.085*shiver)*(1-fold)
	width *= (1+0.04*fold) * (1.04+0.065*beat)
	-- Keep the fan open on thrusts toward the vanishing point. Only the
	-- membrane rolls. Neither the hinge nor the cutting edge is displaced.
	local outward = right*w.sign
	local bias = math.abs(along:Dot(back))^2 * fold
	local spread = chord:Lerp(outward,0.81*bias)
	if spread.Magnitude > 0.1 then chord = spread.Unit end
	local normalAxis = along:Cross(chord)*w.sign
	-- Bow the flexible shoulder during compression. Zero displacement at
	-- the socket and the sampled edge (q=1, h=0).
	local arch = (up*1.61+outward*1.05)*fold*math.min(span/4,1)*math.clamp(w.grow,0,1)
	local points = w.points
	for i,p in outline do
		local q,h = p[1],p[2]
		local swept = q + (math.clamp(q,0.04,1)-q)*fold*.34
		-- Unequal nicks along the two margins. Keep the leading edge fixed.
		if h>2.5 then
			local chip = 1 - (if w.sign<0 then .044 else .028)*math.max(0,math.sin(i*7.73+w.sign*1.9))^4
			swept,h=swept*chip,h*chip
		end
		local angle = roll*(0.68+0.1*h) + 0.08*math.sin(t*2-q*2.8)*(1-fold)
		local fan = chord*math.cos(angle)+normalAxis*math.sin(angle)
		local lift = math.max(0,4*q*(1-q)) * math.clamp(1-h*.44,0,1)
		points[i] = w.hinge + axis*swept + fan*(h*width) + arch*lift
	end
	for i,b in w.panels do
		local a,c = points[order[i]],points[order[i+1]]
		local edge = c-a
		local mid = (a+c)*0.5
		local normal = (mid-w.hinge):Cross(edge)
		local visible = width>0.025 and normal.Magnitude>0.0001
		b.Enabled = visible
		if visible then
			local y = edge.Unit
			local x = y:Cross(normal.Unit)
			b.Attachment0.CFrame = CFrame.fromMatrix(w.hinge,x,y)
			b.Attachment1.CFrame = CFrame.fromMatrix(mid,x,y)
			b.Width1 = edge.Magnitude
		end
	end
	FX.pose(w,width,fold)
end

return Wings