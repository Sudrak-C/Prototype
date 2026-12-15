--!strict
-- Picks who gets which role and entity, then has every client show it on the
-- roll screen. Not part of a round yet: for now only the dev command /roll
-- uses it. The round loop can call:
--   local results = RollService.roll()
--   RollService.play(results)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.RollConfig)
local Commands = require(script.Parent.Commands)

local RollService = {}

local random = Random.new()

-- Real players first, then fakes until every role can be filled.
local function buildLobby(): { Config.Member }
	local lobby: { Config.Member } = {}
	for _, player in Players:GetPlayers() do
		table.insert(lobby, {
			Name = player.DisplayName,
			UserId = player.UserId,
			Image = "",
			Fake = false,
			Protectors = Config.RealPlayers.Protectors,
			Hunters = Config.RealPlayers.Hunters,
		})
	end
	for _, fake in Config.FakeLobby do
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

function RollService.roll(): Config.Results
	local lobby = buildLobby()
	assert(#lobby >= 2, "the roll needs at least two lobby members (RollConfig.FakeLobby)")

	local order: { number } = {}
	for i = 1, #lobby do
		order[i] = i
	end
	random:Shuffle(order)

	-- In a random order: first the Survivor, then the Hunter, then Protectors.
	local protectors: { Config.Pick } = {}
	for i = 3, math.min(#order, Config.ProtectorCount + 2) do
		table.insert(protectors, { Member = order[i], Entity = pickFrom(lobby[order[i]].Protectors) })
	end
	return {
		Lobby = lobby,
		Survivor = { Member = order[1] },
		Hunter = { Member = order[2], Entity = pickFrom(lobby[order[2]].Hunters) },
		Protectors = protectors,
	}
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
