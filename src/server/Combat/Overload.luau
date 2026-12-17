--!strict
-- Overload (Hunter only). Crowd control fills a meter; when full the model is
-- immune to all CC for a while, then the meter resets and briefly can't fill.
-- Called only from Damage.apply. State lives in model attributes so HUDs can
-- read it: OverloadEnabled, OverloadMeter, OverloadActive, OverloadEndsAt,
-- OverloadRecovering.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.CombatConfig).Overload
local Status = require(script.Parent.Status)

local Overload = {}

-- Bumped on every state change so old timers do nothing.
local tokens: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local function bump(model: Model): number
	local token = (tokens[model] or 0) + 1
	tokens[model] = token
	return token
end

function Overload.enable(model: Model, on: boolean)
	bump(model)
	model:SetAttribute("OverloadEnabled", if on then true else nil)
	model:SetAttribute("OverloadMeter", if on then 0 else nil)
	model:SetAttribute("OverloadActive", nil)
	model:SetAttribute("OverloadEndsAt", nil)
	model:SetAttribute("OverloadRecovering", nil)
end

function Overload.isImmune(model: Model): boolean
	return model:GetAttribute("OverloadActive") == true
end

local function finish(model: Model, token: number)
	if tokens[model] ~= token or not model.Parent then
		return
	end
	local recoveryToken = bump(model)
	model:SetAttribute("OverloadActive", nil)
	model:SetAttribute("OverloadEndsAt", nil)
	model:SetAttribute("OverloadMeter", 0)
	model:SetAttribute("OverloadRecovering", true)

	task.delay(Config.RecoveryTime, function()
		if tokens[model] == recoveryToken then
			model:SetAttribute("OverloadRecovering", nil)
		end
	end)
end

local function activate(model: Model)
	local token = bump(model)
	model:SetAttribute("OverloadMeter", Config.MaxMeter)
	model:SetAttribute("OverloadActive", true)
	model:SetAttribute("OverloadEndsAt", workspace:GetServerTimeNow() + Config.Duration)
	model:SetAttribute("OverloadRecovering", nil)
	Status.clearStun(model) -- immune from now on, including the current stun

	task.delay(Config.Duration, finish, model, token)
end

-- Record CC that was just applied to model.
function Overload.addCC(model: Model, stunSeconds: number, knockedBack: boolean, slowed: boolean)
	if model:GetAttribute("OverloadEnabled") ~= true then
		return
	end
	if model:GetAttribute("OverloadActive") == true or model:GetAttribute("OverloadRecovering") == true then
		return
	end

	local fill = stunSeconds * Config.StunFillPerSecond
		+ (if knockedBack then Config.KnockbackFill else 0)
		+ (if slowed then Config.SlowFill else 0)
	local meter = math.min(Config.MaxMeter, ((model:GetAttribute("OverloadMeter") :: number?) or 0) + fill)
	model:SetAttribute("OverloadMeter", meter)

	if meter >= Config.MaxMeter then
		activate(model)
	end
end

return Overload
