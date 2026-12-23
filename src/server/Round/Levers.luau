--!strict
-- The levers: which spots have one, the Survivor pulling them, and the timing
-- checks. The client only says "pull this", "let go" and "pressed at this
-- time"; progress, zones and results are decided here. Numbers: RoundConfig.Levers.
--   LeverRequest (client -> server)   ("Pull", lever) | ("Release") | ("Press", checkId, time)
--   RoundEvent (server -> client)     "Check" (a check starts), "Verdict" (how it went)
--   lever attributes                  Progress (0 to 1), Done, Pulled

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RoundConfig = require(ReplicatedStorage.Shared.RoundConfig)
local Damage = require(script.Parent.Parent.Combat.Damage)
local Movement = require(script.Parent.Parent.Combat.Movement)
local Status = require(script.Parent.Parent.Combat.Status)
local Pings = require(script.Parent.Pings)
local Roster = require(script.Parent.Roster)
local SurvivorKit = require(script.Parent.SurvivorKit)

local Config = RoundConfig.Levers
local Names = RoundConfig.Map

type Lever = {
	model: Model,
	position: Vector3,
	progress: number,
	done: boolean,
	checksAt: { number }, -- the progress the remaining checks come at, in order
	handle: PVInstance?,
	handleRest: CFrame,
}

type Pull = {
	lever: Lever?, -- nil = only a test check (/skillcheck)
	char: Model,
	check: RoundConfig.Check?,
	nextCheckAt: number, -- no check before this server time
	unlock: () -> (),
}

local Levers = {}

local TAG = "RoundLever"
local ALMOST = 0.99 -- as far as a lever gets while a check is up
local LOCK_SECONDS = 600 -- the longest one pull can hold the Survivor in place

-- Set by the round.
Levers.canPull = nil :: ((player: Player) -> boolean)?
Levers.onDone = nil :: ((player: Player?, done: number, total: number) -> ())?

local levers: { Lever } = {}
local folder: Folder? = nil -- what they're in
local pulls: { [Player]: Pull } = {}
local nextCheckId = 0
local random = Random.new()
local remote: RemoteEvent

local function now(): number
	return workspace:GetServerTimeNow()
end

-- 2-3 moments in its progress, ChecksApart from each other.
local function planChecks(): { number }
	local count = random:NextInteger(Config.ChecksMin, Config.ChecksMax)
	local slack = math.max(Config.ChecksTo - Config.ChecksFrom - Config.ChecksApart * (count - 1), 0)
	local offsets = {}
	for i = 1, count do
		offsets[i] = random:NextNumber(0, slack)
	end
	table.sort(offsets)
	for i = 1, count do
		offsets[i] += Config.ChecksFrom + Config.ChecksApart * (i - 1)
	end
	return offsets
end

-- A simple lever, until there's a Model "Lever" in ReplicatedStorage. Its pivot
-- is on the floor, its front is where the Survivor stands.
local function buildPlaceholder(): Model
	local model = Instance.new("Model")
	local function part(name: string, size: Vector3, at: Vector3, color: Color3): Part
		local new = Instance.new("Part")
		new.Name = name
		new.Size = size
		new.Position = at
		new.Color = color
		new.Material = Enum.Material.Metal
		new.TopSurface = Enum.SurfaceType.Smooth
		new.BottomSurface = Enum.SurfaceType.Smooth
		new.Parent = model
		return new
	end
	local base = part("Base", Vector3.new(2.4, 2.6, 1.6), Vector3.new(0, 1.3, 0), Color3.fromRGB(58, 58, 58))
	base.PivotOffset = CFrame.new(0, -1.3, 0)
	local handle = part(Names.LeverHandle, Vector3.new(0.4, 3, 0.4), Vector3.new(0, 4.1, 0), Color3.fromRGB(190, 190, 190))
	handle.PivotOffset = CFrame.new(0, -1.5, 0)
	handle:PivotTo(CFrame.new(0, 2.6, 0) * CFrame.Angles(math.rad(Config.HandleTurn / 2), 0, 0))
	model.PrimaryPart = base
	return model
end

local function place(spot: BasePart, index: number, parent: Instance): Lever
	local template = ReplicatedStorage:FindFirstChild(Names.LeverModel)
	local model = if template and template:IsA("Model") then template:Clone() else buildPlaceholder()
	model.Name = "Lever" .. index
	local at = spot.CFrame * CFrame.new(0, -spot.Size.Y / 2, 0)
	model:PivotTo(at)
	for _, object in model:GetDescendants() do
		if object:IsA("BasePart") then
			object.Anchored = true
		end
	end
	model:SetAttribute("Progress", 0)
	model.Parent = parent
	CollectionService:AddTag(model, TAG)

	local handle = model:FindFirstChild(Names.LeverHandle, true)
	local pivoting = if handle and handle:IsA("PVInstance") then handle else nil
	return {
		model = model,
		position = at.Position,
		progress = 0,
		done = false,
		checksAt = planChecks(),
		handle = pivoting,
		handleRest = if pivoting then pivoting:GetPivot() else CFrame.identity,
	}
