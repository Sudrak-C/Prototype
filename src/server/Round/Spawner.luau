--!strict
-- Makes every player's body: when they join, when they die and for the round.
-- Roblox's own respawning is off, so a dead Savior can wait for their turn.
-- Outside a round (or if the round doesn't want them) the dead come back after
-- Players.RespawnTime: in the lobby if there is one, else at a SpawnLocation.

local Players = game:GetService("Players")

local CharacterRig = require(script.Parent.Parent.CharacterRig)
local CharacterService = require(script.Parent.Parent.CharacterService)
local Map = require(script.Parent.Map)
local SurvivorBody = require(script.Parent.SurvivorBody)

local Spawner = {}

local BODY_TIMEOUT = 10 -- seconds to wait for a body to be ready

-- Set by the round: gets every death first, and returns true if it sees to the
-- respawn itself.
Spawner.onDied = nil :: ((player: Player) -> boolean)?

local loading: { [Player]: boolean } = {}
local mourned: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function now(): number
	return workspace:GetServerTimeNow()
end

-- `make` gives the player a new body, `id` is the character it's for. It ends up
-- standing on `floor`, if given.
local function replace(player: Player, id: string?, floor: CFrame?, make: (Player) -> ()): Model?
	while loading[player] do
		task.wait()
	end
	if not player.Parent then
		return nil
	end
	loading[player] = true
	CharacterService.assign(player, id)
	local wanted = CharacterService.getDef(player).Id
	local old = player.Character
	local ok, problem = pcall(make, player)
	if not ok then
		warn(`[Round] couldn't spawn {player.Name}: {problem}`)
	end

	-- CharacterService switches the avatar for the entity's own body, if it has
	-- one, and marks it.
	local body: Model? = nil
	local deadline = now() + BODY_TIMEOUT
	while ok and player.Parent and now() < deadline do
		local char = player.Character
		if char and char ~= old and char:GetAttribute("CharacterId") == wanted then
			body = char
			break
		end
		task.wait()
	end
	loading[player] = nil
	if body and floor then
		CharacterRig.standOn(body, floor)
	end
	return body
end

-- Gives the player a new body as character `id` (nil = their own avatar), stood
-- on `part` if given. Yields until it's there; nil if that didn't work.
function Spawner.spawn(player: Player, id: string?, part: BasePart?): Model?
	return replace(player, id, if part then Map.pointOn(part) else nil, player.LoadCharacterAsync)
end

-- The same, with the Survivor's R6 body. Without a `part` it's where they stand.
function Spawner.spawnSurvivor(player: Player, part: BasePart?): Model?
	local floor = if part then Map.pointOn(part) else nil
	return replace(player, nil, floor, function()
		if not SurvivorBody.give(player, floor) then
			player:LoadCharacterAsync() -- their normal avatar; it can't do the moves
		end
	end)
end

local function died(player: Player, char: Model)
	if mourned[char] or player.Character ~= char then
		return
	end
	mourned[char] = true
	local handler = Spawner.onDied
	if handler and handler(player) then
		return
	end
	task.wait(Players.RespawnTime)
	if player.Character == char and not loading[player] then
		Spawner.spawn(player, player:GetAttribute("Character") :: string?, Map.lobbySpawn())
	end
end

local function watch(player: Player)
	player.CharacterAdded:Connect(function(char)
		local humanoid = char:WaitForChild("Humanoid", BODY_TIMEOUT)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Once(function()
				died(player, char)
			end)
		end
	end)
	if not player.Character then
		task.spawn(Spawner.spawn, player, nil, Map.lobbySpawn())
	end
end

function Spawner.init()
	Players.CharacterAutoLoads = false
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		loading[player] = nil
	end)

	-- A body that fell out of the world loses its parts, and may not "die".
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				local char = player.Character
				if
					char
					and not loading[player]
					and char:GetAttribute("CharacterId") ~= nil
					and not char:FindFirstChild("HumanoidRootPart")
				then
					task.spawn(died, player, char)
				end
			end
		end
	end)
end

return Spawner
