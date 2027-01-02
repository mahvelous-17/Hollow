--!strict
--[[
	The painted interface textures and where each picture sits on its sheet.
	Made by tools/ui_art; sources in the project's Library. Strokes, ink and kanji are white, so
	ImageColor3 gives them any colour. Moves and heroes keep their own.
]]
local Theme = require(script.Parent:WaitForChild("Theme"))

local Art = {}

type Sprite = { image: string, at: Vector2, size: Vector2 }

-- a sheet, and pictures on it by pixel
local function sheet(id: string): (number, number, number, number) -> Sprite
	return function(x, y, w, h)
		return { image = "rbxassetid://" .. id, at = Vector2.new(x, y), size = Vector2.new(w, h) }
	end
end
local strokes = sheet("97738921556274") -- 1024 x 1024: brush and veins, brush.py
local ink = sheet("92619791303279") -- 1024 x 1024: splashes, strokes, cards
local moves1 = sheet("125719134795889") -- 1024 x 1024: cut-out moves
local moves2 = sheet("123934507497863") -- 1024 x 512
local moves3 = sheet("129214071568920") -- 1024 x 256: Myriad's crystal moves, myriad_icons.py
local moves4 = sheet("113675242147676") -- 1024 x 256: Stormline's polarity moves, stormline_polarity_icons.py
local moves5 = sheet("110353071369173") -- 1024 x 256: Executioner's open wounds, executioner_icons.py
local wounds = sheet("86736271020593") -- 1024 x 512: Executioner's bar, executioner_bar.py
local moves6 = sheet("97194665475073") -- 1024 x 256: Aristocrat's courses, aristocrat_courses.py
local courses = sheet("130329935475878") -- 1024 x 512: Aristocrat's bar, aristocrat_courses.py
local ratchet = sheet("137691360021910") -- 1024 x 1024: the Wardens' blade, blender/warden/ratchet_icons.py
local heroes1 = sheet("85096749395123") -- 1024 x 1024: each kagune, large
local heroes2 = sheet("92351176949445") -- 1024 x 1024
local slots = sheet("97130435926523") -- 1024 x 1024: the layers of an ability slot, slots.py
local bars = sheet("124801030979345") -- 512 x 256: the layers of a meter, bars.py
local signs = sheet("126003004479873") -- 1024 x 1024: kanji, letters.py
local pages = sheet("85654718486313") -- 1024 x 512: the names of the pages in kanji, letters.py
local parts = sheet("101448976012184") -- 1024 x 1024: glows and marks, forge.py
local heavens = sheet("112469023429979") -- 1024 x 1024: light and glass of the skill trees, heavens.py
local metal = sheet("113175627043252") -- 1024 x 1024: their frames, heavens.py
local links = sheet("99276989082972") -- 1024 x 1024: their links, and the edge of a planet, heavens.py
Art.STARS = "rbxassetid://81424308265429" -- 1024 x 1024, for tiling: it repeats on every side, heavens.py

-- a picture that has a sheet for itself
local function whole(id: string): Sprite
	return { image = "rbxassetid://" .. id, at = Vector2.zero, size = Vector2.new(1024, 1024) }
end

