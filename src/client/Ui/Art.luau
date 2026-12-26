--!strict
--[[
	The painted interface textures and where each picture sits on its sheet.
	Made by tools/ui_art (render.py, compose.py, kanji.py); sources in the project's Library.
	Brush and Kanji are white, so ImageColor3 gives them any colour. Icons keep their own.
]]
local Art = {}

type Sprite = { image: string, at: Vector2, size: Vector2 }

local ICONS = "rbxassetid://79547805689170" -- 1024 x 512
local ICONS2 = "rbxassetid://128172113601480" -- 1024 x 256: Bellwether (tools/ui_art/bellwether_icons.py)
local ICONS3 = "rbxassetid://77924596623253" -- 1024 x 256: Stormline (tools/ui_art/stormline_icons.py)
local BRUSH = "rbxassetid://81467725236180" -- 1024 x 1024
local RING = "rbxassetid://100098908062612" -- 512 x 512
local BACKDROP = "rbxassetid://117414690484989" -- 1024 x 744
local KANJI = "rbxassetid://87885067306294" -- 1024 x 512

local function cell(col: number, row: number): Sprite
	return { image = ICONS, at = Vector2.new(col, row) * 256, size = Vector2.new(256, 256) }
end
local function brush(x: number, y: number, w: number, h: number): Sprite
	return { image = BRUSH, at = Vector2.new(x, y), size = Vector2.new(w, h) }
end
local function word(col: number): Sprite
	return { image = KANJI, at = Vector2.new(col * 256, 0), size = Vector2.new(256, 512) }
end

local SPRITES: { [string]: Sprite } = {
	Lash = cell(0, 0),
	Skewer = cell(1, 0),
	Nightdive = cell(1, 0), -- until it has its own painting
	Rend = cell(2, 0),
	Burrow = cell(3, 0),
	Carapace = cell(0, 1),
	Block = cell(1, 1),
	Draw = cell(2, 1),
	Toll = { image = ICONS2, at = Vector2.new(0, 0), size = Vector2.new(256, 256) },
	Stampede = { image = ICONS2, at = Vector2.new(256, 0), size = Vector2.new(256, 256) },
	Devour = { image = ICONS2, at = Vector2.new(512, 0), size = Vector2.new(256, 256) },
	Jolt = { image = ICONS3, at = Vector2.new(0, 0), size = Vector2.new(256, 256) },
	Surge = { image = ICONS3, at = Vector2.new(256, 0), size = Vector2.new(256, 256) },
	Tempest = { image = ICONS3, at = Vector2.new(512, 0), size = Vector2.new(256, 256) },
	Frame = cell(3, 1), -- the bone border with cut corners that goes over an icon

	Bar = brush(0, 4, 1024, 120),
	Panel = brush(0, 132, 1024, 248),
	Line = brush(0, 388, 1024, 56),
	Splash = brush(34, 542, 430, 430),
	Grime = brush(516, 512, 504, 504),

	Ring = { image = RING, at = Vector2.zero, size = Vector2.new(512, 512) }, -- the hole is 0.575 wide
	Backdrop = { image = BACKDROP, at = Vector2.zero, size = Vector2.new(1024, 744) },

	Status = word(0),
	Kagune = word(1),
	Controls = word(2),
	Settings = word(3),
}

function Art.has(name: string): boolean
	return SPRITES[name] ~= nil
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

return Art
