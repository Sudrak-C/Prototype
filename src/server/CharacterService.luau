--!strict
-- Applies each player's chosen character (player attribute "Character") to
-- their body: health, speed, role, Overload, overhead bars, fresh cooldowns.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local Registry = require(ReplicatedStorage.Shared.CharacterRegistry)
local Targets = require(ReplicatedStorage.Shared.Targets)
local Types = require(ReplicatedStorage.Shared.CombatTypes)
local Animations = require(script.Parent.Combat.Animations)
local AnimationTiming = require(script.Parent.Combat.AnimationTiming)
local Buffs = require(script.Parent.Combat.Buffs)
local Death = require(script.Parent.Combat.Death)
local Movement = require(script.Parent.Combat.Movement)
local Overload = require(script.Parent.Combat.Overload)
local CharacterRig = require(script.Parent.CharacterRig)
local Commands = require(script.Parent.Commands)
local Overhead = require(script.Parent.Overhead)

local CharacterService = {}

-- Set by the round (server/Round), which knows the loadout: gives the player the
-- Survivor's body with it on, where they stand.
CharacterService.becomeSurvivor = nil :: ((player: Player) -> ())?

local ABILITY_KEYS = { "Q", "E", "R" }

function CharacterService.getDef(player: Player): Types.CharacterDef
	return Registry.get(player:GetAttribute("Character"))
end

local function apply(player: Player, char: Model)
	local def = CharacterService.getDef(player)
	local humanoid = char:WaitForChild("Humanoid") :: Humanoid
	char:WaitForChild("Head")

	-- Needs a different body: switch to it; CharacterAdded then applies the rest.
	if not CharacterRig.matches(char, def) and CharacterRig.equip(player, char, def) then
		return
	end

	char:SetAttribute("AnimationsReady", nil)
	Buffs.clear(char)
	humanoid.MaxHealth = def.Stats.MaxHealth
	humanoid.Health = def.Stats.MaxHealth
	char:SetAttribute("CharacterId", def.Id)
	char:SetAttribute("Role", def.Role)
	Targets.add(char)
	char:SetAttribute("BaseWalkSpeed", def.Stats.WalkSpeed)
	Overload.enable(char, def.Role == "Hunter")
	Movement.refresh(char)
	Overhead.attach(char, player)

	for _, key in ABILITY_KEYS do
		player:SetAttribute("CD_" .. key, nil)
	end

	-- No attacks or parry until its animations have loaded.
	Animations.prepare(humanoid, def.Preload or {})
	if char:GetAttribute("CharacterId") == def.Id then -- not switched meanwhile
		char:SetAttribute("AnimationsReady", true)
	end
end

-- Runs the character's own OnOverload each time it enters Overload.
local function watchOverload(player: Player, char: Model)
	char:GetAttributeChangedSignal("OverloadActive"):Connect(function()
		local onOverload = CharacterService.getDef(player).OnOverload
		local humanoid = char:FindFirstChildOfClass("Humanoid")
		if not onOverload or not humanoid or humanoid.Health <= 0 or not Overload.isImmune(char) then
			return
		end
		onOverload({
			character = char,
			humanoid = humanoid,
			playAnimation = function(clip)
				Animations.play(humanoid, clip.Animation, clip.PlaybackSpeed)
				return AnimationTiming.length(clip)
			end,
			lockMovement = function(seconds)
				Movement.lock(char, seconds)
			end,
		})
	end)
end

-- Plays the character's DeathAnimation, which needs its own body.
local function watchDeath(player: Player, char: Model)
	local humanoid = char:WaitForChild("Humanoid", 10)
	if not (humanoid and humanoid:IsA("Humanoid")) then
		return
	end
	humanoid.Died:Once(function()
		local def = CharacterService.getDef(player)
		if def.DeathAnimation and def.Rig and CharacterRig.matches(char, def) then
			Death.play(char, humanoid, def.DeathAnimation)
		end
	end)
end

-- The character the player gets with their next body (server/Round/Spawner);
-- nil = the default one, their own avatar.
function CharacterService.assign(player: Player, id: string?)
	player:SetAttribute("Character", id)
end

-- Switches the player's character. Returns false for an unknown id.
function CharacterService.set(player: Player, id: string): boolean
	local def = Registry.find(id)
	if not def then
		return false
	end
	player:SetAttribute("Character", def.Id)
	if player.Character then
		task.spawn(apply, player, player.Character)
	end
	return true
end

function CharacterService.init()
	for _, id in Registry.ids() do
		for _, animation in Registry.get(id).Preload or {} do
			task.spawn(AnimationTiming.preload, animation)
		end
	end

	local function watch(player: Player)
		player.CharacterAdded:Connect(function(char)
			watchOverload(player, char)
			task.spawn(watchDeath, player, char)
			apply(player, char)
		end)
		if player.Character then
			watchOverload(player, player.Character)
			task.spawn(watchDeath, player, player.Character)
			task.spawn(apply, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end

	Commands.register(CombatConfig.Debug.Commands.Char, function(player, args)
		local id = args[1] or ""
		local survivor = CombatConfig.Debug.SurvivorName
		if id == survivor and CharacterService.becomeSurvivor then
			print(`[Character] {player.Name} -> {id}`)
			CharacterService.becomeSurvivor(player)
		elseif CharacterService.set(player, id) then
			print(`[Character] {player.Name} -> {id}`)
		else
			print(`[Character] unknown "{id}". Available: {survivor}, {table.concat(Registry.ids(), ", ")}`)
		end
	end)
end

return CharacterService
