--!strict
-- The round: Lobby -> Roll -> Prep -> Match -> Overtime -> End -> Lobby, over
-- and over. Everything is decided here on the server; clients follow the
-- attributes listed in shared/RoundConfig and the remote RoundEvent:
--   "Notice" (name, ...)       a message, RoundConfig.Text.Notices
--   "Ping" (kind, position)    a mark for the Hunter (Pings)
--   "Exit" (position, seconds?)   the open gate, for one player (RoundService)
--   "Outline" (survivor)       outline the Survivor, for the Hunter and themself (Pings)
--   "Check", "Verdict"         timing checks (Levers)
--   "Echo" (hunter, seconds)   Echo Sense: outline the Hunter
--   "Results" (data)           the results screen
-- and from a client: "Continue", to leave the results for the lobby early.
-- Parts: Roster (who's who, stats), Spawner (bodies), Map (markers), Levers,
-- Exits (the gates), Heli, SurvivorKit and Items (the loadout), SurvivorBody and
-- SurvivorMoves (the Survivor's R6 body and parkour), MapTest (/maptest),
-- ParkourTest (/parkour).
-- Without a Workspace.Map no round starts and the place works as it did before.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local Config = require(ReplicatedStorage.Shared.RoundConfig)
local Registry = require(ReplicatedStorage.Shared.CharacterRegistry)
local SurvivorMovementConfig = require(ReplicatedStorage.Shared.SurvivorMovementConfig)
local CharacterService = require(script.Parent.CharacterService)
local Commands = require(script.Parent.Commands)
local Damage = require(script.Parent.Combat.Damage)
local Movement = require(script.Parent.Combat.Movement)
local Status = require(script.Parent.Combat.Status)
local MatchTimer = require(script.Parent.MatchTimer)
local RollService = require(script.Parent.RollService)
local ShopService = require(script.Parent.ShopService)
local Exits = require(script.Exits)
local GunDev = require(script.GunDev)
local Heli = require(script.Heli)
local Levers = require(script.Levers)
local Map = require(script.Map)
local MapTest = require(script.MapTest)
local ParkourTest = require(script.ParkourTest)
local Pings = require(script.Pings)
local Roster = require(script.Roster)
local Spawner = require(script.Spawner)
local SurvivorKit = require(script.SurvivorKit)

local Round = {}

local PLAYING = { Prep = true, Match = true, Overtime = true }
local LOBBY_TICK = 0.5 -- seconds between looks at the map and the player count

local phase: Config.Phase = "Lobby"
local outcome: Config.Outcome? = nil -- set = the round is over
local settled: Config.Outcome? = nil -- how it will end, while the heli still flies off
local story: { line: string, detail: string? }? = nil -- how it ended, for the results screen
local roundId = 0 -- goes up with every round, so old respawns do nothing
local map: Map.Found? = nil
local startNow = false -- /round start
local held = false -- /round end: no new round on its own until /round start
local wishes: { [Player]: Config.Role } = {} -- /role, for the next round
local releaseHunter: (() -> ())? = nil
local remote: RemoteEvent

local function now(): number
	return workspace:GetServerTimeNow()
end

local function setPhase(new: Config.Phase, endsAt: number?)
	phase = new
	ReplicatedStorage:SetAttribute("RoundEndsAt", endsAt)
	ReplicatedStorage:SetAttribute("RoundPhase", new)
end

-- The match clock as the players see it: "3:12".
local function clock(): string
	local seconds = math.max(0, math.ceil(MatchTimer.remaining()))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- `line` is one of RoundConfig.Text.Results.Lines, `detail` what goes into it.
local function finish(how: Config.Outcome, line: string?, detail: string?)
	if outcome or phase == "Lobby" or phase == "End" then
		return
	elseif settled and how ~= settled and how ~= "Stopped" then
		return -- too late to change it
	end
	outcome = how
	story = { line = line or how, detail = detail }
end

-- Someone was killed: says when, in the words of the phase it happened in.
local function finishDeath(how: Config.Outcome)
	if phase == "Match" then
		finish(how, nil, clock())
	else
		finish(how, how .. phase)
	end
end

-- Waits until `endsAt`; returns false as soon as the round is over.
local function waitUntil(endsAt: number): boolean
	while not outcome and now() < endsAt do
		task.wait(Config.RoundTick)
	end
	return outcome == nil
end

local function pick(parts: { BasePart }): BasePart
	return parts[math.random(1, #parts)]
end

-- Frozen and out of reach until the match starts.
local function holdHunter(char: Model)
	local root = char:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local unlock = Movement.lock(char, Config.PrepSeconds * 2)
	root.Anchored = true
	Status.setBusy(char, true) -- no attacks, abilities or parry
	char:SetAttribute("Invulnerable", true)
	releaseHunter = function()
		releaseHunter = nil
		root.Anchored = false
		Status.setBusy(char, false)
		char:SetAttribute("Invulnerable", nil)
		unlock()
	end
end

-- Gives a member the body of their role at `spot`.
local function enter(member: Roster.Member, spot: BasePart)
	local player = member.player
	local id: string? = nil
	if member.role == "Survivor" then
		SurvivorKit.prepare(player)
	elseif member.entity then
		local def = Registry.findByName(member.entity)
		id = if def then def.Id else nil
	end
	local round = roundId
	local char = if member.role == "Survivor"
		then Spawner.spawnSurvivor(player, spot)
		else Spawner.spawn(player, id, spot)
	if not char or round ~= roundId or not PLAYING[phase] then
		return
	end
	Roster.startedLiving(member)
	if member.role == "Survivor" then
		SurvivorKit.apply(player, char)
	elseif member.role == "Hunter" and phase == "Prep" then
		holdHunter(char)
	end
end

local function respawnLater(member: Roster.Member)
	local waits = Config.RespawnSeconds
	local seconds = waits[math.min(member.deaths, #waits)]
	local player = member.player
	local round = roundId
	player:SetAttribute("RespawnAt", now() + seconds)
	task.delay(seconds, function()
		if round == roundId and PLAYING[phase] and map and Roster.of(player) == member then
			player:SetAttribute("RespawnAt", nil)
			enter(member, pick(map.saviorSpawns))
		end
	end)
end

-- Every death comes here first. True = the round sees to the respawn.
local function onDied(player: Player): boolean
	local member = Roster.of(player)
	if not member or not (PLAYING[phase] or phase == "End") then
		return false
	end
	Levers.stop(player)
	if PLAYING[phase] then
		Roster.stoppedLiving(member)
		member.deaths += 1
		if member.role == "Survivor" then
			finishDeath("SurvivorDied")
		elseif member.role == "Hunter" then
			finishDeath("HunterDied")
		elseif not outcome then
			respawnLater(member)
		end
	end
	return true -- everyone goes back to the lobby after the results
end

local function onLeft(player: Player)
	wishes[player] = nil
	local member = Roster.of(player)
	if not member then
		return
	end
	Roster.remove(player)
	if #Roster.all() == 0 then
		finish("Stopped")
	elseif member.role == "Survivor" then
		finish("SurvivorLeft")
	elseif member.role == "Hunter" then
		finish("HunterLeft")
	end
end

local function checkEscape()
	local survivor = Roster.find("Survivor")
	if survivor then
		local _, root = Roster.body(survivor)
		local exit = if root then Exits.usedBy(root.Position) else nil
		if exit and map then
			finish("Escaped", nil, Exits.label(map, exit))
		end
	end
end

-- A message for everyone in the round; the Hunter may get another one.
local function notifyAll(name: string, hunterName: string?)
	for _, member in Roster.all() do
		local hunting = member.role == "Hunter"
		remote:FireClient(member.player, "Notice", if hunting and hunterName then hunterName else name)
	end
end

local function onLeverDone(_player: Player?, done: number, total: number)
	for _, member in Roster.all() do
		if member.role ~= "Hunter" and done < total then
			remote:FireClient(member.player, "Notice", "LeverDone", done, total)
		end
	end

	local survivor = Roster.find("Survivor")
	local hunter = Roster.find("Hunter")
	local echo = if survivor then SurvivorKit.perks(survivor.player).EchoSeconds else nil
	local hunterChar = if hunter then (Roster.body(hunter)) else nil
	if survivor and echo and hunterChar then
		remote:FireClient(survivor.player, "Echo", hunterChar, echo)
		SurvivorKit.perkFired(survivor.player, "EchoSeconds")
	end

	-- A gate opens, but nobody is told which. The Hunter gets marks on all of them.
	if done >= total and map then
		Exits.open(map)
		for _, gate in map.gates do
			Pings.send("Gate", gate.zone.Position)
		end
		notifyAll("Exit", "ExitHunter")
	end
end

-- Waits in the lobby until a round can start, and returns its map.
local function lobby(): Map.Found
	setPhase("Lobby")
	MatchTimer.reset()
	local startsAt: number? = nil
	local warned: string? = nil
	while true do
		local found, problem = Map.find()
		local needed = if RunService:IsStudio() then Config.StudioMinPlayers else Config.MinPlayers
		local waiting: string? = nil
		if not found then
			waiting = "Map"
			if startNow then
				startNow = false
				warn(`[Round] can't start: {problem}. Build one (ROUND_SETUP.md) or use {Config.Commands.MapTest}`)
			elseif problem ~= warned and workspace:FindFirstChild(Config.Map.Name) then
				warned = problem
				warn(`[Round] the map isn't ready: {problem}`)
			end
		elseif startNow and #Players:GetPlayers() > 0 then
			startNow = false
			return found
		elseif held then
			waiting = "Held"
		elseif #Players:GetPlayers() < needed then
			waiting = "Players"
		end

		if waiting then
			startsAt = nil
		elseif not startsAt then
			startsAt = now() + Config.LobbySeconds
		elseif found and now() >= startsAt then
			return found
		end
		ReplicatedStorage:SetAttribute("RoundWaiting", waiting)
		ReplicatedStorage:SetAttribute("RoundEndsAt", startsAt)
		task.wait(LOBBY_TICK)
	end
end

-- The heli leaves, and how the round ends is settled: nothing that still happens
-- on the ground changes it.
local function flyAway(boarded: boolean)
	settled = if boarded then "Escaped" else "OutOfTime"
	if boarded then
		MatchTimer.set(Config.Heli.LiftOffDelay)
		notifyAll("HeliBoarded")
		if not waitUntil(now() + Config.Heli.LiftOffDelay) then
			return
		end
	else
		notifyAll("HeliLeft")
	end
	Heli.liftOff()
	waitUntil(now() + (if boarded then Config.Heli.FlightSeconds else Config.Heli.EmptySeconds))
	if boarded then
		finish("Escaped", "EscapedHeli")
	else
		finish("OutOfTime")
	end
end

-- Time's up: a heli waits somewhere for the Survivor. An open gate stays a way out.
local function overtime(found: Map.Found)
	Heli.arrive(found.root, found.extractions)
	MatchTimer.set(Config.Heli.WaitSeconds)
	MatchTimer.start() -- if /timer reset had stopped it
	setPhase("Overtime")
	for _, member in Roster.all() do
		remote:FireClient(member.player, "Notice", "Heli" .. member.role)
	end
	while not outcome and not Heli.isBoarded() and MatchTimer.remaining() > 0 do
		checkEscape()
		task.wait(Config.RoundTick)
	end
	if not outcome then
		flyAway(Heli.isBoarded())
	end
end

-- Roll, Prep, Match and Overtime. Returns once the round has an outcome.
local function play(found: Map.Found)
	local results, assignments = RollService.rollRound(Players:GetPlayers(), wishes)
	table.clear(wishes)
	for _, assignment in assignments do
		Roster.add(assignment.player, assignment.role, assignment.entity)
		-- So the ground is there when they spawn, with StreamingEnabled.
		task.spawn(pcall, assignment.player.RequestStreamAroundAsync, assignment.player, found.survivorSpawns[1].Position)
	end

	local rollEnds = now() + RollService.duration(results)
	setPhase("Roll", rollEnds)
	RollService.play(results)
	if not waitUntil(rollEnds) then
		return
	end

	Levers.place(found.root, found.leverSpots)
	Roster.reveal()
	local prepEnds = now() + Config.PrepSeconds
	setPhase("Prep", prepEnds)
	local savior = 0
	for _, member in Roster.all() do
		local spot
		if member.role == "Survivor" then
			spot = pick(found.survivorSpawns)
		elseif member.role == "Hunter" then
			spot = pick(found.hunterSpawns)
		else
			spot = found.saviorSpawns[savior % #found.saviorSpawns + 1]
			savior += 1
		end
		task.spawn(enter, member, spot)
		remote:FireClient(member.player, "Notice", "Prep" .. member.role, Config.Levers.Count)
	end
	if not waitUntil(prepEnds) then
		return
	end

	setPhase("Match")
	MatchTimer.reset()
	MatchTimer.start()
	if releaseHunter then
		releaseHunter()
	end
	remote:FireAllClients("Notice", "Match")
	while not outcome and MatchTimer.remaining() > 0 do
		checkEscape()
		task.wait(Config.RoundTick)
	end
	if not outcome then
		overtime(found)
	end
end

-- Stops a body where it is, for behind the results screen.
local function freeze(char: Model)
	char:SetAttribute("Invulnerable", true)
	Status.setBusy(char, true)
	local root = char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = true
	end
end

-- Takes someone out of the round and back to the lobby as themselves.
local function sendToLobby(player: Player)
	Roster.remove(player)
	SurvivorKit.clear(player)
	Heli.forget(player)
	task.spawn(Spawner.spawn, player, nil, Map.lobbySpawn())
end

-- The results screen: pays everyone and shows how it ended. Over early once
-- everybody who played has pressed CONTINUE.
local function showResults(how: Config.Outcome)
	local endsAt = now() + Config.EndSeconds
	setPhase("End", endsAt)
	MatchTimer.reset()
	Levers.stopAll()
	if releaseHunter then
		releaseHunter()
	end

	local winner = Config.Winners[how]
	local rows: { Config.ResultRow } = {}
	for _, member in Roster.all() do
		Roster.stoppedLiving(member)
		local char = member.player.Character
		if char then
			freeze(char)
		end
		member.player:SetAttribute("RespawnAt", nil)
		local won = winner ~= nil and (winner == "Hunter") == (member.role == "Hunter")
		local earned = 0
		if how ~= "Stopped" then
			earned = Config.Rewards.PerRound + (if won then Config.Rewards.WinBonus else 0)
			ShopService.AddMoney(member.player, earned)
		end
		table.insert(rows, {
			UserId = member.player.UserId,
			Name = member.player.DisplayName,
			Role = member.role,
			Entity = member.entity or "",
			Levers = member.levers,
			Damage = math.round(member.damage),
			Deaths = member.deaths,
			Alive = math.round(member.alive),
			Earned = earned,
			Won = won,
		})
	end
	local order = { Survivor = 1, Protector = 2, Hunter = 3 }
	table.sort(rows, function(a, b)
		return if a.Role ~= b.Role then order[a.Role] < order[b.Role] else a.Name < b.Name
	end)
	local data: Config.ResultsData = {
		Outcome = how,
		Line = if story then story.line else how,
		Detail = if story then story.detail else nil,
		EndsAt = endsAt,
		Rows = rows,
	}
	remote:FireAllClients("Results", data)
	while now() < endsAt and (#rows == 0 or #Roster.all() > 0) do
		task.wait(Config.RoundTick)
	end
end

-- Everyone back to the lobby as themselves, and the map as it was.
local function cleanUp()
	releaseHunter = nil
	for _, member in Roster.all() do
		sendToLobby(member.player)
	end
	Levers.clear()
	Exits.reset()
	Heli.clear()
	map = nil
end

local function run()
	while true do
		local found = lobby()
		roundId += 1
		outcome = nil
		settled = nil
		story = nil
		map = found
		local ok, problem = xpcall(play, debug.traceback, found)
		if not ok then
			warn(`[Round] {problem}`)
		end
		ok, problem = xpcall(showResults, debug.traceback, outcome or "Stopped" :: Config.Outcome)
		if not ok then
			warn(`[Round] {problem}`)
		end
		cleanUp()
	end
end

-- /char survivor: the R6 body with the loadout on, where they stand. Like any
-- /char it changes the body, not the role they have in a round.
local becoming: { [Player]: boolean } = {}

local function becomeSurvivor(player: Player)
	if becoming[player] then
		return
	end
	becoming[player] = true
	local ok, problem = pcall(function()
		local char = player.Character
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		local alive = humanoid ~= nil and humanoid.Health > 0
		Levers.stop(player)
		SurvivorKit.prepare(player)
		local body = Spawner.spawnSurvivor(player, if alive then nil else Map.lobbySpawn())
		if body then
			SurvivorKit.apply(player, body)
		end
	end)
	becoming[player] = nil
	if not ok then
		warn(`[Round] {problem}`)
	end
end

local ROLE_WORDS: { [string]: Config.Role } = { survivor = "Survivor", savior = "Protector", hunter = "Hunter" }

local function registerCommands()
	local names = Config.Commands
	Commands.register(names.Round, function(player, args)
		if args[1] == "start" then
			held = false
			startNow = phase == "Lobby"
			print(if startNow then `[Round] {player.Name} starts a round` else `[Round] one is already running ({phase})`)
		elseif args[1] == "end" then
			held = true
			startNow = false
			finish("Stopped")
			print(`[Round] {player.Name} stopped the rounds; {names.Round} start starts them again`)
		else
			print(`[Round] usage: {names.Round} start | {names.Round} end (now: {phase})`)
		end
	end)
	Commands.register(names.Role, function(player, args)
		local role = ROLE_WORDS[args[1] or ""]
		if role then
			wishes[player] = role
			print(`[Round] {player.Name} plays {args[1]} in the next round`)
		else
			print(`[Round] usage: {names.Role} survivor | savior | hunter`)
		end
	end)
	Commands.register(names.MapTest, function()
		if phase ~= "Lobby" then
			print(`[Round] {names.MapTest} only works between rounds ({names.Round} end)`)
			return
		end
		print(`[Round] {MapTest.toggle()}`)
		-- Everyone into the new lobby, or back out of the removed one.
		for _, other in Players:GetPlayers() do
			local id = other:GetAttribute("Character") :: string?
			task.spawn(Spawner.spawn, other, id, Map.lobbySpawn())
		end
	end)
	Commands.register(SurvivorMovementConfig.Course.Command, function(player)
		print(`[Round] {ParkourTest.toggle(player)}`)
	end)
	Commands.register(names.SkillCheck, function(player)
		Levers.test(player)
	end)
	Commands.register(names.Levers, function()
		if phase == "Match" or phase == "Overtime" then
			Levers.finishAll()
		else
			print(`[Round] {names.Levers} works during the match (now: {phase})`)
		end
	end)
	Commands.register(names.Items, function(player)
		if SurvivorKit.refill(player) then
			print(`[Round] {player.Name}'s items are refilled`)
		else
			local debugging = CombatConfig.Debug
			print(`[Round] no loadout on: type {debugging.Commands.Char} {debugging.SurvivorName} first`)
		end
	end)
	Commands.register(names.Hurt, function(player, args)
		local amount = tonumber(args[1])
		local char = player.Character
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		if not (amount and amount > 0) then
			print(`[Round] usage: {names.Hurt} <amount>`)
		elseif humanoid then
			local dealt = Damage.apply({ target = humanoid, amount = amount, source = "Hurt", parryable = false })
			print(string.format("[Round] %s took %.1f damage", player.Name, dealt))
		end
	end)
	Commands.register(names.Heli, function()
		if phase == "Match" then
			MatchTimer.set(0) -- which is when it comes
		else
			print(`[Round] {names.Heli} works during the match, before the heli is there (now: {phase})`)
		end
	end)
end

function Round.init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RoundEvent") :: RemoteEvent

	remote.OnServerEvent:Connect(function(player, kind)
		if kind == "Continue" and phase == "End" and Roster.of(player) then
			sendToLobby(player)
		end
	end)

	Levers.canPull = function()
		return (phase == "Match" or phase == "Overtime") and outcome == nil
	end
	Levers.onDone = onLeverDone
	Heli.canBoard = function()
		return phase == "Overtime" and outcome == nil and settled == nil
	end
	Heli.onBoarded = function()
		settled = "Escaped"
	end
	Spawner.onDied = onDied
	CharacterService.becomeSurvivor = becomeSurvivor
	Damage.onHit(function(info, _target, dealt)
		local player = if info.attacker then Players:GetPlayerFromCharacter(info.attacker) else nil
		local member = Roster.of(player)
		if member and PLAYING[phase] then
			member.damage += dealt
		end
	end)
	Players.PlayerRemoving:Connect(onLeft)

	Levers.init()
	Heli.init()
	SurvivorKit.init()
	GunDev.init()
	Spawner.init()
	registerCommands()
	task.spawn(run)
end

return Round
