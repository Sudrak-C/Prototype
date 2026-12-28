--!strict
-- The server's half of the test panel (client/GunLab): checks on every single request
-- that it comes from a developer (Commands.isDeveloper: Studio, the owner, or the list in
-- CombatConfig), and then hands out guns, changes numbers and builds the monster line-up
-- (Monsters). /gunpanel opens and closes the panel, like F8.
--   GunLab (client -> server, function)   (action, ...): ok, message or answer
--   GunLabEvent (server -> client)        "Toggle" | "Monsters", list | "Hits", marks, stats
--   GunLabShape (server -> client, unreliable)   GunPacket.shape

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local GunConfig = require(Shared.GunConfig)
local GunTuning = require(Shared.GunTuning)
local LabConfig = require(Shared.GunLabConfig)
local MoveRules = require(Shared.MoveRules)
local MovementConfig = require(Shared.SurvivorMovementConfig)
local MovementTuning = require(Shared.MovementTuning)
local CharacterService = require(script.Parent.CharacterService)
local Commands = require(script.Parent.Commands)
local Sprint = require(script.Parent.Sprint)
local Guns = require(script.Parent.Round.Guns)
local SurvivorMoves = require(script.Parent.Round.SurvivorMoves)
local Monsters = require(script.Monsters)

local GunLab = {}

local AMMO: { [any]: boolean } = { Mag = true, Spare = true } -- changing these fills the guns
local BODY_SECONDS = 12 -- to wait for the Survivor's body at most

local testers: { [Player]: boolean } = {} -- have the panel open
local allowed: { [Player]: boolean } = {} -- already looked up
local tuners: { [Player]: boolean } = {} -- changed a number

local function mayUse(player: Player): boolean
	if allowed[player] == nil then
		allowed[player] = Commands.isDeveloper(player)
	end
	return allowed[player]
end

local function inRound(): boolean
	local phase = ReplicatedStorage:GetAttribute("RoundPhase")
	return phase ~= nil and phase ~= "Lobby"
end

-- Waits until they have the Survivor's body with guns on it.
local function makeSurvivor(player: Player): string?
	if MoveRules.isSurvivorBody(player.Character) then
		return nil
	elseif inRound() then
		return "a round is running and you aren't its Survivor"
	elseif not CharacterService.becomeSurvivor then
		return "the Survivor isn't ready yet"
	end
	CharacterService.becomeSurvivor(player)
	local deadline = os.clock() + BODY_SECONDS
	while os.clock() < deadline and player.Parent do
		if MoveRules.isSurvivorBody(player.Character) and Guns.refill(player) then
			task.wait(0.3) -- the client gets its body first
			return nil
		end
		task.wait(0.1)
	end
	return "couldn't switch you to the Survivor"
end

local function useOf(name: string): string
	for _, kind in LabConfig.SoundWords do
		for _, word in kind.Words do
			if string.find(string.lower(name), word, 1, true) then
				return kind.Use
			end
		end
	end
	return "?"
end

-- Every sound of the old guns, each id once: { id, use, from = "MP5: Fire, ...", speed,
-- volume }, sorted by what they're for.
local function findSounds(): { any }
	local folder = ServerStorage:FindFirstChild(LabConfig.SoundFolder)
	local list: { any } = {}
	local byId: { [string]: any } = {}
	for _, model in if folder then folder:GetChildren() else {} do
		for _, sound in model:GetDescendants() do
			local number = if sound:IsA("Sound") then string.match(sound.SoundId, "%d+") else nil
			if not number then
				continue
			end
			local from = `{model.Name}: {sound.Name}`
			local entry = byId[number]
			if not entry then
				entry = {
					id = "rbxassetid://" .. number,
					use = useOf(sound.Name),
					from = {},
					speed = sound.PlaybackSpeed,
					volume = sound.Volume,
				}
				byId[number] = entry
				table.insert(list, entry)
			end
			if not table.find(entry.from, from) then
				table.insert(entry.from, from)
			end
		end
	end
	for _, entry in list do
		entry.from = table.concat(entry.from, ", ")
	end
	table.sort(list, function(a, b)
		return if a.use ~= b.use then a.use < b.use else a.from < b.from
	end)
	return list
end

local walkSpeed = MovementConfig.Walk.Speed -- what the bodies that are here have

