--!strict
-- M1 combo: the server picks the combo step and opens a melee window;
-- the client's hitbox reports targets into it (see Combat/Melee).
-- Characters with their own `Combo` hit partway through each animation, so
-- the server tells the client when to run its hitbox (M1Swing). Hits with a
-- Radius run on the server (Combat/AreaAttack).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.CombatConfig).M1
local Registry = require(ReplicatedStorage.Shared.CharacterRegistry)
local Types = require(ReplicatedStorage.Shared.CombatTypes)
local Animations = require(script.Parent.Parent.Combat.Animations)
local AnimationTiming = require(script.Parent.Parent.Combat.AnimationTiming)
local AimCheck = require(script.Parent.Parent.Combat.AimCheck)
local AreaAttack = require(script.Parent.Parent.Combat.AreaAttack)
local HitboxDebug = require(script.Parent.Parent.Combat.HitboxDebug)
local Melee = require(script.Parent.Parent.Combat.Melee)
local SoundFx = require(script.Parent.Parent.Combat.SoundFx)
local Status = require(script.Parent.Parent.Combat.Status)

local M1 = {}

type ComboState = {
	step: number, -- last hit done (0 = none)
	expiresAt: number, -- server time after which the next hit restarts the combo
	readyAt: number, -- server time when the next hit is allowed
	hand: number, -- which hand this combo started with (0 or 1)
}

local states: { [Player]: ComboState } = {}

local function getState(player: Player): ComboState
	local state = states[player]
	if not state then
		state = { step = 0, expiresAt = -math.huge, readyAt = 0, hand = 0 }
		states[player] = state
	end
	return state
end

local swingRemote: RemoteEvent

-- A hit's own Feedback, or else its combo's (false counts: it means none).
local function feedbackOf(own: Types.Feedback?, combo: Types.Feedback?): Types.Feedback?
	return if own ~= nil then own else combo
end

-- One hit of a character's own combo, `speed` times as fast as normal. Returns
-- how long until the next click counts, and how long the clip is.
local function swing(player: Player, char: Model, humanoid: Humanoid, seq: number, state: ComboState, combo: Types.ComboDef, speed: number, aim: Types.AimState?): (number, number)
	local hit = combo.Hits[state.step]
	local handIndex = (state.hand + state.step) % 2 + 1
	local hand = combo.Hands[handIndex]
	local source: any = if hit.Animation then hit else hand
	-- Everything below is timed from this, so it all speeds up together.
	local clip = {
		Animation = source.Animation,
		PlaybackSpeed = source.PlaybackSpeed * speed,
		FallbackLength = source.FallbackLength,
	}
	Animations.play(humanoid, clip.Animation, clip.PlaybackSpeed)
	SoundFx.play(char:FindFirstChild("HumanoidRootPart"), source.SoundId)
	local length = AnimationTiming.length(clip)
	local delay = AnimationTiming.at(clip, source.Marker, source.HitTime)
	-- Never before this hit has landed.
	local advance = math.max(length * hit.ComboAdvanceFraction, delay)
	local feedback = feedbackOf(hit.Feedback, combo.Feedback)

	if hit.Radius then
		AreaAttack.schedule(char, {
			Id = "M1",
			Damage = hit.Damage,
			Stun = hit.Stun,
			Knockback = hit.Knockback,
			Parryable = hit.Parryable,
			Radius = hit.Radius,
			Feedback = feedback,
		}, math.max(0, delay - combo.SmashHitLead))
		return advance, length
	end

	local punch = combo.Punch
	Melee.open(player, seq, {
		Id = "M1",
		Damage = hit.Damage,
		Stun = hit.Stun,
		Knockback = hit.Knockback,
		Parryable = punch.Parryable,
		Range = hand.Range,
		MaxTargets = punch.MaxTargets,
		Hitbox = hand.Hitbox,
		Cone = punch.Cone,
		Feedback = feedback,
	}, delay, aim)
	swingRemote:FireClient(player, seq, delay, handIndex)
	return advance, length
