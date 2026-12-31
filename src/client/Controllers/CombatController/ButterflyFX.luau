-- Local to one wing. All positions are in the untranslated root mesh axes.
local FX = {}
-- Shared junctions keep forks seated on the moving fan.
local branches = {
	{0,61,.248,.129},{61,62,.129,.065},{62,7,.066,.009},
	{61,3,.085,.009},{62,4,.108,.026},{62,5,.06,.007},{62,10,.068,.008},
	{0,63,.217,.091},{63,13,.091,.011},{63,64,.068,.032},
	{64,11,.034,.007},{64,15,.032,.008},
	{0,65,.202,.084},{65,18,.084,.009},{65,21,.077,.008},
	{0,66,.155,.062},{66,23,.062,.007},{66,26,.055,.009},
	{65,66,.035,.018},{61,63,.038,.017}
}
local function pin(host)
	local a = Instance.new("Attachment")
	a.Name = "VeilJunction"
	a.Parent = host
	return a
end

-- Four recycled flecks per side. No new instances during a swing.
local CAP=4
local fades={}
for i=0,20 do fades[i]=NumberSequence.new((i/20)^1.6) end
local function pool(w)
	w.scales={}
	w.cursor=0
	w.nextDrop=0
	for i=1,CAP do
		local b=Instance.new("Beam")
		b.Name="VeilScale"
		b.Attachment0=pin(w.host)
		b.Attachment1=pin(w.host)
		b.FaceCamera=true
		b.Segments=1
		b.Width0=0
		b.Color=ColorSequence.new(if i==2 then Color3.fromRGB(13,0,5) else Color3.fromRGB(139,2,28))
		b.Enabled=false
		b.Parent=w.host
		w.scales[i]={beam=b}
	end
end
local edges={9,14,21,24}
local function shed(w,width,fold)
	local t=w.clock
	local snap=fold>.38
	local burst=snap and not w.snapped
	w.snapped=snap
	if width>.1 and (burst or t>=w.nextDrop) then
		for j=1,(if burst then 4 else 1) do
			local i=w.cursor%CAP+1
			w.cursor=i
			local s=w.scales[i]
			s.start=t
			s.life=.52+.069*i
			s.base=w.origin+w.points[edges[i]]
			local dir=(w.points[edges[i]]-w.hinge)
			s.velocity=dir* (if burst then .49 else .15) + Vector3.new(w.sign*.44,.65,0)
		end
		w.nextDrop=t+1.34+.35*math.sin(t*2+w.sign)
	end
	for i,s in w.scales do
		local b=s.beam
		local u=if s.start then (t-s.start)/s.life else 1
		b.Enabled=u>=0 and u<1 and width>.03
		if b.Enabled then
			local a=i*2.4+u*6
			local base=s.base-w.origin + s.velocity*(u*(1-.42*u)) + Vector3.new(.17*math.sin(a),-1.5*u*u,.16*u)
			local size=(.287+.052*i)*(1-.44*u*u)
			b.Transparency=fades[math.floor(20*math.clamp((u-.22)/.78,0,1)+.5)]
			b.Attachment0.Position=base
			b.Attachment1.Position=base+Vector3.new(math.sin(a),math.cos(a),.14)*size
			b.Width1=size*(.38+.37*math.abs(math.sin(2*a)))
		end
	end
end

function FX.build(w,order)
	pool(w)
	w.nodes,w.lines = {},{}
	local function node(i)
		if not w.nodes[i] then w.nodes[i]=pin(w.host) end
		return w.nodes[i]
	end
	-- Pin the vein fork to the existing M1–M3 smear origin. Landmark 4
	-- stays at the original cutting point through all stages of the fold.
	node(4).Name="WingEdge"
	node(5).Name="WingNib"
	node(62).Name="WingFork"
	-- Taper the dark leading rib to a point. Pulse only while folding.
	w.rim={}
	local last=0
	for i,index in order do
		local b=Instance.new("Beam")
		b.Name="VeilRib"
		b.Attachment0=node(last)
		b.Attachment1=node(index)
		b.Segments=1
		b.FaceCamera=true
		b.Color=ColorSequence.new(Color3.fromRGB(7,0,4))
		b.Enabled=false
		b.Parent=w.host
		local line={rib=b}
		if i<=13 then
			local g=b:Clone()
			g.Name="VeilPulse"
			g.Color=ColorSequence.new(Color3.fromRGB(184,0,29))
			g.LightEmission=.38
			g.Transparency=NumberSequence.new(.42)
			g.Parent=w.host
			line.glow=g
		end
		w.rim[i]=line
		last=index
		if index==7 then break end
	end
	for i,branch in branches do
		local b=Instance.new("Beam")
		b.Name="VeilVein"
		b.Attachment0=node(branch[1])
		b.Attachment1=node(branch[2])
		b.Segments=1
		b.FaceCamera=true
		b.LightEmission=0
		b.Color=ColorSequence.new(Color3.fromRGB(5,0,3))
		b.Width0,b.Width1=branch[3],branch[4]
		b.Enabled=false
		b.Parent=w.host
		w.lines[i]=b
	end
end

function FX.pose(w,width,fold)
	local p=w.points
	p[0]=w.hinge
	p[61]=p[0]:Lerp(p[6],.37)
	p[62]=p[0]:Lerp(p[8],.73):Lerp(p[4],.21*fold)
	p[63]=p[0]:Lerp(p[14],.53)
	p[64]=p[0]:Lerp(p[13],.77)
	p[65]=p[0]:Lerp(p[19],.57)
	p[66]=p[0]:Lerp(p[24],.61)
	for i,a in w.nodes do a.Position=p[i] end
	for i,b in w.lines do
		b.Enabled=width>.035
		b.Width0=branches[i][3]*(1-.31*fold)
		b.Width1=branches[i][4]*(1-.31*fold)
	end
	if fold>.35 and not w.snapped then w.pulseStart=w.clock end
	local age = w.clock-(w.pulseStart or -1e6)
	local pulse = math.clamp(1-math.abs(age-.125)/.125,0,1)
	local weight = math.min(width*2,1)*(.32+.17*fold)
	local from=weight
	for i,line in w.rim do
		local to=weight*(1-(i/#w.rim)^1.37)+.008
		local b=line.rib
		b.Enabled=width>.035
		b.Width0,b.Width1=from,to
		local g=line.glow
		g.Enabled=b.Enabled and pulse>.01
		if g.Enabled then
			g.Width0,g.Width1=from*2.25*pulse,to*2.25*pulse
		end
		from=to
	end
	shed(w,width,fold)
end
-- Only the wing renderer creates these attachments. Resolve once per cast.
function FX.anchors(rig,side)
	local root=rig and rig:FindFirstChild("Root"..side,true)
	if not root then return nil end
	local edge=root:FindFirstChild("WingEdge")
	local nib=root:FindFirstChild("WingNib")
	local fork=root:FindFirstChild("WingFork")
	if edge and nib and fork then return {edge=edge,nib=nib,fork=fork} end
	return nil
end
return FX