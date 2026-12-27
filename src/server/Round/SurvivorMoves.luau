--!strict
-- The Survivor's crouch, crawl and parkour, checked. Their own client starts a move at once
-- (client/SurvivorMovement) and says so here; this makes sure it was allowed, takes
-- the stamina, and cancels it if not. It also ends every move when something else
-- happens to them (MoveRules.isBlocked), and sets the character attribute MoveState.
-- Numbers: shared/SurvivorMovementConfig.
--   MoveRequest (client -> server)   ("Start", id, move, wallPoint?, wallNormal?)
--                                    ("End", id) | ("Posture", "Stand" | "Crouch" | "Crawl")
--   MoveRequest (server -> client)   ("Cancel", id)
--   character attributes             MoveState; Crouching (also in a crawl: no sprinting,
--                                    server/Sprint); Crawling; Leaping (a slide jump)
-- Whether there's room to stand up is only checked by the client: standing in a gap that's
-- too low gives nobody anything.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.SurvivorMovementConfig)
local MoveRules = require(ReplicatedStorage.Shared.MoveRules)
local Movement = require(script.Parent.Parent.Combat.Movement)
local Sprint = require(script.Parent.Parent.Sprint)

type Mover = {
	player: Player,
	char: Model,
	humanoid: Humanoid,
	root: BasePart,
	cast: MoveRules.Cast,
	castWide: MoveRules.Cast,
	castRoom: MoveRules.Cast,
	posture: MoveRules.Posture,
	settledAt: number?, -- when they're all the way down or up; nil = they are
	move: string?, -- what they're doing now...
	id: number, -- ...the client's number for it...
	endsAt: number, -- ...and when it has to be over
	last: string?, -- the move before
	lastEndedAt: number,
	sprintedAt: number,
	wallMoveAt: number, -- when the last move on a wall began
	readyAt: { [string]: number },
	used: { MoveRules.Wall }, -- since they last landed
	wallJumps: number,
}

local SurvivorMoves = {}

local LIMITS = Config.Server
local STAND_HEIGHT = 3 -- from an R6 body's middle to the floor
local WIDE = 0.9 -- so standing on an edge counts as well

local function longestVault(): number
	local vault = Config.Vault
	return math.max(vault.Low.BusySeconds, vault.Medium.BusySeconds, vault.High.BusySeconds)
end

-- Sprinting: only out of a sprint. After: only out of this move. Wall: needs a wall.
-- Lock: also starts the cooldown of these.
type Rule = {
	Cost: number,
	Enabled: boolean,
	Seconds: number,
	Cooldown: number,
	Sprinting: boolean?,
	After: string?,
	Wall: boolean?,
	Lock: { [string]: number }?,
}
local RULES: { [string]: Rule } = {
	Slide = {
		Cost = Config.Slide.Cost,
		Enabled = Config.Slide.Enabled,
		Seconds = Config.Slide.Seconds,
		Cooldown = Config.Slide.Cooldown,
		Sprinting = true,
	},
	SlideJump = {
		Cost = Config.SlideJump.Cost,
		Enabled = Config.SlideJump.Enabled,
		Seconds = Config.SlideJump.AirTime, -- until they land; other moves may cut it short
		Cooldown = 0,
		After = "Slide",
		Lock = { Slide = Config.SlideJump.SlideCooldown },
	},
	Vault = {
		Cost = Config.Vault.Cost,
		Enabled = Config.Vault.Enabled,
		Seconds = longestVault(),
		Cooldown = Config.Vault.Cooldown,
		Sprinting = true,
	},
	WallRun = {
		Cost = Config.WallRun.Cost,
		Enabled = Config.WallRun.Enabled,
		Seconds = Config.WallRun.Seconds,
		Cooldown = Config.WallRun.Cooldown,
		Sprinting = true,
		Wall = true,
	},
	WallRunJump = {
		Cost = Config.WallRunJump.Cost,
		Enabled = Config.WallRunJump.Enabled,
		Seconds = Config.WallRunJump.BusySeconds,
		Cooldown = 0,
		After = "WallRun",
	},
	WallJump = {
		Cost = Config.WallJump.Cost,
		Enabled = Config.WallJump.Enabled,
		Seconds = Config.WallJump.BusySeconds,
		Cooldown = Config.WallJump.BusySeconds,
		Wall = true,
		Lock = { Vault = Config.WallJump.VaultLock },
	},
}

