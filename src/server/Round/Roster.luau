--!strict
-- Who is in the round: each player's role, entity and stats.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.RoundConfig)

export type Member = {
	player: Player,
	role: Config.Role,
	entity: string?, -- nil = their own avatar
	levers: number,
	damage: number,
	deaths: number,
	alive: number, -- seconds, up to the last death
	aliveSince: number?, -- server time; nil while dead
}

local Roster = {}

local members: { [Player]: Member } = {}

function Roster.add(player: Player, role: Config.Role, entity: string?)
	members[player] = {
		player = player,
		role = role,
		entity = entity,
		levers = 0,
		damage = 0,
		deaths = 0,
		alive = 0,
		aliveSince = nil,
	}
end

-- Tells everyone who is what. Kept back until the roll screen has shown it.
function Roster.reveal()
	for player, member in members do
		player:SetAttribute("RoundRole", member.role)
	end
end

function Roster.of(player: Player?): Member?
	return if player then members[player] else nil
end

-- A copy, so members may leave while it's gone through.
function Roster.all(): { Member }
	local list = {}
	for _, member in members do
		table.insert(list, member)
	end
	return list
end

-- The Survivor or the Hunter.
function Roster.find(role: Config.Role): Member?
	for _, member in members do
		if member.role == role then
			return member
		end
	end
	return nil
end

function Roster.remove(player: Player)
	members[player] = nil
	player:SetAttribute("RoundRole", nil)
	player:SetAttribute("RespawnAt", nil)
end

function Roster.clear()
	for player in table.clone(members) do
		Roster.remove(player)
	end
end

-- The character and root part of a living member, or nil.
function Roster.body(member: Member): (Model?, BasePart?)
	local char = member.player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if char and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return char, root
	end
	return nil, nil
end

function Roster.startedLiving(member: Member)
	member.aliveSince = workspace:GetServerTimeNow()
end

function Roster.stoppedLiving(member: Member)
	if member.aliveSince then
		member.alive += workspace:GetServerTimeNow() - member.aliveSince
		member.aliveSince = nil
	end
end

return Roster
