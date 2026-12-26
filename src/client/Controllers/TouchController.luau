--!strict
--[[
	Paints and places the touch buttons that ContextActionService makes for the Hollow_ actions,
	so the actions keep owning their input. Moves sit in an arc round the attack button; what they
	do to the kagune and the camera sits on the outer ring. Cooldowns come from Ui.State.
]]
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Ui = script.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Icons = require(Ui:WaitForChild("Icons"))
local Kit = require(Ui:WaitForChild("Kit"))
local State = require(Ui:WaitForChild("State"))
local Theme = require(Ui:WaitForChild("Theme"))

local C = Theme.Color
local TouchController = {}

-- `icon` is a painting in Ui.Art when there is one, or else a line icon in Ui.Icons
type Look = { icon: string, size: number, x: number, y: number, input: string?, needsKagune: boolean? }
-- centre of each button, in points from the bottom right corner. Jump stays where Roblox puts it.
local LOOKS: { [string]: Look } = {
	Hollow_CombatLash = { icon = "Lash", size = 78, x = 158, y = 62, needsKagune = true },
	Hollow_CombatSkewer = { icon = "Skewer", size = 58, x = 236, y = 48, input = "Skewer", needsKagune = true },
	Hollow_CombatGuard = { icon = "Carapace", size = 58, x = 222, y = 116, input = "Guard", needsKagune = true },
	Hollow_KaguneBlock = { icon = "Block", size = 58, x = 158, y = 140, needsKagune = true },
	Hollow_Dash = { icon = "Dash", size = 50, x = 92, y = 134 },
	Hollow_Sprint = { icon = "Sprint", size = 50, x = 36, y = 134 },
	Hollow_ShiftLock = { icon = "Lock", size = 46, x = 36, y = 196 },
	Hollow_KaguneDraw = { icon = "Draw", size = 46, x = 92, y = 196 },
	Hollow_Fly = { icon = "Fly", size = 50, x = 92, y = 250, needsKagune = true },
	Hollow_KaguneForm = { icon = "Form", size = 46, x = 148, y = 206 },
}
-- the button's name on screen when it is not the move itself
local BY_TITLE = { Burrow = "Burrow", Skewer = "Skewer", Nightdive = "Nightdive", Carapace = "Carapace", Toll = "Toll", Stampede = "Stampede", Devour = "Devour", Jolt = "Jolt", Surge = "Surge", Tempest = "Tempest", Lash = "Lash", Rend = "Rend" }

type Styled = { look: Look, art: ImageLabel?, title: string, shade: Frame, timer: TextLabel }
local styled: { [ImageButton]: Styled } = {}

--- Dress one button. Exposed so a test can call it without a touch screen.
function TouchController.style(button: ImageButton, action: string)
	local look = LOOKS[action]
	if not look or styled[button] then
		return
	end
	button.Image = ""
	button.PressedImage = ""
	button.HoverImage = ""
	button.AutoButtonColor = false
	button.BackgroundColor3 = C.Ink
	button.BackgroundTransparency = Theme.PanelAlpha
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Size = UDim2.fromOffset(look.size, look.size)
	button.Position = UDim2.new(1, -look.x, 1, -look.y)
	Kit.corner(button, 1000)
	local ring = Kit.make("UIStroke", { Color = C.Paper, Transparency = 0.25, Thickness = if look.size > 60 then 3 else 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, button)
	local title = button:FindFirstChild("ActionTitle") :: TextLabel?
	local art: ImageLabel? = nil
	if Art.has(look.icon) then
		local painted = Art.sprite(look.icon, { Size = UDim2.fromScale(1, 1) }, button)
		Kit.corner(painted, 1000)
		art = painted
	else
		Icons.new(button, look.icon, C.Paper, 2.4)
	end
	local shade = Kit.make("Frame", { Name = "Cooldown", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Ink, BackgroundTransparency = 0.25, Visible = false, ZIndex = 3 }, button)
	Kit.corner(shade, 1000)
	local timer = Kit.text("", { Size = UDim2.fromScale(1, 1), TextSize = 22, FontFace = Theme.Font.Heavy, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 }, shade)
	local s: Styled = { look = look, art = art, title = "", shade = shade, timer = timer }
	styled[button] = s

	if title then
		title.TextTransparency = 1 -- the icon says it; the title still tells us which move it is
		title.TextStrokeTransparency = 1
		local function retitle()
			local name = BY_TITLE[title.Text]
			if name and art and name ~= s.title then
				s.title = name
				Art.set(art, name)
			end
		end
		retitle()
		title:GetPropertyChangedSignal("Text"):Connect(retitle)
	end
	button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			button.BackgroundColor3 = C.Red
			ring.Color = C.RedSoft
			ring.Transparency = 0
		end
	end)
	button.InputEnded:Connect(function()
		Kit.tween(button, Theme.Tween.Fast, { BackgroundColor3 = C.Ink })
		ring.Color = C.Paper
		ring.Transparency = 0.25
	end)
	button.Destroying:Once(function()
		styled[button] = nil
	end)
end

local function refresh()
	for button, s in styled do
		button.Visible = not State.menuOpen
		if s.art then
			s.art.ImageColor3 = if s.look.needsKagune and not State.drawn then Color3.fromRGB(84, 78, 88) else Color3.new(1, 1, 1)
		end
		local cd = if s.look.input then State.cooldowns[s.look.input] else nil
		local left = if cd then cd.remaining else 0
		s.shade.Visible = left > 0
		s.timer.Text = if left > 0 then tostring(math.ceil(left)) else ""
	end
end

function TouchController.start()
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	local function scan()
		for action in LOOKS do
			local b = ContextActionService:GetButton(action)
			if b then
				TouchController.style(b :: ImageButton, action)
			end
		end
	end
	-- the buttons appear with the first binding, and again whenever a form rebinds its guard
	pg.DescendantAdded:Connect(function(d)
		if d:IsA("ImageButton") and d:FindFirstAncestor("ContextActionGui") then
			task.defer(scan)
		end
	end)
	scan()
	RunService.Heartbeat:Connect(refresh)
end

return TouchController
