--!strict
-- What other server code may ask of the running round (server/Round).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Exits = require(script.Parent.Round.Exits)
local Roster = require(script.Parent.Round.Roster)

local RoundService = {}

-- Shows the open gate to this player only, with the EXIT marker: for `duration`
-- seconds, or until the round ends if nil. Returns false, and shows nothing, if no
-- gate is open yet or the player isn't in the round.
function RoundService.revealGateTo(player: Player, duration: number?): boolean
	local position = Exits.position()
	if not position or not Roster.of(player) then
		return false
	end
	local remote = ReplicatedStorage.Remotes:WaitForChild("RoundEvent") :: RemoteEvent
	remote:FireClient(player, "Exit", position, duration)
	return true
end

return RoundService
