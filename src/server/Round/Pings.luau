--!strict
-- Marks on the Hunter's screen (RoundConfig.Pings): "Loud" at the exact place,
-- "Small" somewhere around it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.RoundConfig)
local Roster = require(script.Parent.Roster)

local Pings = {}

local random = Random.new()

function Pings.send(kind: "Loud" | "Small", position: Vector3)
	local hunter = Roster.find("Hunter")
	if not hunter then
		return
	end
	-- The client only gets the middle of the circle, never the real place.
	local radius = Config.Pings[kind].Radius * math.sqrt(random:NextNumber()) * 0.9
	local angle = random:NextNumber(0, 2 * math.pi)
	local shown = position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
	local remote = ReplicatedStorage.Remotes:WaitForChild("RoundEvent") :: RemoteEvent
	remote:FireClient(hunter.player, "Ping", kind, shown)
end

return Pings
