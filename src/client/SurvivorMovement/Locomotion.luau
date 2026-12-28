--!strict
-- The Survivor's animations between the parkour moves: standing, walking, sprinting,
-- crouching, crawling, climbing, jumping, falling and landing. Which clip follows which,
-- how they blend and how fast they play is copied from the file the clips are from
-- (SurvivorMovementConfig.Playback).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("SurvivorMovementConfig"))
local MoveRules = require(Shared:WaitForChild("MoveRules"))
local Moves = require(script.Parent.Moves)

local P = Config.Playback
local FLAT = Vector3.new(1, 0, 1)
local SETTLE = 0.25 -- on the ground this long, a move is really over
-- Seconds before a slide jump lands that the next clip starts, unseen under it, and how
-- far into the sprint clip they are right after a slide. The sprint's arms and legs are
-- then closest to where the move leaves them, so none of them jerks.
local STRIDE_BEFORE_LANDING = 0.17
local STRIDE_AFTER_SLIDE = 0.25
local STANDS_STILL = 0.5 -- slower than this, studs/s, isn't walking
local SETTING_OFF = 0.1 -- but a sprint plays from its first frame, for this long, already
local BACKWARDS = -0.2 -- how much against the way they face
local MOVES = 0.1 -- MoveDirection, in the crouch and the crawl

local LANDINGS = { "LandSoft", "LandShort", "LandLong" }
-- What plays under a move's own clip, ready for when that ends.
local UNDER: { [string]: string } = {
	Vault = "Sprint",
	WallRun = "Fall",
	WallRunJump = "Fall",
	WallJump = "Fall",
}
-- On a bump there's no floor for a moment, but they aren't falling.
local ON_FOOT = {
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.RunningNoPhysics] = true,
	[Enum.HumanoidStateType.Landed] = true,
}
local LOW = { CrouchIdle = true, CrouchWalk = true, CrawlIdle = true, Crawl = true }

local Locomotion = {}
Locomotion.__index = Locomotion

export type Locomotion = typeof(setmetatable(
	{} :: {
		body: Moves.Body,
		move: string?, -- the parkour move they're in
		settleLeft: number, -- seconds on the ground until the last move is over
		airFrom: number, -- the height they fall from...
		airAt: number, -- ...and since when
		landedAt: number,
		stoodAt: number, -- when they last weren't going anywhere
	},
	Locomotion
))

function Locomotion.new(body: Moves.Body): Locomotion
	return setmetatable({
		body = body,
		move = nil,
		settleLeft = 0,
		airFrom = body.root.Position.Y,
		airAt = os.clock(),
		landedAt = -math.huge,
		stoodAt = -math.huge,
	}, Locomotion)
end

local function stopLandings(self: Locomotion, fade: number)
	for _, name in LANDINGS do
		self.body.anims:stop(name, fade)
	end
end

local function startFall(self: Locomotion)
	self.airFrom, self.airAt = self.body.root.Position.Y, os.clock()
end

-- A parkour move begins; its own clip takes over.
function Locomotion.onMove(self: Locomotion)
	self.settleLeft = SETTLE
	stopLandings(self, 0.1)
	self.body.anims:releaseAir()
end

local function land(self: Locomotion)
	-- A slide jump's clip has its own landing, unless they fell on after it.
	local anims = self.body.anims
	if self.move and not (self.move == "SlideJump" and not anims:isPlaying("SlideJump")) then
		return
	elseif os.clock() - self.airAt < P.Land.MinAirTime then
		return
	end
	local fallen = self.airFrom - self.body.root.Position.Y
	local clip = if fallen > P.Land.LongFrom then 3 elseif fallen > P.Land.ShortFrom then 2 else 1
	anims:releaseAir()
	anims:play(LANDINGS[clip], 0.1)
	self.landedAt = os.clock()
end

function Locomotion.onState(self: Locomotion, state: Enum.HumanoidStateType)
	if state == Enum.HumanoidStateType.Jumping then
		startFall(self)
		if not self.move then
			self.body.anims:setLoop("Jump", P.FadeTo.Jump)
		end
	elseif state == Enum.HumanoidStateType.Freefall then
		startFall(self)
	elseif state == Enum.HumanoidStateType.Landed then
		land(self)
	end
