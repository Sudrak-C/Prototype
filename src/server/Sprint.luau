--!strict
-- Server-side sprint and stamina. The client only says "I want to sprint"
-- (SprintRequest true/false); the server drains/regens stamina and sets the
-- speed through Movement, so it stacks with buffs like Frenzy.
-- HUD reads player attributes Stamina, MaxStamina, Exhausted. The player attribute
-- BonusStamina (the Survivor's perks, server/Round/SurvivorKit) adds to the maximum.
-- There's no sprinting while an item is used (character attribute UsingItem) or while
-- the Survivor crouches (Crouching). Their moves (server/Round/SurvivorMoves) are paid
-- with spend(), and sprinting costs nothing during one.
-- The Survivor's own client sprints without waiting for this (client/SurvivorMovement). It
-- goes by the same rules, and stops if this side doesn't agree.
-- /staminainf (developers) turns your own endless stamina on or off, for every
-- character you play until you leave.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MatchConfig = require(ReplicatedStorage.Shared.MatchConfig)
local MoveRules = require(ReplicatedStorage.Shared.MoveRules)
local SurvivorMovementConfig = require(ReplicatedStorage.Shared.SurvivorMovementConfig)
local Movement = require(script.Parent.Combat.Movement)
local Status = require(script.Parent.Combat.Status)
local CharacterService = require(script.Parent.CharacterService)
local Commands = require(script.Parent.Commands)

type Settings = typeof(MatchConfig.Sprint)

type State = {
	settings: Settings,
	stamina: number,
	wants: boolean,
	sprinting: boolean,
	exhausted: boolean,
	lastDrain: number,
	sentStamina: number,
}

local Sprint = {}

local SEND_STEP = 2 -- only replicate stamina changes of at least this much

local states: { [Player]: State } = {}
local infinite: { [Player]: boolean } = {}

-- Defaults merged with the character's own `Sprint` overrides.
local function settingsFor(player: Player): Settings
	local merged = table.clone(MatchConfig.Sprint) :: any
	local def = CharacterService.getDef(player)
	local override = (def :: any).Sprint
	if type(override) == "table" then
		for key, value in override do
			merged[key] = value
		end
	end
	if def.Role == "Survivor" then
		merged.MaxStamina += (player:GetAttribute("BonusStamina") :: number?) or 0
		merged.SpeedMultiplier = SurvivorMovementConfig.Sprint.Speed / SurvivorMovementConfig.Walk.Speed
	end
	return merged
end

local function setSprinting(state: State, char: Model, on: boolean)
	if state.sprinting == on then
		return
	end
	state.sprinting = on
	char:SetAttribute("SprintMultiplier", if on then state.settings.SpeedMultiplier else nil)
	Movement.refresh(char)
end

local function reset(player: Player)
	local old = states[player]
	local settings = settingsFor(player)
	states[player] = {
		settings = settings,
		stamina = settings.MaxStamina,
		wants = if old then old.wants else false,
		sprinting = false,
		exhausted = false,
		lastDrain = -math.huge,
		sentStamina = settings.MaxStamina,
	}
	player:SetAttribute("MaxStamina", settings.MaxStamina)
	player:SetAttribute("Stamina", settings.MaxStamina)
	player:SetAttribute("Exhausted", nil)

	local char = player.Character
	if char then
		char:SetAttribute("SprintMultiplier", nil)
		Movement.refresh(char)
	end
end

-- The sprint's speed was changed while they play (the test panel).
function Sprint.refresh(player: Player)
	local s = states[player]
	local char = player.Character
	if s and char then
		s.settings = settingsFor(player)
		char:SetAttribute("SprintMultiplier", if s.sprinting then s.settings.SpeedMultiplier else nil)
		Movement.refresh(char)
	end
end

-- Gives stamina at once (an Adrenaline Shot), up to the maximum.
function Sprint.give(player: Player, amount: number)
	local s = states[player]
	if not s then
		return
	end
	s.stamina = math.min(s.settings.MaxStamina, s.stamina + amount)
	if s.exhausted and s.stamina >= s.settings.RefillMinimum then
		s.exhausted = false
		player:SetAttribute("Exhausted", nil)
	end
	s.sentStamina = s.stamina
	player:SetAttribute("Stamina", s.stamina)
end

-- Takes stamina for a move. False, and nothing taken, if there isn't enough.
function Sprint.spend(player: Player, amount: number): boolean
	local s = states[player]
	if not s or s.stamina < amount or (amount > 0 and s.exhausted) then
		return false
	end
	if amount > 0 and not infinite[player] then
		s.stamina -= amount
		s.lastDrain = os.clock()
		if s.stamina <= 0 then
			s.exhausted = true
			player:SetAttribute("Exhausted", true)
		end
		s.sentStamina = s.stamina
		player:SetAttribute("Stamina", s.stamina)
	end
	return true
end

-- A move that took the last of the stamina can still be finished.
local function isPaid(char: Model): boolean
	return MoveRules.PAID[char:GetAttribute(MoveRules.ATTRIBUTE)] == true
end

local function isAllowed(s: State, char: Model): boolean
	return s.wants
		and ((not s.exhausted and s.stamina > 0) or (isPaid(char) and s.sprinting))
		and not Status.isStunned(char)
		and char:GetAttribute("UsingItem") ~= true
		and char:GetAttribute("Crouching") ~= true
end

-- Starts or stops their sprint now, not in the next step: for what comes right after it
-- (a slide, a shot).
function Sprint.check(player: Player)
	local s, char = states[player], player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if s and char and humanoid and humanoid.Health > 0 then
		setSprinting(s, char, isAllowed(s, char))
	end
end

local function step(player: Player, s: State, dt: number, now: number)
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if not (char and humanoid) or humanoid.Health <= 0 then
		return
	end
	local cfg = s.settings

	local active = isAllowed(s, char)
	if infinite[player] then
		s.lastDrain = -math.huge -- stays full
	elseif isPaid(char) then
		s.lastDrain = now
	elseif active and humanoid.MoveDirection.Magnitude > 0.1 then
		s.stamina = math.max(0, s.stamina - cfg.DrainPerSecond * dt)
		s.lastDrain = now
		if s.stamina <= 0 then
			s.exhausted = true
			active = false
			player:SetAttribute("Exhausted", true)
		end
	elseif now - s.lastDrain >= cfg.RegenDelay and s.stamina < cfg.MaxStamina then
		s.stamina = math.min(cfg.MaxStamina, s.stamina + cfg.RegenPerSecond * dt)
		if s.exhausted and s.stamina >= cfg.RefillMinimum then
			s.exhausted = false
			player:SetAttribute("Exhausted", nil)
		end
	end

	setSprinting(s, char, active)

	local full = s.stamina == 0 or s.stamina == cfg.MaxStamina
	if math.abs(s.stamina - s.sentStamina) >= SEND_STEP or (full and s.stamina ~= s.sentStamina) then
		s.sentStamina = s.stamina
		player:SetAttribute("Stamina", s.stamina)
	end
end

function Sprint.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SprintRequest") :: RemoteEvent
	remote.OnServerEvent:Connect(function(player, want)
		local s = states[player]
		if s and typeof(want) == "boolean" then
			s.wants = want
			Sprint.check(player)
		end
	end)

	local function watch(player: Player)
		reset(player)
		player.CharacterAdded:Connect(function()
			reset(player)
		end)
		-- /char switches character without respawning.
		player:GetAttributeChangedSignal("Character"):Connect(function()
			reset(player)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		infinite[player] = nil
	end)

	Commands.register(MatchConfig.Commands.InfiniteStamina, function(player)
		local on = not infinite[player]
		infinite[player] = if on then true else nil
		if on then
			Sprint.give(player, math.huge) -- full, and no longer exhausted
		end
		print(`[Sprint] infinite stamina {if on then "on" else "off"} for {player.Name}`)
	end)

	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for player, s in states do
			step(player, s, dt, now)
		end
	end)
end

return Sprint