end

-- New levers on random spots, under `map`.
function Levers.place(map: Instance, spots: { BasePart })
	Levers.clear()
	local parent = Instance.new("Folder")
	parent.Name = "RoundLevers"
	parent.Parent = map
	folder = parent
	local order = table.clone(spots)
	random:Shuffle(order)
	for i = 1, math.min(Config.Count, #order) do
		levers[i] = place(order[i], i, parent)
	end
	ReplicatedStorage:SetAttribute("LeversTotal", #levers)
	ReplicatedStorage:SetAttribute("LeversDone", 0)
end

local function setProgress(lever: Lever, progress: number)
	lever.progress = math.clamp(progress, 0, 1)
	local shown = math.floor(lever.progress * 100) / 100
	if shown ~= lever.model:GetAttribute("Progress") then
		lever.model:SetAttribute("Progress", shown)
		if lever.handle then
			lever.handle:PivotTo(lever.handleRest * CFrame.Angles(-math.rad(Config.HandleTurn) * shown, 0, 0))
		end
	end
end

function Levers.doneCount(): number
	local count = 0
	for _, lever in levers do
		if lever.done then
			count += 1
		end
	end
	return count
end

local function finish(lever: Lever, player: Player?)
	if lever.done then
		return
	end
	lever.done = true
	setProgress(lever, 1)
	lever.model:SetAttribute("Done", true)
	local done = Levers.doneCount()
	ReplicatedStorage:SetAttribute("LeversDone", done)
	local member = Roster.of(player)
	if member then
		member.levers += 1
	end
	Pings.send("Small", lever.position)
	Pings.outlineSurvivor()
	if Levers.onDone then
		Levers.onDone(player, done, #levers)
	end
end

-- Ends a pull; the lever keeps its progress. A check that didn't get to its end
-- comes again.
function Levers.stop(player: Player)
	local pull = pulls[player]
	if not pull then
		return
	end
	pulls[player] = nil
	pull.unlock()
	player:SetAttribute("PullingLever", nil)
	local lever = pull.lever
	if lever then
		lever.model:SetAttribute("Pulled", nil)
		if pull.check then
			table.insert(lever.checksAt, 1, lever.progress)
		end
	end
end

function Levers.stopAll()
	for player in table.clone(pulls) do
		Levers.stop(player)
	end
end

function Levers.clear()
	Levers.stopAll()
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(levers)
	ReplicatedStorage:SetAttribute("LeversTotal", nil)
	ReplicatedStorage:SetAttribute("LeversDone", nil)
end

-- Every lever at once (/levers).
function Levers.finishAll()
	Levers.stopAll()
	for _, lever in levers do
		finish(lever, nil)
	end
end

local function hasSaviorNear(position: Vector3): boolean
	for _, member in Roster.all() do
		if member.role == "Protector" then
			local _, root = Roster.body(member)
			if root and (root.Position - position).Magnitude <= Config.SaviorRange then
				return true
			end
		end
	end
	return false
end

local function startCheck(player: Player, pull: Pull)
	local size = Config.ZoneSize * (SurvivorKit.perks(player).ZoneSize or 1)
	SurvivorKit.perkFired(player, "ZoneSize")
	local root = pull.char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and hasSaviorNear(root.Position) then
		size *= Config.SaviorZone
	end
	size = math.min(size, Config.ZoneMax)
	local center = math.clamp(random:NextNumber(Config.ZoneCenterMin, Config.ZoneCenterMax), size / 2, 1 - size / 2)
	local perfect = math.min(Config.PerfectSize, size)
	nextCheckId += 1
	local check: RoundConfig.Check = {
		Id = nextCheckId,
		StartsAt = now() + Config.CheckLead,
		Seconds = Config.NeedleSeconds,
		ZoneFrom = center - size / 2,
		ZoneTo = center + size / 2,
		PerfectFrom = center - perfect / 2,
		PerfectTo = center + perfect / 2,
	}
	pull.check = check
	remote:FireClient(player, "Check", check)
end

local function resolve(player: Player, pull: Pull, verdict: RoundConfig.Verdict)
	local check = pull.check
	if not check then
		return
	end
	pull.check = nil
	pull.nextCheckAt = now() + Config.CheckGap
	remote:FireClient(player, "Verdict", check.Id, verdict)
	local lever = pull.lever
	if not lever then
		Levers.stop(player)
		print(`[Round] {player.Name}'s test check: {verdict}`)
	elseif verdict == "Perfect" then
		setProgress(lever, lever.progress + Config.PerfectBonus)
	elseif verdict == "Good" then
		setProgress(lever, lever.progress + Config.GoodBonus)
	elseif verdict == "Miss" then
		setProgress(lever, lever.progress - Config.MissPenalty)
		Pings.send("Loud", lever.position)
		Pings.outlineSurvivor()
	end
end

-- Where the needle was at `at`, the time the client says it pressed. That may be
-- at most LatencyTolerance ago; anything older counts as that long ago.
local function judge(check: RoundConfig.Check, at: number): RoundConfig.Verdict?
	local time = math.clamp(at, now() - Config.LatencyTolerance, now())
	if time < check.StartsAt then
		return nil -- before the needle moved: doesn't count
	end
	local needle = (time - check.StartsAt) / check.Seconds
	local grace = Config.ZoneGrace
	if needle >= check.PerfectFrom - grace and needle <= check.PerfectTo + grace then
		return "Perfect"
	elseif needle >= check.ZoneFrom - grace and needle <= check.ZoneTo + grace then
		return "Good"
	end
	return "Miss"
end

local function press(player: Player, id: any, at: any)
	local pull = pulls[player]
	local check = pull and pull.check
	if not (pull and check) or id ~= check.Id or typeof(at) ~= "number" or at ~= at then
		return
	end
	local verdict = judge(check, at)
	if verdict then
		resolve(player, pull, verdict)
	end
end

-- Whether this body can be at this lever right now.
local function canHold(char: Model, lever: Lever): boolean
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	return humanoid ~= nil
		and humanoid.Health > 0
		and root ~= nil
		and root:IsA("BasePart")
		and char:IsDescendantOf(workspace)
		and not lever.done
		and not Status.isStunned(char)
		and not Status.isBusy(char)
		and char:GetAttribute("Held") ~= true
		and (root.Position - lever.position).Magnitude <= Config.Range + Config.RangeTolerance
end

local function pullLever(player: Player, model: any)
	local member = Roster.of(player)
	local char = player.Character
	if pulls[player] or not char or not member or member.role ~= "Survivor" then
		return
	end
	if not (Levers.canPull and Levers.canPull(player)) then
		return
	end
	for _, lever in levers do
		if lever.model == model and canHold(char, lever) then
			-- Held in place, so Space doesn't jump and letting go is the way out.
			pulls[player] = {
				lever = lever,
				char = char,
				check = nil,
				nextCheckAt = 0,
				unlock = Movement.lock(char, LOCK_SECONDS),
			}
			lever.model:SetAttribute("Pulled", true)
			player:SetAttribute("PullingLever", lever.model.Name)
			return
		end
	end
end

-- Letting go while the needle moves is a miss, so a bad one can't be dodged.
local function release(player: Player)
	local pull = pulls[player]
	if not (pull and pull.lever) then
		return
	end
	if pull.check and now() >= pull.check.StartsAt then
		resolve(player, pull, "Miss")
	end
	Levers.stop(player)
end

-- One check without a lever, for /skillcheck.
function Levers.test(player: Player)
	local char = player.Character
	if not char or pulls[player] then
		return
	end
	local pull: Pull =
		{ lever = nil, char = char, check = nil, nextCheckAt = 0, unlock = Movement.lock(char, LOCK_SECONDS) }
	pulls[player] = pull
	startCheck(player, pull)
end

-- The lever moves on, also during a check; but it can't be done before that
-- check is over.
local function advance(player: Player, pull: Pull, lever: Lever, dt: number)
	local progress = lever.progress + dt / Config.PullSeconds
	if pull.check then
		setProgress(lever, math.min(progress, ALMOST))
		return
	end
	setProgress(lever, progress)
	local nextAt = lever.checksAt[1]
	if lever.progress >= 1 then
		Levers.stop(player)
		finish(lever, player)
	elseif nextAt and lever.progress >= nextAt and now() >= pull.nextCheckAt then
		table.remove(lever.checksAt, 1)
		startCheck(player, pull)
	end
end

local function step(dt: number)
	for player, pull in table.clone(pulls) do
		local lever, check = pull.lever, pull.check
		if lever and (player.Character ~= pull.char or not canHold(pull.char, lever)) then
			Levers.stop(player)
			continue
		end
		if check and now() > check.StartsAt + check.Seconds + Config.LatencyTolerance then
			resolve(player, pull, "Miss") -- never pressed
		end
		if lever then
			advance(player, pull, lever, dt)
		end
	end
end

function Levers.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	remote = remotes:WaitForChild("RoundEvent") :: RemoteEvent
	local request = remotes:WaitForChild("LeverRequest") :: RemoteEvent
	request.OnServerEvent:Connect(function(player, kind, a, b)
		if kind == "Pull" then
			pullLever(player, a)
		elseif kind == "Release" then
			release(player)
		elseif kind == "Press" then
			press(player, a, b)
		end
	end)

	-- Getting hit lets go, without the penalty of a miss.
	Damage.onHit(function(_info, target)
		local player = Players:GetPlayerFromCharacter(target)
		if player and pulls[player] and pulls[player].lever then
			Levers.stop(player)
		end
	end)
	Players.PlayerRemoving:Connect(Levers.stop)
	RunService.Heartbeat:Connect(step)
end

return Levers
