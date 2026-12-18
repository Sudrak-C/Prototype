--!strict
-- Q / E / R requests. Validates key, character, cooldown, alive and not
-- stunned, starts the cooldown (player attribute CD_<key>, server time),
-- then runs the ability's Server function from its character file.
-- AbilityRequest(key, seq, nil, true) means the key of a held ability was let go
-- (Combat/Channel.release).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.CombatConfig).Abilities
local Types = require(ReplicatedStorage.Shared.CombatTypes)
local AimCheck = require(script.Parent.Combat.AimCheck)
local AreaAttack = require(script.Parent.Combat.AreaAttack)
local Buffs = require(script.Parent.Combat.Buffs)
local Cast = require(script.Parent.Combat.Cast)
local Channel = require(script.Parent.Combat.Channel)
local Grab = require(script.Parent.Combat.Grab)
local HitboxDebug = require(script.Parent.Combat.HitboxDebug)
local Melee = require(script.Parent.Combat.Melee)
local Status = require(script.Parent.Combat.Status)
local CharacterService = require(script.Parent.CharacterService)

local AbilityService = {}

local VALID_KEYS = { Q = true, E = true, R = true }

-- `look` is the camera's direction at the key press, for abilities with `Aim`.
local function onRequest(player: Player, key: any, seq: any, look: any, isRelease: any)
	if typeof(key) ~= "string" or not VALID_KEYS[key] or typeof(seq) ~= "number" then
		return
	end
	if isRelease == true then
		Channel.release(player, seq) -- only the channel this player started with seq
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
	if not Status.canAct(char) then
		HitboxDebug.log(`[{ability.Name}] server refused {player.Name}: stunned, busy or still loading`)
		return
	end

	local now = workspace:GetServerTimeNow()
	local cdKey = "CD_" .. key
	local early = ((player:GetAttribute(cdKey) :: number?) or 0) - now
	if early > Config.ReadyTolerance then
		HitboxDebug.log(string.format("[%s] server refused %s: %.2f s too early", ability.Name, player.Name, early))
		return
	end
	if player:GetAttribute("NoCooldowns") ~= true then -- /nocooldowns
		player:SetAttribute(cdKey, now + ability.Cooldown)
	end

	local aim = AimCheck.start(player, char, root, ability.Aim, look)
	local ctx: Types.ServerContext = {
		player = player,
		character = char,
		humanoid = humanoid,
		root = root,
		ability = ability,
		seq = seq,
		openAttack = function(attack)
			Melee.open(player, seq, attack, nil, aim)
		end,
		addBuff = function(id, mods, duration)
			Buffs.add(char, id, mods, duration)
		end,
		grab = function(grab)
			Grab.start(char, grab, aim)
		end,
		cast = function(cast, onHit)
			Cast.start(char, humanoid, root, cast, onHit)
		end,
		hitArea = function(attack)
			AreaAttack.schedule(char, attack, 0)
		end,
		channel = function(cast, attack)
			local hold = if ability.Hold
				then { player = player, seq = seq, minTime = ability.MinHoldTime or 0 }
				else nil
			Channel.start(char, humanoid, root, cast, attack, ability.Distortion, aim, hold)
		end,
	}
	task.spawn(ability.Server, ctx)
end

function AbilityService.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AbilityRequest") :: RemoteEvent
	remote.OnServerEvent:Connect(onRequest)
end

return AbilityService