-- Gives every Survivor the speeds that are in SurvivorMovementConfig now. Bodies that
-- come later get them by themselves (ArmoryStats).
local function useSpeeds()
	local more = MovementConfig.Walk.Speed - walkSpeed
	walkSpeed = MovementConfig.Walk.Speed
	for _, player in Players:GetPlayers() do
		local char = player.Character
		local base = char and char:GetAttribute("BaseWalkSpeed")
		if char and type(base) == "number" and MoveRules.isSurvivorBody(char) then
			char:SetAttribute("BaseWalkSpeed", base + more) -- (what their items add stays)
			SurvivorMoves.refresh(player)
			Sprint.refresh(player)
		end
	end
end

local actions: { [string]: (player: Player, ...any) -> (boolean, any) } = {}

function actions.Open(player)
	testers[player] = true
	return true
end

-- Everything as it was, but for changed numbers: those stay until they're reset.
function actions.Close(player)
	testers[player] = nil
	Guns.setDev(player, nil)
	Monsters.remove(player)
	return true
end

function actions.Gun(player, id, slot)
	local gun = GunTuning.gun(id)
	if not gun or (slot ~= 1 and slot ~= 2) then
		return false, "no such gun"
	end
	local problem = makeSurvivor(player)
	if problem then
		return false, problem
	elseif not Guns.set(player, slot, gun) then
		return false, "you can't have a gun right now"
	end
	Guns.takeOut(player, slot)
	return true, gun.Name
end

function actions.Refill(player)
	return Guns.refill(player), nil
end

function actions.Dev(player, infinite, noReload, slow)
	if type(slow) ~= "number" or not table.find(LabConfig.Speeds, slow) then
		return false
	end
	Guns.setDev(player, { infinite = infinite == true, noReload = noReload == true, slow = slow })
	if infinite == true then
		Guns.refill(player)
	end
	return true
end

function actions.Tune(player, id, key, value)
	tuners[player] = true
	local gun = GunTuning.gun(id)
	local ok = gun ~= nil and GunTuning.set(gun, key, value)
	if ok and AMMO[key] then
		Guns.refill(player)
	end
	return ok, nil
end

function actions.Reset(player, id)
	local gun = GunTuning.gun(id)
	if gun then
		GunTuning.reset(gun)
		Guns.refill(player) -- (it may have had another magazine)
	end
	return gun ~= nil, nil
end

function actions.Speed(player, key, value)
	tuners[player] = true
	local ok = MovementTuning.Speeds.set(key, value)
	if ok then
		useSpeeds()
	end
	return ok, nil
end

function actions.SpeedReset()
	MovementTuning.Speeds.reset()
	useSpeeds()
	return true
end

function actions.Sounds()
	return true, findSounds()
end

function actions.Monsters(player, on)
	if on ~= true then
		Monsters.remove(player)
		return true
	elseif inRound() then
		return false, "not while a round is running"
	end
	local problem = Monsters.show(player)
	return problem == nil, problem
end

function actions.Monster(player, what, value)
	Monsters.set(player, what, value)
	return true
end

local function leave(player: Player)
	local tuned = tuners[player]
	testers[player], allowed[player], tuners[player] = nil, nil, nil
	if tuned and next(tuners) == nil then
		-- The last one gone: the guns and the speeds are as in their configs again.
		for _, gun in GunConfig.Guns do
			GunTuning.reset(gun)
		end
		MovementTuning.Speeds.reset()
		useSpeeds()
	end
end

function GunLab.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local request = remotes:WaitForChild("GunLab") :: RemoteFunction
	local event = remotes:WaitForChild("GunLabEvent") :: RemoteEvent
	Monsters.init(event, remotes:WaitForChild("GunLabShape") :: UnreliableRemoteEvent)
	Guns.onShot = Monsters.onShot

	request.OnServerInvoke = function(player: Player, action: any, ...: any): (boolean, any)
		local run = if type(action) == "string" then actions[action] else nil
		if not run or not mayUse(player) or not (testers[player] or action == "Open") then
			return false, nil
		end
		return run(player, ...)
	end
	Commands.register(LabConfig.Command, function(player)
		event:FireClient(player, "Toggle")
	end)
	Players.PlayerRemoving:Connect(leave)
end

return GunLab
