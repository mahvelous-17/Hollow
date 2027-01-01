--!strict
--[[
	Which side a player is on. Rules and words: shared Hollow.Sides.
	Remote: Side.Choose(side) -> (ok, reason?), a RemoteFunction.
	Until the first choice the player stands still. After it a change has to wait for the end of a fight.

	SideService.changed:Connect(function(player, side, was) end)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local CharacterState = require(Hollow:WaitForChild("CharacterState"))
local Net = require(Hollow:WaitForChild("Net"))
local PvP = require(Hollow:WaitForChild("Combat"):WaitForChild("PvP"))
local Sides = require(Hollow:WaitForChild("Sides"))
local Signal = require(Hollow:WaitForChild("Signal"))
local CombatService = require(script.Parent:WaitForChild("CombatService"))
local Gear = require(script.Parent.CombatService:WaitForChild("Gear"))
local Movement = require(script.Parent:WaitForChild("Movement"))
local PlayerState = require(script.Parent:WaitForChild("PlayerState"))

local SideService = {}
SideService.changed = Signal.new() :: Signal.Signal<Player, string, string>

local changedAt: { [Player]: number } = {}
local kagune: { [Player]: string } = {} -- the one they wore before they became a Warden

--- A Warden carries the weapon of the Wardens; a ghoul gets their own kagune back.
local function arm(player: Player)
	local warden = Sides.of(player) == "Warden"
	local worn = player:GetAttribute("KaguneForm")
	local form
	if warden and worn ~= Sides.WEAPON then
		kagune[player] = if type(worn) == "string" then worn else "Marrow"
		form = Sides.WEAPON
	elseif not warden and worn == Sides.WEAPON then
		form = kagune[player] or "Marrow"
	else
		return
	end
	player:SetAttribute("KaguneForm", form)
	local char = player.Character
	if char then
		if char:GetAttribute("MarrowOut") == true then
			CombatService.disarm(char)
		end
		Gear.clear(char)
		char:SetAttribute("KaguneForm", form)
	end
end

local function set(player: Player, side: string)
	local was = Sides.of(player)
	PlayerState.set(player, "Side", side)
	Movement.unlock(player, "Side")
	local char = player.Character
	if side == "Warden" then
		PlayerState.set(player, "Hunger", 0) -- human again: HungerService leaves them alone
	end
	if was == "None" and char then
		char:SetAttribute("SafeUntil", CharacterState.now() + PvP.SPAWN_SAFE)
	end
	SideService.changed:Fire(player, side, was)
end

local function choose(player: Player, side: any): (boolean, string?)
	if not Net.allow(player, "Side.Choose", 2) or not Sides.isSide(side) then
		return false, "busy"
	end
	local was = Sides.of(player)
	if was == side then
		return true
	end
	if was ~= "None" then
		if PvP.inCombat(player) then
			return false, "fight"
		elseif not CharacterState.canAct(player.Character) then
			return false, "busy"
		elseif os.clock() - (changedAt[player] or -math.huge) < Sides.CHANGE_WAIT then
			return false, "wait"
		end
		changedAt[player] = os.clock()
	end
	set(player, side)
	return true
end

function SideService.init()
	Net.func("Side", "Choose").OnServerInvoke = choose
end

function SideService.start()
	local function added(player: Player)
		player:GetAttributeChangedSignal("Side"):Connect(function()
			arm(player)
		end)
		arm(player)
		local skip = if RunService:IsStudio() then workspace:GetAttribute("HollowSkipSide") else nil
		if Sides.of(player) ~= "None" then
			return
		elseif Sides.isSide(skip) then
			set(player, skip :: any)
		else
			Movement.lock(player, "Side")
		end
	end
	Players.PlayerAdded:Connect(added)
	for _, player in Players:GetPlayers() do
		added(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		changedAt[player], kagune[player] = nil, nil
	end)
end

return SideService
