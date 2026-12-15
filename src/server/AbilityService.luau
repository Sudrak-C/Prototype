--!strict
-- Q / E / R requests. Validates key, character, cooldown, alive and not
-- stunned, starts the cooldown (player attribute CD_<key>, server time),
-- then runs the ability's Server function from its character file.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.CombatTypes)
local Buffs = require(script.Parent.Combat.Buffs)
local Grab = require(script.Parent.Combat.Grab)
local Melee = require(script.Parent.Combat.Melee)
local Status = require(script.Parent.Combat.Status)
local CharacterService = require(script.Parent.CharacterService)

local AbilityService = {}

local VALID_KEYS = { Q = true, E = true, R = true }

local function onRequest(player: Player, key: any, seq: any)
	if typeof(key) ~= "string" or not VALID_KEYS[key] or typeof(seq) ~= "number" then
		return
	end

	local def = CharacterService.getDef(player)
	local ability = (def.Abilities :: any)[key]
	if not ability or not ability.Server then
		return
	end
	if key == "R" and def.Role ~= "Hunter" then
		return -- ultimates are Hunter-only
	end

	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (char and humanoid and root and root:IsA("BasePart")) or humanoid.Health <= 0 then
		return
	end
	if Status.isStunned(char) or Status.isBusy(char) then
		return
	end

	local now = workspace:GetServerTimeNow()
	local cdKey = "CD_" .. key
	if now < ((player:GetAttribute(cdKey) :: number?) or 0) then
		return
	end
	if player:GetAttribute("NoCooldowns") ~= true then -- /nocooldowns
		player:SetAttribute(cdKey, now + ability.Cooldown)
	end

	local ctx: Types.ServerContext = {
		player = player,
		character = char,
		humanoid = humanoid,
		root = root,
		ability = ability,
		seq = seq,
		openAttack = function(attack)
			Melee.open(player, seq, attack)
		end,
		addBuff = function(id, mods, duration)
			Buffs.add(char, id, mods, duration)
		end,
		grab = function(grab)
			Grab.start(char, grab)
		end,
	}
	task.spawn(ability.Server, ctx)
end

function AbilityService.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AbilityRequest") :: RemoteEvent
	remote.OnServerEvent:Connect(onRequest)
end

return AbilityService
