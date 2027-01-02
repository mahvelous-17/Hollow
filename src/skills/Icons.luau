--!strict
--[[
	Small line icons for controls; abilities have paintings, see Art. Drawn with thin round frames,
	so they stay sharp at every size, need no uploads and can fade.
	Each icon is a list of strokes on a 24 x 24 grid; a stroke is x, y pairs.
	Icons.new(parent, "Dash", color, thickness) -> icon; icon.setColor(c), icon.setAlpha(transparency)
]]
local Theme = require(script.Parent:WaitForChild("Theme"))

export type Icon = { frame: Frame, setColor: (Color3) -> (), setAlpha: (number) -> () }

local Icons = {}

local function arc(cx: number, cy: number, r: number, from: number, to: number, steps: number): { number }
	local out = {}
	for i = 0, steps do
		local a = math.rad(from + (to - from) * i / steps)
		table.insert(out, cx + math.cos(a) * r)
		table.insert(out, cy + math.sin(a) * r)
	end
	return out
end

local ICONS: { [string]: { { number } } } = {
	Form = { arc(12, 12, 8.5, 200, 340, 9), { 20.4, 3.6, 20, 9, 14.8, 8.2 }, arc(12, 12, 8.5, 20, 160, 9), { 3.6, 20.4, 4, 15, 9.2, 15.8 } },
	Sprint = { { 4, 5, 11, 12, 4, 19 }, { 12, 5, 19, 12, 12, 19 } },
	Dash = { { 13, 4.5, 21, 12, 13, 19.5 }, { 5, 7, 11, 7 }, { 2, 12, 14, 12 }, { 5, 17, 11, 17 } },
	Fly = { { 12, 19, 12, 8 }, { 12, 9, 7, 3.5, 2, 4.5, 4, 11, 12, 13.5 }, { 12, 9, 17, 3.5, 22, 4.5, 20, 11, 12, 13.5 }, { 12, 13.5, 6, 15, 7.5, 20, 12, 16.5, 16.5, 20, 18, 15, 12, 13.5 } },
	Lock = { arc(12, 12, 6.5, 0, 360, 18), { 12, 1.5, 12, 7 }, { 12, 17, 12, 22.5 }, { 1.5, 12, 7, 12 }, { 17, 12, 22.5, 12 } },
	Close = { { 5, 5, 19, 19 }, { 19, 5, 5, 19 } },
	Menu = { { 4, 7, 20, 7 }, { 4, 12, 20, 12 }, { 4, 17, 20, 17 } },
	Tree = { arc(12, 13, 2.6, 0, 360, 10), arc(12, 4, 2, 0, 360, 8), arc(4.2, 19, 2, 0, 360, 8), arc(19.8, 19, 2, 0, 360, 8), { 12, 10, 12, 6.5 }, { 9.8, 14.6, 6, 17.5 }, { 14.2, 14.6, 18, 17.5 } },
	Left = { { 15, 5, 8, 12, 15, 19 } },
	Right = { { 9, 5, 16, 12, 9, 19 } },
}

function Icons.new(parent: Instance, name: string, color: Color3, thickness: number?): Icon
	local frame = Instance.new("Frame")
	frame.Name = "Icon"
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(0.5, 0.5)
	local square = Instance.new("UIAspectRatioConstraint")
	square.Parent = frame
	local lines: { Frame } = {}
	local wide = (thickness or 2.5) / 24
	for _, stroke in ICONS[name] or ICONS.Menu do
		for i = 1, #stroke - 3, 2 do
			local a, b = Vector2.new(stroke[i], stroke[i + 1]) / 24, Vector2.new(stroke[i + 2], stroke[i + 3]) / 24
			local line = Instance.new("Frame")
			line.BorderSizePixel = 0
			line.BackgroundColor3 = color
			line.AnchorPoint = Vector2.new(0.5, 0.5)
			line.Position = UDim2.fromScale((a.X + b.X) / 2, (a.Y + b.Y) / 2)
			line.Size = UDim2.fromScale((b - a).Magnitude + wide, wide)
			line.Rotation = math.deg(math.atan2(b.Y - a.Y, b.X - a.X))
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(1, 0)
			round.Parent = line
			line.Parent = frame
			table.insert(lines, line)
		end
	end
	frame.Parent = parent
	local tint, alpha = color, 0
	local function paint() -- toward the panel, so that crossing lines do not show
		for _, l in lines do
			l.BackgroundColor3 = tint:Lerp(Theme.Color.Ink, alpha)
		end
	end
	return {
		frame = frame,
		setColor = function(c)
			tint = c
			paint()
		end,
		setAlpha = function(a)
			if a ~= alpha then
				alpha = a
				paint()
			end
		end,
	}
end

return Icons
