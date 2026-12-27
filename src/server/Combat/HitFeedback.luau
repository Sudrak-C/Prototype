--!strict
-- Tells every client that a hit happened, so each can show it (client/HitFeedback:
-- flash, shake, sound, hit-stop, damage numbers). Only Damage.apply calls this, so
-- every attack, now and later, gets it without doing anything. Nothing is decided
-- here; what it looks like is in shared/HitFeedbackConfig.
-- Over the Effects remote, to everyone:
--   "Hit", attacker, target, dealt, attackId, feedback, killed
--   "Parried", parrier, attacker, attackId
-- `feedback` is the attack's Feedback field (a profile name, a table of overrides
-- or nil for Default). An attack with Feedback = false sends nothing. A profile with
-- Private is only told to the attacker and the target: the guns hit up to 17 times a
-- second, and everyone else has seen the shot already.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.HitFeedbackConfig)

local HitFeedback = {}

local warned: { [string]: boolean } = {}

-- Warns once per attack that names a profile that doesn't exist (the client then
-- uses Default).
local function check(feedback: any, source: string)
	local name = if type(feedback) == "table" then feedback.Profile else feedback
	if type(name) == "string" and not (Config.Profiles :: any)[name] and not warned[source] then
		warned[source] = true
		warn(`[HitFeedback] {source} uses the profile "{name}", which isn't in HitFeedbackConfig.Profiles`)
	end
end

local function remote(): RemoteEvent
	return ReplicatedStorage.Remotes.Effects :: RemoteEvent
end

function HitFeedback.hit(attacker: Model?, target: Model, dealt: number, source: string, feedback: any)
	if feedback == false then
		return
	end
	check(feedback, source)
	local humanoid = target:FindFirstChildOfClass("Humanoid")
	local killed = dealt > 0 and humanoid ~= nil and humanoid.Health <= 0
	local name = if type(feedback) == "table" then feedback.Profile else feedback
	local profile = if type(name) == "string" then (Config.Profiles :: any)[name] else nil
	if profile and profile.Private then
		for _, model in { attacker or target, target } do
			local player = Players:GetPlayerFromCharacter(model)
			if player and (model ~= target or attacker ~= target) then
				remote():FireClient(player, "Hit", attacker, target, dealt, source, feedback, killed)
			end
		end
		return
	end
	remote():FireAllClients("Hit", attacker, target, dealt, source, feedback, killed)
end

function HitFeedback.parried(parrier: Model, attacker: Model?, source: string)
	remote():FireAllClients("Parried", parrier, attacker, source)
end

return HitFeedback
