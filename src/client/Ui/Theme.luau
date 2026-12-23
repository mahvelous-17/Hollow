--!strict
--[[
	The look of every Hollow screen, in one place: black ink on the glass, bone lettering, and
	glossy crimson for what a ghoul lives on. Textures come from Art.luau; colours and type here.
	Design note: vault/Design/Interface.md
]]
local Theme = {}

Theme.Color = {
	Ink = Color3.fromRGB(11, 9, 12), -- washes and panels
	InkSoft = Color3.fromRGB(44, 36, 42), -- tracks, idle controls
	Paper = Color3.fromRGB(240, 233, 221), -- bone: main text, borders, hunger
	Mute = Color3.fromRGB(176, 166, 164), -- secondary text (8:1 on Ink)
	Red = Color3.fromRGB(196, 22, 40), -- health, the selected page, danger
	RedSoft = Color3.fromRGB(255, 104, 112), -- red text on ink
	Amber = Color3.fromRGB(240, 178, 62), -- suspicion, guard running low
}

-- how solid an ink panel is over the game
Theme.PanelAlpha = 0.22

local FAMILY = "rbxasset://fonts/families/BuilderSans.json"
Theme.Font = {
	Regular = Font.new(FAMILY, Enum.FontWeight.Regular),
	Medium = Font.new(FAMILY, Enum.FontWeight.Medium),
	Bold = Font.new(FAMILY, Enum.FontWeight.Bold),
	Heavy = Font.new(FAMILY, Enum.FontWeight.ExtraBold),
}

-- names, numbers and page titles, in capitals
Theme.Display = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)

-- type sizes at a 720 px high screen; Kit.root scales them with the screen
Theme.Text = { Small = 14, Body = 17, Title = 22, Display = 40 }

Theme.Tween = {
	Fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Move = TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Fade = TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
}

return Theme