end

local function fadeInto(from: string?, to: string): number
	local own = P.Fades[(from or "") .. ">" .. to] or P.FadeTo[to]
	if own then
		return own
	end
	return if LOW[to] or (from and LOW[from]) then P.FadeLow else P.FadeElse
end

-- Every frame. `move` is the parkour move they're in, `posture` how low they are; `going`:
-- on the way into the crawl or out of it.
function Locomotion.update(
	self: Locomotion,
	dt: number,
	move: string?,
	sprinting: boolean,
	posture: MoveRules.Posture,
	going: boolean
)
	local body = self.body
	local anims, humanoid, root = body.anims, body.humanoid, body.root
	local held = root.Anchored -- carried, or in the heli
	local state = humanoid:GetState()
	local climbing = not held and state == Enum.HumanoidStateType.Climbing
	local jumping = not held and state == Enum.HumanoidStateType.Jumping
	local grounded = held or climbing or humanoid.FloorMaterial ~= Enum.Material.Air or ON_FOOT[state] == true
	local velocity = root.AssemblyLinearVelocity
	local speed = (velocity * FLAT).Magnitude
	local wants = not held and humanoid.MoveDirection.Magnitude > MOVES and humanoid.WalkSpeed > 0
	if not wants then
		self.stoodAt = os.clock()
	end
	local setsOff = sprinting and os.clock() - self.stoodAt < SETTING_OFF
	local moving = wants and (speed > STANDS_STILL or setsOff)
	local backwards = moving and velocity.Unit:Dot(root.CFrame.LookVector) < BACKWARDS

	local last = self.move
	self.move = move
	if last and not move then
		startFall(self)
	end
	if not grounded or climbing then
		stopLandings(self, 0.1)
	elseif wants and (sprinting or os.clock() - self.landedAt > P.Land.Cancel) then
		stopLandings(self, P.Fades["Idle>Walk"])
	end
	if move == "SlideJump" then
		-- Its clip ends as they land, in what they'll do there. Only if it ends in the
		-- air do they go on to fall.
		if not anims:isPlaying("SlideJump") then
			anims:setLoop("Fall", P.MoveBlend)
		elseif anims:timeLeft("SlideJump") > STRIDE_BEFORE_LANDING then
			anims:setLoop(nil, P.MoveBlend)
		else
			anims:setLoop(if sprinting then "Sprint" elseif wants then "Walk" else "Idle", P.MoveBlend)
			anims:setSpeed("Sprint", humanoid.WalkSpeed / P.SprintAt)
		end
		return
	elseif move then
		anims:setLoop(UNDER[move], 0.1)
		anims:setSpeed("Sprint", humanoid.WalkSpeed / P.SprintAt)
		return
	end

	local fade: number? = nil
	if self.settleLeft > 0 then
		fade = P.MoveBlend
		if grounded then
			self.settleLeft -= dt
			anims:releaseAir()
		else
			self.settleLeft = SETTLE
		end
	end

	local clip, rate = "Idle", 1
	if climbing then
		clip, rate = "Climb", velocity.Y / P.ClimbAt
	elseif jumping and anims.loop == "Jump" and anims:isPlaying("Jump") then
		return -- until they come down
	elseif not grounded then
		clip = "Fall"
	elseif posture == "Crawl" then
		clip = if wants and not going then "Crawl" else "CrawlIdle"
		rate = if clip == "Crawl" then humanoid.WalkSpeed / P.CrawlAt else 1
	elseif posture == "Crouch" then
		clip = if wants and not going then "CrouchWalk" else "CrouchIdle"
		rate = if clip == "CrouchWalk" then humanoid.WalkSpeed / P.CrouchWalkAt else 1
	elseif backwards then
		clip, rate = "Walk", -speed / P.WalkAt
	elseif moving and sprinting then
		clip, rate = "Sprint", humanoid.WalkSpeed / P.SprintAt
	elseif moving then
		clip, rate = "Walk", speed / P.WalkAt
	end
	local from = anims.loop
	anims:setLoop(
		clip,
		fade or fadeInto(from, clip),
		if from == nil and clip == "Sprint" and fade then STRIDE_AFTER_SLIDE else nil
	)
	anims:setSpeed(clip, rate)
end

return Locomotion