end

-- `look` is the camera's direction at the click, in free camera only.
local function onRequest(player: Player, seq: any, look: any)
	if typeof(seq) ~= "number" then
		return
	end
	local state = getState(player)
	local now = workspace:GetServerTimeNow()
	if now < state.readyAt - Config.ReadyTolerance then
		HitboxDebug.log(
			string.format("[M1] server refused %s's click: %.2f s too early", player.Name, state.readyAt - now)
		)
		return
	end

	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if not (char and humanoid) or humanoid.Health <= 0 or not Status.canAct(char) then
		HitboxDebug.log(`[M1] server refused {player.Name}'s click: dead, stunned, grabbing or still loading`)
		return
	end
	if player:GetAttribute("HeldItem") ~= nil then
		return -- an item is in the hand (server/Round/Items)
	end
	if player:GetAttribute("HeldWeapon") ~= nil then
		return -- a gun is (server/Round/Guns)
	end

	-- Pick the combo step. Too slow -> restart; after the finisher -> restart.
	local combo = Registry.get(player:GetAttribute("Character")).Combo
	local hitCount = if combo then #combo.Hits else #Config.Hits
	if now > state.expiresAt or state.step >= hitCount then
		local last = combo and combo.Hits[state.step]
		if last and not last.Animation and now <= state.expiresAt then
			-- The combo ended on a hand and goes straight on: use the other one.
			state.hand = (state.hand + state.step) % 2
		else
			state.hand = math.random(0, 1)
		end
		state.step = 0
	end
	state.step += 1

	local attackSpeed = (char:GetAttribute("Buff_AttackSpeed") :: number?) or 1 -- set by Buffs
	local resetTime = Config.ComboResetTime / attackSpeed

	if combo then
		local root = char:FindFirstChild("HumanoidRootPart")
		local aim = if root and root:IsA("BasePart")
			then AimCheck.start(player, char, root, combo.Hits[state.step].Aim or combo.Aim, look)
			else nil
		-- Paced by the clip, so it always plays out and matches the damage.
		local advance, length = swing(player, char, humanoid, seq, state, combo, attackSpeed, aim)
		state.readyAt = now + advance
		state.expiresAt = now + length + resetTime
		player:SetAttribute("M1ReadyAt", state.readyAt)
		-- So the client knows which hit comes next.
		player:SetAttribute("ComboStep", state.step)
		player:SetAttribute("ComboExpiresAt", state.expiresAt)
		return
	end
	state.expiresAt = now + resetTime

	local isFinisher = state.step == hitCount
	local cooldown = if isFinisher then Config.FinisherCooldown else Config.HitCooldown
	local cooldownMult = (char:GetAttribute("Buff_AttackCooldown") :: number?) or 1 -- set by Buffs
	state.readyAt = now + cooldown * cooldownMult / attackSpeed
	player:SetAttribute("M1ReadyAt", state.readyAt)

	local hit = Config.Hits[state.step] :: any
	Animations.play(humanoid, hit.Animation, attackSpeed)

	-- A whiff still advances the combo and uses the cooldown.
	Melee.open(player, seq, {
		Id = "M1",
		Damage = hit.Damage,
		Stun = hit.Stun,
		Knockback = hit.Knockback,
		Parryable = Config.Parryable,
		Range = Config.Range,
		MaxTargets = Config.MaxTargets,
		Hitbox = Config.Hitbox,
		Feedback = feedbackOf(hit.Feedback, Config.Feedback),
	})
end

function M1.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("M1Request") :: RemoteEvent
	remote.OnServerEvent:Connect(onRequest)
	swingRemote = ReplicatedStorage.Remotes:WaitForChild("M1Swing") :: RemoteEvent

	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			states[player] = nil -- fresh combo after respawn
			player:SetAttribute("M1ReadyAt", nil)
			player:SetAttribute("ComboStep", nil)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return M1