local movers: { [Player]: Mover } = {}
local remote: RemoteEvent

local function slowDown(mover: Mover)
	local speed: number? = nil
	if mover.settledAt then
		speed = Config.Crawl.SpeedMeanwhile
	elseif mover.posture ~= "Stand" then
		speed = if mover.posture == "Crawl" then Config.Crawl.Speed else Config.Crouch.Speed
	end
	Movement.slow(mover.char, if speed then speed / Config.Walk.Speed else nil, "CrouchSlow")
end

local function setPosture(mover: Mover, posture: MoveRules.Posture)
	local last = mover.posture
	if last == posture then
		return
	end
	mover.posture = posture
	mover.settledAt = nil
	if posture == "Crawl" then
		mover.settledAt = os.clock() + Config.Crawl.DownSeconds
	elseif last == "Crawl" and posture == "Crouch" then
		mover.settledAt = os.clock() + Config.Crawl.UpSeconds
	end
	mover.char:SetAttribute("Crawling", if posture == "Crawl" then true else nil)
	mover.char:SetAttribute("Crouching", if posture ~= "Stand" then true else nil)
	slowDown(mover)
end

-- The speeds were changed while they play (the test panel).
function SurvivorMoves.refresh(player: Player)
	local mover = movers[player]
	if mover then
		slowDown(mover)
	end
end

local function finish(mover: Mover)
	if mover.move then
		mover.last = mover.move
		mover.lastEndedAt = os.clock()
		mover.move = nil
	end
end

local function publish(mover: Mover, blocked: boolean)
	local sprinting = MoveRules.isSprinting(mover.char, mover.humanoid)
	local state = MoveRules.stateOf(blocked, mover.move, mover.posture, sprinting)
	if mover.char:GetAttribute(MoveRules.ATTRIBUTE) ~= state then
		mover.char:SetAttribute(MoveRules.ATTRIBUTE, state)
	end
	local leaping = if mover.move == "SlideJump" then true else nil
	if mover.char:GetAttribute(MoveRules.LEAPING) ~= leaping then
		mover.char:SetAttribute(MoveRules.LEAPING, leaping)
	end
end

-- The wall the client says it's at, as the server finds it there.
local function findWall(mover: Mover, point: any, normal: any): MoveRules.Wall?
	if typeof(point) ~= "Vector3" or typeof(normal) ~= "Vector3" then
		return nil
	end
	local claimed = MoveRules.wall(point, normal)
	-- Written so that NaN fails.
	if not claimed or not ((point - mover.root.Position).Magnitude <= LIMITS.WallReach) then
		return nil
	end
	local hit = mover.cast(point + claimed.normal, claimed.normal * -2)
	return if hit then MoveRules.wall(hit.Position, hit.Normal) else nil
end

local function tryStart(mover: Mover, id: number, name: string, point: any, normal: any): boolean
	local rule = RULES[name]
	local now = os.clock()
	local late = LIMITS.Tolerance
	if not rule or not rule.Enabled or MoveRules.isBlocked(mover.player, mover.char) then
		return false
	elseif now < (mover.readyAt[name] or 0) - late then
		return false
	elseif rule.Sprinting and now - mover.sprintedAt > late then
		return false
	elseif rule.After then
		if mover.move ~= rule.After and not (mover.last == rule.After and now - mover.lastEndedAt <= late) then
			return false
		end
	elseif mover.move and mover.endsAt - now > late * 2 then
		return false -- still in the middle of another one
	end

	local wall: MoveRules.Wall? = nil
	if rule.Wall then
		wall = findWall(mover, point, normal)
		if not wall then
			return false
		elseif name == "WallRun" and MoveRules.isUsed(wall, mover.used) then
			return false
		elseif name == "WallJump" and mover.wallJumps >= Config.WallJump.Max then
			return false
		end
	end
	if not Sprint.spend(mover.player, rule.Cost) then
		return false
	end

	if name == "WallRun" and wall then
		table.insert(mover.used, wall)
	elseif name == "WallJump" then
		mover.wallJumps += 1
	end
	if rule.Wall or rule.After == "WallRun" then
		mover.wallMoveAt = now
	end
	finish(mover)
	setPosture(mover, "Stand")
	mover.move, mover.id = name, id
	mover.endsAt = now + rule.Seconds + late
	mover.readyAt[name] = now + rule.Cooldown
	for other, seconds in rule.Lock or {} :: { [string]: number } do
		mover.readyAt[other] = math.max(mover.readyAt[other] or 0, now + seconds)
	end
	if rule.After then
		mover.last = nil -- one jump for each
	end
	return true