local function move(i: number): Sprite
	return moves1(i % 4 * 256, i // 4 * 256, 256, 256)
end
local function move2(i: number): Sprite
	return moves2(i % 4 * 256, i // 4 * 256, 256, 256)
end
local function slot(i: number): Sprite
	return slots(i % 4 * 256, i // 4 * 256, 256, 256)
end
local function sign(i: number): Sprite
	return signs(i % 4 * 256, i // 4 * 256, 256, 256)
end

local SPRITES: { [string]: Sprite } = {
	Lash = move(0),
	Skewer = move(1),
	Block = move(2),
	Draw = move(3),
	Rend = move(4),
	Burrow = move(5),
	Carapace = move(6),
	Dash = move(7),
	Wingcut = move(8),
	Nightdive = move(9),
	Wings = move(10), -- flying
	Sting = move(11),
	Puncture = move(12),
	Incision = move(13),
	Elegance = move(14),
	Portent = move(15),
	Visitation = move2(0),
	Toll = move2(1),
	Stampede = move2(2),
	Devour = move2(3),
	Jolt = move2(4),
	Surge = move2(5),
	Tempest = move2(6),
	WoundTail = wounds(0, 0, 1024, 160),
	WoundTailLit = wounds(0, 160, 1024, 160),
	WoundCut = wounds(0, 320, 160, 160),
	WoundCutHot = wounds(160, 320, 160, 160),
	WoundFlare = wounds(320, 320, 160, 160),
	WoundPlate = wounds(480, 320, 160, 160),
	WoundRaw = wounds(640, 320, 160, 160),
	WoundShard = wounds(800, 320, 160, 160),
	Molt = moves5(0, 0, 256, 256),
	Reopen = moves5(256, 0, 256, 256),
	Gallows = moves5(512, 0, 256, 256),
	DeathSentence = moves5(768, 0, 256, 256),
	Palate = moves6(0, 0, 256, 256),
	Sleight = moves6(256, 0, 256, 256),
	Carve = moves6(512, 0, 256, 256),
	GrandBanquet = moves6(768, 0, 256, 256),
	CourseSword = courses(0, 0, 1024, 160),
	CourseSwordLit = courses(0, 160, 1024, 160),
	CourseCuts = courses(0, 320, 160, 160),
	CourseFinish = courses(160, 320, 160, 160),
	CourseAir = courses(320, 320, 160, 160),
	CourseThrust = courses(480, 320, 160, 160),
	CourseParry = courses(640, 320, 160, 160),
	CourseSliver = courses(800, 320, 160, 160),
	Invert = moves4(0, 0, 256, 256),
	Polarity = moves4(256, 0, 256, 256),
	Dynamo = moves4(512, 0, 256, 256),
	Notch = ratchet(0, 0, 256, 256),
	Drive = ratchet(256, 0, 256, 256),
	Brace = ratchet(512, 0, 256, 256),
	Overwind = ratchet(768, 0, 256, 256),
	Redline = ratchet(0, 256, 256, 256),
	Splinter = moves3(0, 0, 256, 256),
	Shatter = moves3(256, 0, 256, 256),
	Fracture = moves3(512, 0, 256, 256),
	TenThousandThorns = moves3(768, 0, 256, 256),

	-- each kagune, by Kits form id
	HeroMarrow = heroes1(0, 0, 512, 512),
	HeroMyriad = heroes1(512, 0, 512, 512),
	HeroLantern = heroes1(0, 512, 512, 512),
	HeroExecutioner = heroes1(512, 512, 512, 512),
	HeroBellwether = heroes2(0, 0, 512, 512),
	HeroStormline = heroes2(512, 0, 512, 512),
	HeroAristocrat = heroes2(0, 512, 512, 512),
	HeroOmen = heroes2(512, 512, 512, 512),
	HeroRatchet = ratchet(0, 512, 512, 512), -- the Wardens' blade
	-- and again at four times the detail, for the menu
	BigMarrow = whole("123964406745660"),
	BigMyriad = whole("87798557084675"),
	BigLantern = whole("129647582943033"),
	BigExecutioner = whole("86159528142067"),
	BigBellwether = whole("139093414239170"),
	BigStormline = whole("136630162054873"),
	BigAristocrat = whole("139314002628646"),
	BigOmen = whole("94453926606175"),
	BigRatchet = whole("131635841648778"),
	SignMarrow = sign(0),
	SignMyriad = sign(1),
	SignLantern = sign(2),
	SignExecutioner = sign(3),
	SignBellwether = sign(4),
	SignStormline = sign(5),
	SignAristocrat = sign(6),
	SignOmen = sign(7),
	SignRatchet = ratchet(256, 256, 256, 256),
	SignParry = sign(8),
	SignPunish = sign(9),
	SignBreak = sign(10),
	SignFree = sign(11),
	SignDevour = sign(12),
	SignDown = sign(13),
	SignKill = sign(14),
	SignDied = sign(15),

	Status = pages(0, 0, 256, 512),

	-- one pull of a wide brush, running dry to the right; the painted part is 0.04..0.85 wide
	Brush = strokes(0, 0, 1024, 192),
	BrushWide = strokes(0, 200, 1024, 192),
	BrushThin = strokes(0, 400, 1024, 80),
	-- what Kit.slot is made of; the diamond is 0.78 of the picture
	SlotPlate = slot(0),
	SlotEdge = slot(1),
	SlotMain = slot(2),
	SlotLast = slot(3),
	SlotIris = slot(4),
	SlotVeins = slot(5),
	SlotMask = slot(6),
	SlotSmall = slot(7),
	SlotHalo = slot(8),
	SlotHooks = slot(9),
	-- what Kit.bar is made of: 24 high in the middle of 64, its points 28 from the ends
	BarEdge = bars(0, 0, 512, 64),
	BarBed = bars(0, 64, 512, 64),
	BarFill = bars(0, 128, 512, 64),
	BarSlash = bars(0, 192, 512, 64), -- a line of light, thick in the middle
	-- from one node of the web to the next, end to end
	Vein1 = strokes(0, 496, 1024, 96),
	Vein2 = strokes(0, 596, 1024, 96),
	Vein3 = strokes(0, 696, 1024, 96),
	Blot = strokes(0, 800, 224, 224),

	Splat = ink(0, 0, 384, 384),
	Burst = ink(388, 0, 256, 256),
	Enso = ink(648, 0, 256, 256),
	Wash = ink(388, 260, 256, 256),
	Round = ink(648, 260, 256, 256),
	Ember = ink(910, 0, 64, 64),
	Smear = ink(260, 520, 760, 190), -- strokes run out to the right
	Swipe = ink(260, 716, 760, 86),
	Drip = ink(260, 806, 760, 110),

	-- a skill tree
	NightSky1 = whole("111596577571002"), -- the left half
	NightSky2 = whole("133138093336695"),
	StarMap = whole("130782939527348"),
	Planet = links(0, 800, 1024, 224), -- the top of its edge is 72 down
	Bloom = heavens(512, 0, 256, 256),
	Flare = heavens(768, 0, 256, 256),
	Halo = heavens(0, 256, 512, 512),
	Meteor = heavens(512, 320, 512, 64), -- its head is at the right
	Rays = heavens(512, 384, 512, 384),
	GemDark = heavens(0, 768, 256, 256),
	GemAwake = heavens(256, 768, 256, 256),
	FrameStep = metal(0, 0, 256, 256),
	FrameFirst = metal(256, 0, 256, 256),
	FrameLast = metal(512, 0, 512, 512),
	FrameSign = metal(0, 256, 512, 512),
	CardCorner = metal(512, 512, 256, 256), -- top left
	CardLine = metal(0, 768, 512, 64),
	ButtonFrame = metal(0, 832, 512, 112),
	ButtonFill = metal(512, 832, 512, 112),
	-- links, two pixels for a point, from low right to high left; first the wire, then the light in it
	WireSide = links(0, 0, 624, 300),
	WireUp = links(628, 0, 64, 300),
	WireSplit = links(696, 0, 200, 256),
	WireStep = links(900, 0, 64, 256),
	LightSide = links(0, 360, 624, 300),
	LightUp = links(628, 360, 64, 300),
	LightSplit = links(696, 360, 200, 256),
	LightStep = links(900, 360, 64, 256),
	NamePlate = links(256, 720, 256, 64), -- soft and dark

	Glow = parts(392, 572, 256, 256),
	Vignette = parts(652, 572, 256, 256),
	Skull = parts(912, 572, 108, 108),
	Hurt = parts(0, 768, 192, 192), -- the arc is at the top
	Sheen = parts(200, 768, 64, 192),
	Slash = parts(268, 836, 512, 96),
}

function Art.has(name: string): boolean
	return SPRITES[name] ~= nil
end

-- the pictures of what every kagune does (block, dash, draw) are plain white shapes
--- What to tint a move with.
function Art.paint(name: string): Color3
	return if name == "Block" or name == "Dash" or name == "Draw" then Theme.Color.Bone else Color3.new(1, 1, 1)
end

--- Show another picture on a label.
function Art.set(label: ImageLabel, name: string)
	local s = SPRITES[name]
	label.Image = s.image
	label.ImageRectOffset = s.at
	label.ImageRectSize = s.size
end

function Art.sprite(name: string, props: { [string]: any }, parent: Instance?): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	Art.set(label, name)
	for k, v in props do
		(label :: any)[k] = v
	end
	label.Parent = parent
	return label
end

--- The same picture the other way round.
function Art.mirror(label: ImageLabel)
	label.ImageRectOffset += Vector2.new(label.ImageRectSize.X, 0)
	label.ImageRectSize *= Vector2.new(-1, 1)
end

return Art
