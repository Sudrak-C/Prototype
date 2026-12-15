--!strict
-- Dev command: /anim <idle|walk|run|strafel|strafer|back> forces one movement
-- clip on your own character; /anim off goes back to normal.
-- Read by client/RigController through the character attribute "ForceAnim".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local Commands = require(script.Parent.Commands)

local AnimDev = {}

local CLIPS = {
	idle = "Idle",
	walk = "Walk",
	run = "Run",
	strafel = "StrafeLeft",
	strafer = "StrafeRight",
	back = "Back",
}

function AnimDev.init()
	Commands.register(CombatConfig.Debug.Commands.Anim, function(player, args)
		local char = player.Character
		if not char or char:GetAttribute("Rig") == nil then
			print("[Anim] your character has no custom rig. Try /char wendigo first")
			return
		end
		local word = args[1] or "off"
		local clip = CLIPS[word]
		if not clip and word ~= "off" then
			print("[Anim] usage: /anim idle | walk | run | strafel | strafer | back | off")
			return
		end
		char:SetAttribute("ForceAnim", clip)
		print(`[Anim] {clip or "off"}`)
	end)
end

return AnimDev
