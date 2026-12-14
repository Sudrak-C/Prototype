--!strict
-- Timed buffs on a character. The combined multipliers are mirrored to
-- attributes (Buff_Speed, Buff_Damage, Buff_AttackCooldown) which Movement,
-- Damage, M1 and the client read.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.CombatTypes)
local Movement = require(script.Parent.Movement)

type Buff = { mods: Types.BuffMods }

local Buffs = {}

local KEYS = { "Speed", "Damage", "AttackCooldown" }

local active: { [Model]: { [string]: Buff } } = setmetatable({}, { __mode = "k" }) :: any

local function recompute(model: Model)
	local list = active[model] or {}
	for _, key in KEYS do
		local product = 1
		for _, buff in list do
			product *= (buff.mods :: any)[key] or 1
		end
		model:SetAttribute("Buff_" .. key, if product ~= 1 then product else nil)
	end
	Movement.refresh(model)
end

-- Adds (or refreshes) buff `id` for `duration` seconds.
function Buffs.add(model: Model, id: string, mods: Types.BuffMods, duration: number)
	local list = active[model]
	if not list then
		list = {}
		active[model] = list
	end
	local buff: Buff = { mods = mods }
	list[id] = buff
	recompute(model)

	task.delay(duration, function()
		if list[id] == buff then
			list[id] = nil
			if model.Parent then
				recompute(model)
			end
		end
	end)
end

function Buffs.clear(model: Model)
	active[model] = nil
	recompute(model)
end

return Buffs
