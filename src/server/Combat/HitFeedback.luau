--!strict
-- Tells every client that a hit happened, so each can show it (client/HitFeedback:
-- flash, shake, sound, hit-stop, damage numbers). Only Damage.apply calls this, so
-- every attack, now and later, gets it without doing anything. Nothing is decided
-- here; what it looks like is in shared/HitFeedbackConfig.
-- Over the Effects remote, to everyone:
--   "Hit", attacker, target, dealt, attackId, feedback
--   "Parried", parrier, attacker, attackId
-- `feedback` is the attack's Feedback field (a profile name, a table of overrides
-- or nil for Default). An attack with Feedback = false sends nothing.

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
	remote():FireAllClients("Hit", attacker, target, dealt, source, feedback)
end

function HitFeedback.parried(parrier: Model, attacker: Model?, source: string)
	remote():FireAllClients("Parried", parrier, attacker, source)
end

return HitFeedback
