--!strict
-- What gives things away to the Hunter: marks on their screen only
-- (RoundConfig.Pings; "Loud" at the exact place, "Small" somewhere around it,
-- "Gate" on every gate) and the outline around the Survivor, who sees it too.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.RoundConfig)
local Roster = require(script.Parent.Roster)

local Pings = {}

local random = Random.new()

-- `seconds` if it's not the kind's own time.
function Pings.send(kind: "Loud" | "Small" | "Gate", position: Vector3, seconds: number?)
	local hunter = Roster.find("Hunter")
	if not hunter then
		return
	end
	-- The client only gets the middle of the circle, never the real place.
	local radius = Config.Pings[kind].Radius * math.sqrt(random:NextNumber()) * 0.9
	local angle = random:NextNumber(0, 2 * math.pi)
	local shown = position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
	local remote = ReplicatedStorage.Remotes:WaitForChild("RoundEvent") :: RemoteEvent
	remote:FireClient(hunter.player, "Ping", kind, shown, seconds)
end

function Pings.outlineSurvivor()
	local survivor = Roster.find("Survivor")
	local char = if survivor then (Roster.body(survivor)) else nil
	if not (survivor and char) then
		return
	end
	local remote = ReplicatedStorage.Remotes:WaitForChild("RoundEvent") :: RemoteEvent
	remote:FireClient(survivor.player, "Outline", char)
	local hunter = Roster.find("Hunter")
	if hunter then
		remote:FireClient(hunter.player, "Outline", char)
	end
end

return Pings
