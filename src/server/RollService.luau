--!strict
-- Picks who gets which role and entity, then has every client show it on the
-- roll screen. Players roll from their equipped roll lists (ShopService).
--   rollRound(players, wishes)  for a round (server/Round): real players get the
--                               roles first, and only entities that can be played
--   roll()                      for the dev command /roll: anyone gets anything
--   play(results)               shows it; duration(results) is how long that takes

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.RollConfig)
local Registry = require(ReplicatedStorage.Shared.CharacterRegistry)
local RoundConfig = require(ReplicatedStorage.Shared.RoundConfig)
local Commands = require(script.Parent.Commands)
local ShopService = require(script.Parent.ShopService)

-- What a real player got.
export type Assignment = { player: Player, role: RoundConfig.Role, entity: string? }

type Pile = "Protectors" | "Hunters"

local RollService = {}

local random = Random.new()

-- The players first, then (with `fill`) fakes until every role can be filled.
-- Player i is member i.
local function buildLobby(players: { Player }, fill: boolean): { Config.Member }
	local lobby: { Config.Member } = {}
	for _, player in players do
		local list = ShopService.GetState(player).RollList
		table.insert(lobby, {
			Name = player.DisplayName,
			UserId = player.UserId,
			Image = "",
			Fake = false,
			Protectors = table.clone(list.Protectors),
			Hunters = table.clone(list.Hunters),
		})
	end
	for _, fake in if fill then Config.FakeLobby else {} do
		if #lobby >= Config.ProtectorCount + 2 then
			break
		end
		table.insert(lobby, {
			Name = fake.Name,
			UserId = fake.FaceUserId or Config.FakeFace.UserId,
			Image = fake.FaceImage or Config.FakeFace.Image,
			Fake = true,
			Protectors = fake.Protectors,
			Hunters = fake.Hunters,
		})
	end
	return lobby
end

local function pickFrom(pile: { string }): string?
	return if #pile > 0 then pile[random:NextInteger(1, #pile)] else nil
end

-- For a real player in a round: one with a character to play it with.
local function pickPlayable(pile: { string }, kind: Pile): string
	local playable = {}
	for _, name in pile do
		if Registry.findByName(name) then
			table.insert(playable, name)
		end
	end
	return pickFrom(playable) or RoundConfig.FallbackEntities[kind]
end

-- `order` = the members, the Survivor first, then the Hunter, then Protectors.
local function deal(lobby: { Config.Member }, order: { number }, mustBePlayable: boolean): Config.Results
	local function entity(member: number, kind: Pile): string?
		local pile = (lobby[member] :: any)[kind]
		return if mustBePlayable and not lobby[member].Fake then pickPlayable(pile, kind) else pickFrom(pile)
	end
	local protectors: { Config.Pick } = {}
	for i = 3, math.min(#order, Config.ProtectorCount + 2) do
		table.insert(protectors, { Member = order[i], Entity = entity(order[i], "Protectors") })
	end
	return {
		Lobby = lobby,
		Survivor = { Member = order[1] },
		Hunter = { Member = order[2], Entity = entity(order[2], "Hunters") },
		Protectors = protectors,
	}
end

function RollService.roll(): Config.Results
	local lobby = buildLobby(Players:GetPlayers(), true)
	assert(#lobby >= 2, "the roll needs at least two lobby members (RollConfig.FakeLobby)")
	local order: { number } = {}
	for i = 1, #lobby do
		order[i] = i
	end
	random:Shuffle(order)
	return deal(lobby, order, false)
end

-- Who takes which place in deal()'s order: first whoever wished for a role, then
-- the other players at random into the first free places, then fakes.
local function seat(players: { Player }, members: number, wishes: { [Player]: RoundConfig.Role }): { number }
	local seats: { [number]: number } = {}
	local rest: { number } = {}
	for i, player in players do
		local wish = wishes[player]
		local place: number? = nil
		if wish == "Survivor" then
			place = 1
		elseif wish == "Hunter" then
			place = 2
		elseif wish == "Protector" then
			place = 3
			while seats[place :: number] do
				place = place :: number + 1
			end
		end
		if place and place <= members and not seats[place] then
			seats[place] = i
		else
			table.insert(rest, i)
		end
	end
	random:Shuffle(rest)
	for i = #players + 1, members do
		table.insert(rest, i) -- the fakes
	end
	local order: { number } = {}
	local nextFree = 1
	for place = 1, members do
		local taken = seats[place]
		if not taken then
			taken = rest[nextFree]
			nextFree += 1
		end
		order[place] = taken
	end
	return order
end

-- The roles of a round. Players who don't fit (more than RollConfig.ProtectorCount
-- + 2) are on the roll screen but get no assignment.
function RollService.rollRound(
	players: { Player },
	wishes: { [Player]: RoundConfig.Role }
): (Config.Results, { Assignment })
	local fill = RunService:IsStudio() or #players < 2
	local lobby = buildLobby(players, fill)
	local results = deal(lobby, seat(players, #lobby, wishes), true)

	local assignments: { Assignment } = {}
	local function assign(pick: Config.Pick, role: RoundConfig.Role)
		local player = players[pick.Member]
		if player then
			table.insert(assignments, { player = player, role = role, entity = pick.Entity })
		end
	end
	assign(results.Survivor, "Survivor")
	assign(results.Hunter, "Hunter")
	for _, pick in results.Protectors do
		assign(pick, "Protector")
	end
	return results, assignments
end

-- Seconds until the roll screen is gone on every client (client/RollScreen).
function RollService.duration(results: Config.Results): number
	local t = Config.Timing
	local settle = Config.Reel.SettleTime
	local saviors = #results.Protectors
	local saviorRoll = if saviors > 0 then t.ProtectorRoll + (saviors - 1) * t.ProtectorGap else 0
	return t.FadeIn
		+ t.FaceTimeout
		+ (t.SurvivorRoll + settle + t.AfterSurvivor)
		+ (saviorRoll + settle + t.AfterProtectors)
		+ (t.HunterRoll + settle + t.HunterHold + t.RevealFlash)
		+ (t.EndHold + t.FadeOut)
end

-- Shows the roll on every client.
function RollService.play(results: Config.Results)
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RollPlay") :: RemoteEvent
	remote:FireAllClients(results)
end

function RollService.init()
	Commands.register(Config.Command, function()
		local results = RollService.roll()
		RollService.play(results)

		local function describe(pick: Config.Pick): string
			local name = results.Lobby[pick.Member].Name
			return if pick.Entity then `{name} ({pick.Entity})` else name
		end
		local protectors = {}
		for i, pick in results.Protectors do
			protectors[i] = describe(pick)
		end
		print(
			`[Roll] Survivor: {describe(results.Survivor)} | Protectors: {table.concat(protectors, ", ")} | Hunter: {describe(results.Hunter)}`
		)
	end)
end

return RollService
