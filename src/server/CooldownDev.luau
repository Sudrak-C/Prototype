--!strict
-- Dev command: /nocooldowns turns your ability (Q, E, R) and parry cooldowns
-- off or back on. AbilityService, Parry and client/AbilityInput read it from
-- the player attribute "NoCooldowns".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local Commands = require(script.Parent.Commands)

local CooldownDev = {}

local KEYS = { "Q", "E", "R", "F" }

function CooldownDev.init()
	Commands.register(CombatConfig.Debug.Commands.NoCooldowns, function(player)
		local off = player:GetAttribute("NoCooldowns") ~= true
		player:SetAttribute("NoCooldowns", if off then true else nil)
		if off then
			for _, key in KEYS do
				player:SetAttribute("CD_" .. key, nil) -- end the running ones too
			end
		end
		print(`[Cooldowns] {if off then "OFF" else "back ON"} for {player.Name}`)
	end)
end

return CooldownDev