end

local function hasLanded(mover: Mover): boolean
	if os.clock() - mover.wallMoveAt < LIMITS.Tolerance * 2 or mover.move == "WallRun" then
		return false -- the server sees them a moment late
	end
	local down = STAND_HEIGHT + LIMITS.GroundSlack
	local from = mover.root.Position
	if mover.cast(from, Vector3.new(0, -down, 0)) then
		return true
	end
	local hit = mover.castWide(from, Vector3.new(0, WIDE - down, 0))
	return hit ~= nil and hit.Normal.Y > 0.5
end

local function step()
	for player, mover in movers do
		if player.Character ~= mover.char or not mover.root:IsDescendantOf(workspace) then
			movers[player] = nil
			continue
		end
		local now = os.clock()
		local blocked = MoveRules.isBlocked(player, mover.char)
		if blocked then
			if mover.move then
				remote:FireClient(player, "Cancel", mover.id)
				finish(mover)
			end
			setPosture(mover, "Stand")
		elseif mover.move and now >= mover.endsAt then
			finish(mover)
		end
		if mover.settledAt and now >= mover.settledAt then
			mover.settledAt = nil
			slowDown(mover)
		end
		if MoveRules.isSprinting(mover.char, mover.humanoid) then
			mover.sprintedAt = now
		end
		if (mover.wallJumps > 0 or #mover.used > 0) and hasLanded(mover) then
			mover.wallJumps = 0
			table.clear(mover.used)
		end
		publish(mover, blocked)
	end
end

-- From now on this body, one of SurvivorBody's, can use the moves.
function SurvivorMoves.attach(player: Player, char: Model)
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if not (MoveRules.isSurvivorBody(char) and humanoid and root and root:IsA("BasePart")) then
		return
	end
	movers[player] = {
		player = player,
		char = char,
		humanoid = humanoid,
		root = root,
		cast = MoveRules.caster(char),
		castWide = MoveRules.caster(char, WIDE),
		castRoom = MoveRules.caster(char, Config.Posture.RoomRadius),
		posture = "Stand",
		settledAt = nil,
		move = nil,
		id = 0,
		endsAt = 0,
		last = nil,
		lastEndedAt = -math.huge,
		sprintedAt = -math.huge,
		wallMoveAt = -math.huge,
		readyAt = {},
		used = {},
		wallJumps = 0,
	}
end

function SurvivorMoves.init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MoveRequest") :: RemoteEvent
	remote.OnServerEvent:Connect(function(player, kind, what, name, point, normal)
		local mover = movers[player]
		if not mover then
			if kind == "Start" then
				remote:FireClient(player, "Cancel", what)
			end
		elseif kind == "Start" and typeof(what) == "number" and typeof(name) == "string" then
			if tryStart(mover, what, name, point, normal) then
				publish(mover, false)
			else
				remote:FireClient(player, "Cancel", what)
			end
		elseif kind == "End" and what == mover.id then
			finish(mover)
		elseif kind == "Posture" then
			if what == "Stand" then
				setPosture(mover, "Stand")
			elseif what == "Crouch" or what == "Crawl" then
				local settings = if what == "Crawl" then Config.Crawl else Config.Crouch
				-- (Out of a crawl they always get back up through the crouch.)
				local allowed = settings.Enabled or mover.posture == "Crawl"
				if allowed and not mover.move and not MoveRules.isBlocked(player, mover.char) then
					setPosture(mover, what)
				end
			end
		end
	end)
	-- Pressing sprint stands up out of a crouch, where there's room.
	Sprint.onPress = function(player)
		local mover = movers[player]
		if
			mover
			and mover.posture == "Crouch"
			and MoveRules.hasRoom(mover.castRoom, mover.root.Position, Config.Posture.StandRoom)
		then
			setPosture(mover, "Stand")
		end
	end
	RunService.Heartbeat:Connect(step)
	Players.PlayerRemoving:Connect(function(player)
		movers[player] = nil
	end)
end

return SurvivorMoves
