--!strict
-- Dev-only HUD helpers.
--   /fakecards              toggles four fake teammate cards (attribute "FakeCards")
--   /edges [blocky|smooth]  switches the panel edge style live (attribute "HudEdgeStyle")
-- The client reads these ReplicatedStorage attributes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchConfig = require(ReplicatedStorage.Shared.MatchConfig)
local UiConfig = require(ReplicatedStorage.Shared.UiConfig)
local Commands = require(script.Parent.Commands)

local HudDev = {}

function HudDev.init()
	Commands.register(MatchConfig.Commands.FakeCards, function()
		local on = ReplicatedStorage:GetAttribute("FakeCards") ~= true
		ReplicatedStorage:SetAttribute("FakeCards", on)
		print(`[HUD] fake cards {on and "ON" or "OFF"}`)
	end)

	Commands.register(MatchConfig.Commands.Edges, function(_player, args)
		local current = ReplicatedStorage:GetAttribute("HudEdgeStyle") or UiConfig.EdgeStyle
		local style = args[1]
		if style ~= "blocky" and style ~= "smooth" then
			style = if current == "blocky" then "smooth" else "blocky"
		end
		ReplicatedStorage:SetAttribute("HudEdgeStyle", style)
		print(`[HUD] edge style: {style}`)
	end)
end

return HudDev
